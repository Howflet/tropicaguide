import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tropicaguide/main.dart';
import 'package:tropicaguide/models/activity_option.dart';
import 'package:tropicaguide/models/trip_summary.dart';
import 'package:tropicaguide/services/activity_search_service.dart';
import 'package:tropicaguide/services/auth_service.dart';
import 'package:tropicaguide/services/cloud_messaging_service.dart';
import 'package:tropicaguide/services/collaboration_service.dart';
import 'package:tropicaguide/services/itinerary_service.dart';
import 'package:tropicaguide/services/observability_service.dart';
import 'package:tropicaguide/services/recommendation_service.dart';
import 'package:tropicaguide/theme/tropica_theme.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Week 1 Foundation — Authentication & Traveler Profile', () {
    test('Authorized sign-in succeeds and loads private preferences', () async {
      final authService = AuthService();
      final profile = await authService.signInWithEmailAndPassword(
        email: 'howard@tropicaguide.app',
        password: 'Tropica2026!',
      );

      expect(authService.isAuthenticated, isTrue);
      expect(profile.uid, equals('uid-howard'));
      expect(profile.preferences, contains('Beach & Water'));
      expect(profile.savedDestinations, contains('Miami, FL'));
    });

    test('Invalid credentials and malformed emails are rejected', () async {
      final authService = AuthService();

      await expectLater(
        () => authService.signInWithEmailAndPassword(
          email: 'not-an-email',
          password: 'Tropica2026!',
        ),
        throwsA(
          isA<AuthException>().having((e) => e.code, 'code', 'invalid-email'),
        ),
      );

      await expectLater(
        () => authService.signInWithEmailAndPassword(
          email: 'howard@tropicaguide.app',
          password: 'WrongPassword123!',
        ),
        throwsA(
          isA<AuthException>()
              .having((e) => e.code, 'code', 'invalid-credentials'),
        ),
      );
    });

    test('Profile updates enforce owner-only access and reject non-owners',
        () async {
      final authService = AuthService();
      await authService.signInWithEmailAndPassword(
        email: 'howard@tropicaguide.app',
        password: 'Tropica2026!',
      );

      final updated = await authService.updateProfile(
        actorUid: 'uid-howard',
        targetUid: 'uid-howard',
        displayName: 'Howard F.',
        preferences: const ['Beach & Water', 'Photography'],
      );
      expect(updated.displayName, equals('Howard F.'));
      expect(updated.preferences, contains('Photography'));

      await expectLater(
        () => authService.updateProfile(
          actorUid: 'uid-maya',
          targetUid: 'uid-howard',
          displayName: 'Tampered Name',
        ),
        throwsA(
          isA<AuthException>()
              .having((e) => e.code, 'code', 'permission-denied'),
        ),
      );
    });

    testWidgets(
        'Welcome sign-in flow transitions to Home Trips and opens Trip Workspace tabs',
        (WidgetTester tester) async {
      final authService = AuthService();
      final itineraryService = ItineraryService();
      await tester.pumpWidget(
        TropicaGuideApp(
          authService: authService,
          itineraryService: itineraryService,
        ),
      );

      expect(find.text('TropicaGuide'), findsOneWidget);
      expect(find.byKey(const Key('primary_auth_button')), findsOneWidget);

      await tester.tap(find.byKey(const Key('primary_auth_button')));
      await tester.pumpAndSettle();

      expect(find.text('Miami Spring Break'), findsOneWidget);
      expect(find.text('Trip Invite: Key West Roadtrip'), findsOneWidget);

      final acceptButton = find.byKey(const Key('accept_invite_trip-key-west'));
      await tester.ensureVisible(acceptButton);
      await tester.pumpAndSettle();
      await tester.tap(acceptButton);
      await tester.pumpAndSettle();
      expect(find.text('Key West Roadtrip'), findsOneWidget);

      await tester.tap(find.text('Miami Spring Break'));
      await tester.pumpAndSettle();

      expect(find.text('Itinerary'), findsOneWidget);
      expect(find.text('Search'), findsOneWidget);
      expect(find.text('Checklist'), findsOneWidget);
      expect(find.text('Packing'), findsOneWidget);
      expect(find.text('Members'), findsOneWidget);
    });
  });

  group('Week 2 Part A — Dated Itinerary, Reorder, Overlaps & Storage Uploads',
      () {
    final miamiTrip = TripSummary(
      tripId: 'trip-miami-spring',
      title: 'Miami Spring Break',
      destination: 'Miami, FL',
      startDate: DateTime(2026, 3, 14),
      endDate: DateTime(2026, 3, 18),
      ownerId: 'uid-howard',
      memberIds: const ['uid-howard', 'uid-maya', 'uid-viewer'],
      memberRoles: const {
        'uid-howard': 'owner',
        'uid-maya': 'editor',
        'uid-viewer': 'viewer',
      },
      groupBudget: 1450.0,
    );

    test(
        'Detects same-day schedule overlaps and reorders dated items with local persistence',
        () async {
      final service = ItineraryService();
      final day1 = DateTime(2026, 3, 14);

      // Default Day 1 has Little Havana Food Tour (11:00–13:30) and Biscayne Bay Kayaking (13:00–15:00)
      final initialOverlaps = service.detectOverlapsForDate(
        miamiTrip.tripId,
        day1,
      );
      expect(initialOverlaps, hasLength(1));
      expect(
        initialOverlaps.first.summary,
        contains('Little Havana Food Tour'),
      );

      // Reorder Day 1 items: move Biscayne Bay Kayaking (index 2) to index 0
      final reordered = await service.reorderItemsForDate(
        trip: miamiTrip,
        actorUid: 'uid-howard',
        date: day1,
        oldIndex: 2,
        newIndex: 0,
      );
      expect(reordered[0].title, equals('Biscayne Bay Kayaking'));
      expect(reordered[0].order, equals(0));
      expect(reordered[1].title, equals('South Beach Morning Walk'));
      expect(reordered[1].order, equals(1));

      // Verify nested itinerary order survives app relaunch from local cache
      final reloadedService = ItineraryService(initialItems: {});
      await reloadedService.loadFromLocalCache();
      final persistedItems = reloadedService.itemsForTripAndDate(
        miamiTrip.tripId,
        day1,
      );
      expect(persistedItems, hasLength(3));
      expect(persistedItems.first.title, equals('Biscayne Bay Kayaking'));
      expect(persistedItems.first.order, equals(0));
    });

    test(
        'Enforces role permissions, time-range validation, and Cloud Storage rules on photo upload',
        () async {
      final service = ItineraryService();
      final day1 = DateTime(2026, 3, 14);

      // Viewer role cannot add or reorder items
      await expectLater(
        () => service.addItineraryItem(
          trip: miamiTrip,
          actorUid: 'uid-viewer',
          date: day1,
          title: 'Unauthorized Sunset Cruise',
          location: 'Bayside Marketplace',
          startMinutes: 17 * 60,
          endMinutes: 19 * 60,
        ),
        throwsA(
          isA<ItineraryException>()
              .having((e) => e.code, 'code', 'permission-denied'),
        ),
      );

      // Invalid time range (end before start) is rejected
      await expectLater(
        () => service.addItineraryItem(
          trip: miamiTrip,
          actorUid: 'uid-howard',
          date: day1,
          title: 'Invalid Time Range Stop',
          location: 'Brickell',
          startMinutes: 16 * 60,
          endMinutes: 14 * 60,
        ),
        throwsA(
          isA<ItineraryException>()
              .having((e) => e.code, 'code', 'invalid-time-range'),
        ),
      );

      // Non-image upload is rejected by storage content-type check
      await expectLater(
        () => service.uploadItemPhotoWithProgress(
          trip: miamiTrip,
          actorUid: 'uid-howard',
          itemId: 'item-miami-1',
          fileName: 'itinerary_notes.pdf',
        ),
        throwsA(
          isA<ItineraryException>()
              .having((e) => e.code, 'code', 'invalid-content-type'),
        ),
      );

      // Valid image upload reports progress and attaches storage URL
      final photoUrl = await service.uploadItemPhotoWithProgress(
        trip: miamiTrip,
        actorUid: 'uid-howard',
        itemId: 'item-miami-1',
        fileName: 'south_beach_sunrise.jpg',
      );
      expect(photoUrl, contains('south_beach_sunrise.jpg'));
      final updatedItem = service
          .itemsForTripAndDate(miamiTrip.tripId, day1)
          .firstWhere((e) => e.itemId == 'item-miami-1');
      expect(updatedItem.photoUrl, equals(photoUrl));
    });

    testWidgets(
        'Trip workspace displays overlap alert banner and adds a new dated itinerary item with photo upload',
        (WidgetTester tester) async {
      final authService = AuthService();
      final itineraryService = ItineraryService();
      await authService.signInWithEmailAndPassword(
        email: 'howard@tropicaguide.app',
        password: 'Tropica2026!',
      );

      await tester.pumpWidget(
        TropicaGuideApp(
          authService: authService,
          itineraryService: itineraryService,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Miami Spring Break'));
      await tester.pumpAndSettle();

      // Verify overlap alert banner and ReorderableListView appear on Day 1
      expect(find.byKey(const Key('overlap_alert_banner')), findsOneWidget);
      expect(
        find.byKey(const Key('itinerary_reorderable_list')),
        findsOneWidget,
      );

      // Open Add Dated Itinerary Item screen
      await tester.tap(find.byKey(const Key('open_add_itinerary_item_button')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('itinerary_title_input')),
        'Perez Art Museum Evening Tour',
      );
      await tester.enterText(
        find.byKey(const Key('itinerary_location_input')),
        '1103 Biscayne Blvd, Miami',
      );
      await tester.enterText(
        find.byKey(const Key('itinerary_start_time_input')),
        '04:00 PM',
      );
      await tester.enterText(
        find.byKey(const Key('itinerary_end_time_input')),
        '06:00 PM',
      );

      // Trigger Cloud Storage photo upload and verify attachment badge
      final uploadBtn = find.byKey(const Key('upload_photo_button'));
      await tester.ensureVisible(uploadBtn);
      await tester.tap(uploadBtn);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('uploaded_photo_badge')), findsOneWidget);

      final saveBtn = find.byKey(const Key('save_itinerary_item_button'));
      await tester.ensureVisible(saveBtn);
      await tester.pumpAndSettle();
      await tester.tap(saveBtn);
      await tester.pumpAndSettle();

      final itineraryScrollable = find
          .descendant(
            of: find.byKey(const Key('itinerary_reorderable_list')),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.text('Perez Art Museum Evening Tour'),
        180,
        scrollable: itineraryScrollable,
      );
      await tester.pumpAndSettle();
      expect(find.text('Perez Art Museum Evening Tour'), findsOneWidget);
    });
  });

  group(
      'Week 2 Part B — Activity Search by Location, Category & Budget + Stale/Unavailable/Empty States',
      () {
    test(
        'Filters activities by location, category, and boundary budget while distinguishing live, stale, unavailable, and empty states',
        () async {
      final searchService = ActivitySearchService();

      // 1. Live filtering by location + category + budget
      final liveMiamiFood = searchService.searchActivities(
        locationQuery: 'Miami',
        category: 'Local Food',
        maxBudget: 50.0,
      );
      expect(liveMiamiFood.status, equals(ActivityFeedStatus.live));
      expect(liveMiamiFood.isLive, isTrue);
      expect(liveMiamiFood.activities, hasLength(1));
      expect(
        liveMiamiFood.activities.first.name,
        equals('Calle Ocho Cuban Espresso & Empanada Tasting'),
      );

      // 2. Boundary budget check ($0 free activities only)
      final freeOnly = searchService.searchActivities(
        locationQuery: 'Miami',
        maxBudget: 0.0,
      );
      expect(freeOnly.status, equals(ActivityFeedStatus.live));
      expect(freeOnly.activities, hasLength(1));
      expect(freeOnly.activities.first.budget, equals(0.0));

      // 3. Zero-result / empty filter match
      final emptyResult = searchService.searchActivities(
        locationQuery: 'Atlantis',
        category: 'Nightlife',
        maxBudget: 10.0,
      );
      expect(emptyResult.status, equals(ActivityFeedStatus.empty));
      expect(emptyResult.isEmpty, isTrue);
      expect(emptyResult.activities, isEmpty);

      // 4. Stale cached state (offline fallback or cache older than 24h)
      searchService.setSourceMode(ActivityDataSourceMode.staleCache);
      final staleResult = searchService.searchActivities(
        locationQuery: 'San Juan',
      );
      expect(staleResult.status, equals(ActivityFeedStatus.staleCache));
      expect(staleResult.isStale, isTrue);
      expect(staleResult.activities, isNotEmpty);
      expect(
        staleResult.activities.first.source,
        contains('Offline Firestore Cache'),
      );

      // 5. Service unavailable state
      searchService.setSourceMode(ActivityDataSourceMode.unavailable);
      final unavailableResult = searchService.searchActivities(
        locationQuery: 'Miami',
      );
      expect(unavailableResult.status, equals(ActivityFeedStatus.unavailable));
      expect(unavailableResult.isUnavailable, isTrue);
      expect(unavailableResult.activities, isEmpty);

      // 6. Local cache persistence round-trip
      searchService.setSourceMode(ActivityDataSourceMode.live);
      await searchService.saveCatalogToCache();
      final restoredService = ActivitySearchService(initialCatalog: []);
      await restoredService.loadCatalogFromCache();
      expect(restoredService.catalog, hasLength(searchService.catalog.length));
    });

    testWidgets(
        'Search tab switches between live, stale, unavailable, and empty states and adds an activity to the trip itinerary',
        (WidgetTester tester) async {
      final authService = AuthService();
      final itineraryService = ItineraryService();
      final searchService = ActivitySearchService();
      await authService.signInWithEmailAndPassword(
        email: 'howard@tropicaguide.app',
        password: 'Tropica2026!',
      );

      await tester.pumpWidget(
        TropicaGuideApp(
          authService: authService,
          itineraryService: itineraryService,
          activitySearchService: searchService,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Miami Spring Break'));
      await tester.pumpAndSettle();

      // Switch to Search tab inside TripWorkspaceScreen
      await tester.tap(find.text('Search'));
      await tester.pumpAndSettle();

      // Live state banner is visible initially
      expect(
        find.byKey(const Key('activity_status_live_banner')),
        findsOneWidget,
      );

      // Switch to Stale Cache chip and verify stale warning banner
      await tester.tap(find.byKey(const Key('source_mode_stale_chip')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('activity_status_stale_banner')),
        findsOneWidget,
      );

      // Switch to Service Unavailable chip and verify unavailable state card + fallback recovery button
      final searchScrollable = find
          .descendant(
            of: find.byKey(const Key('activity_search_list')),
            matching: find.byType(Scrollable),
          )
          .first;

      final unavailableChip = find.byKey(
        const Key('source_mode_unavailable_chip'),
      );
      await tester.ensureVisible(unavailableChip);
      await tester.pumpAndSettle();
      await tester.tap(unavailableChip);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('activity_status_unavailable_banner')),
        findsOneWidget,
      );
      await tester.scrollUntilVisible(
        find.byKey(const Key('activity_unavailable_state_card')),
        180,
        scrollable: searchScrollable,
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('activity_unavailable_state_card')),
        findsOneWidget,
      );

      // Recover back to Live Index
      final retryBtn = find.byKey(const Key('retry_live_activity_feed_button'));
      await tester.scrollUntilVisible(
        retryBtn,
        120,
        scrollable: searchScrollable,
      );
      await tester.pumpAndSettle();
      await tester.tap(retryBtn);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('activity_status_live_banner')),
        findsOneWidget,
      );

      // Scroll back up to filter input and enter an unmatched location
      await tester.scrollUntilVisible(
        find.byKey(const Key('activity_location_filter_input')),
        -180,
        scrollable: searchScrollable,
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('activity_location_filter_input')),
        'NoSuchIsland123',
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('activity_status_empty_banner')),
        findsOneWidget,
      );
      await tester.scrollUntilVisible(
        find.byKey(const Key('activity_empty_state_card')),
        180,
        scrollable: searchScrollable,
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('activity_empty_state_card')),
        findsOneWidget,
      );

      // Reset filters and add an activity directly into the trip itinerary
      final clearBtn = find.byKey(
        const Key('empty_state_reset_filters_button'),
      );
      await tester.scrollUntilVisible(
        clearBtn,
        120,
        scrollable: searchScrollable,
      );
      await tester.pumpAndSettle();
      await tester.tap(clearBtn);
      await tester.pumpAndSettle();

      final addBtn = find.byKey(
        const Key('add_activity_to_trip_act-miami-2'),
      );
      await tester.scrollUntilVisible(
        addBtn,
        180,
        scrollable: searchScrollable,
      );
      await tester.pumpAndSettle();
      await tester.tap(addBtn);
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('activity_added_to_trip_banner')),
        findsOneWidget,
      );
    });
  });

  group(
      'Week 3 Part A — Role Enforcement, Reusable Checklists & Atomic Packing List Concurrency (TRO-U1)',
      () {
    final miamiTrip = TripSummary(
      tripId: 'trip-miami-spring',
      title: 'Miami Spring Break',
      destination: 'Miami, FL',
      startDate: DateTime(2026, 3, 14),
      endDate: DateTime(2026, 3, 18),
      ownerId: 'uid-howard',
      memberIds: const ['uid-howard', 'uid-maya', 'uid-alex'],
      memberRoles: const {
        'uid-howard': 'owner',
        'uid-maya': 'editor',
        'uid-alex': 'viewer',
      },
      groupBudget: 1450.0,
    );

    test(
        'Checklists support owner/editor assignments, reset/restore, and block viewer edits',
        () async {
      final service = CollaborationService();

      // Add a new task assigned to Maya
      final added = await service.addChecklistTask(
        trip: miamiTrip,
        actorUid: 'uid-howard',
        label: 'Book Everglades shuttle van',
        assigneeUid: 'uid-maya',
        assigneeName: 'Maya Lin',
      );
      expect(added.assigneeName, equals('Maya Lin'));
      expect(added.done, isFalse);

      // Editor Maya can toggle her task to done
      final toggled = await service.toggleChecklistTask(
        trip: miamiTrip,
        actorUid: 'uid-maya',
        taskId: added.taskId,
        targetDoneState: true,
      );
      expect(toggled.done, isTrue);

      // Viewer Alex is blocked from editing the checklist
      await expectLater(
        () => service.toggleChecklistTask(
          trip: miamiTrip,
          actorUid: 'uid-alex',
          taskId: added.taskId,
          targetDoneState: false,
        ),
        throwsA(
          isA<CollaborationException>()
              .having((e) => e.code, 'code', 'permission-denied'),
        ),
      );

      // Reset checklist for reuse and verify all items are unchecked
      await service.resetChecklistCompletion(
        trip: miamiTrip,
        actorUid: 'uid-howard',
      );
      final afterReset = service.checklistForTrip(miamiTrip.tripId);
      expect(afterReset.every((t) => !t.done), isTrue);
      expect(service.hasChecklistBackup(miamiTrip.tripId), isTrue);

      // Restore checklist from backup and verify prior completion states return
      await service.restoreChecklistCompletion(
        trip: miamiTrip,
        actorUid: 'uid-howard',
      );
      final afterRestore = service.checklistForTrip(miamiTrip.tripId);
      expect(afterRestore.where((t) => t.done).length, equals(2));
    });

    test(
        'Shared packing list prevents duplicates and resolves simultaneous check-offs atomically (TRO-U1)',
        () async {
      final service = CollaborationService();

      // Duplicate packing item (case-insensitive) is rejected
      await expectLater(
        () => service.addPackingItem(
          trip: miamiTrip,
          actorUid: 'uid-howard',
          label: 'reef-safe sunscreen spf 50',
          category: 'Beach Gear',
        ),
        throwsA(
          isA<CollaborationException>()
              .having((e) => e.code, 'code', 'duplicate-item'),
        ),
      );

      // Two travelers (Howard and Maya) simultaneously check off "Waterproof Phone Pouch"
      // against the exact same base snapshot version
      final conflict = await service.simulateSimultaneousCheckOff(
        trip: miamiTrip,
        itemId: 'pack-miami-2',
      );
      expect(conflict.wasIdempotentNoOp, isTrue);
      expect(
        conflict.resolutionSummary,
        contains('Applied once idempotently with zero duplicates'),
      );

      final items = service.packingListForTrip(miamiTrip.tripId);
      final pouchMatches =
          items.where((i) => i.itemId == 'pack-miami-2').toList();
      expect(pouchMatches, hasLength(1));
      expect(pouchMatches.first.packed, isTrue);

      // Editing different packing items concurrently never overwrites sibling items
      await service.setPackingItemStateAtomically(
        trip: miamiTrip,
        actorUid: 'uid-howard',
        actorName: 'Howard Fletcher',
        itemId: 'pack-miami-3',
        desiredPacked: true,
      );
      await service.setPackingItemStateAtomically(
        trip: miamiTrip,
        actorUid: 'uid-maya',
        actorName: 'Maya Lin',
        itemId: 'pack-miami-4',
        desiredPacked: true,
      );
      final updatedList = service.packingListForTrip(miamiTrip.tripId);
      expect(
        updatedList.firstWhere((i) => i.itemId == 'pack-miami-3').packed,
        isTrue,
      );
      expect(
        updatedList.firstWhere((i) => i.itemId == 'pack-miami-4').packed,
        isTrue,
      );
    });

    testWidgets(
        'Checklist, Packing, and Members tabs enforce roles, reset/restore tasks, and resolve simultaneous check-offs',
        (WidgetTester tester) async {
      final authService = AuthService();
      final itineraryService = ItineraryService();
      final searchService = ActivitySearchService();
      final collaborationService = CollaborationService();
      await authService.signInWithEmailAndPassword(
        email: 'howard@tropicaguide.app',
        password: 'Tropica2026!',
      );

      await tester.pumpWidget(
        TropicaGuideApp(
          authService: authService,
          itineraryService: itineraryService,
          activitySearchService: searchService,
          collaborationService: collaborationService,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Miami Spring Break'));
      await tester.pumpAndSettle();

      // 1. Open Checklist tab, reset tasks, and restore prior state
      await tester.tap(find.text('Checklist'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('reset_checklist_button')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('restore_checklist_button')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('restore_checklist_button')));
      await tester.pumpAndSettle();
      expect(
        find.text('Restored prior checklist completion state.'),
        findsOneWidget,
      );

      // 2. Open Packing tab and trigger simultaneous check-off test (TRO-U1)
      await tester.tap(find.text('Packing'));
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const Key('simulate_simultaneous_checkoff_button')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('packing_conflict_resolution_banner')),
        findsOneWidget,
      );

      // 3. Open Members tab and invite a new collaborator
      await tester.tap(find.text('Members'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('invite_member_email_input')),
        'jordan@tropicaguide.app',
      );
      await tester.tap(find.byKey(const Key('send_trip_invite_button')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('members_status_banner')),
        findsOneWidget,
      );
    });
  });

  group(
      'Week 3 Part B — Schedule & Packing Recommendations, Baseline Evaluation (TRO-U2), Cloud Functions & FCM Deep Links',
      () {
    test(
        'Evaluates all 3 fixed scenarios (Tight Budget, Packed Schedule, Conflicting Preferences) against rule-based baseline and verifies fallback mode',
        () {
      final recService = RecommendationService();
      final reports = recService.runAllFixedScenarios();
      expect(reports, hasLength(3));

      // Scenario 1: Tight Budget ($45 cap)
      final tightBudget = reports[0];
      expect(tightBudget.enginePreferenceCoverage, equals(1.0));
      expect(tightBudget.engineFeasibilityRate, equals(1.0));
      expect(tightBudget.baselinePreferenceCoverage, lessThan(1.0));
      expect(tightBudget.baselineFeasibilityRate, lessThan(1.0));

      // Scenario 2: Packed Schedule (overlap resolution)
      final packedSchedule = reports[1];
      expect(packedSchedule.enginePreferenceCoverage, equals(1.0));
      expect(packedSchedule.engineFeasibilityRate, equals(1.0));
      expect(packedSchedule.baselineFeasibilityRate, equals(0.0));

      // Scenario 3: Conflicting Member Preferences
      final conflictingPrefs = reports[2];
      expect(conflictingPrefs.enginePreferenceCoverage, equals(1.0));
      expect(conflictingPrefs.engineFeasibilityRate, equals(1.0));
      expect(conflictingPrefs.baselinePreferenceCoverage, equals(0.5));
      expect(conflictingPrefs.baselineFeasibilityRate, closeTo(2 / 3, 0.01));

      // Verify missing-data / offline fallback returns rule-based shortlist labeled generic
      final fallbackReport = recService.runFixedScenarioEvaluation(
        RecommendationService.scenarioTightBudget,
        forceFallback: true,
      );
      expect(fallbackReport.usedFallback, isTrue);
      expect(
        fallbackReport.constraintEngineSuggestions.every(
          (s) => s.isGenericFallback,
        ),
        isTrue,
      );
    });

    test(
        'Cloud Functions triggers and FCM topic push notifications deduplicate repeated deliveries and deep-link to target tab',
        () async {
      final fcmService = CloudMessagingService();
      await fcmService.subscribeToTripTopic('trip-miami-spring');
      expect(
        fcmService.subscribedTopics,
        contains('trip_trip-miami-spring_alerts'),
      );

      final event = fcmService.triggerInvitationCloudFunction(
        tripId: 'trip-miami-spring',
        tripTitle: 'Miami Spring Break',
        invitedEmail: 'maya@tropicaguide.app',
        assignedRole: 'editor',
      );
      expect(event.targetTabName, equals('Members'));
      expect(fcmService.activeDeepLinkEvent?.notificationId, event.notificationId);

      // Duplicate delivery of the same notification ID is suppressed idempotently
      final duplicateAccepted = fcmService.deliverPushNotification(event);
      expect(duplicateAccepted, isFalse);

      // Marking notification handled clears active deep link banner
      fcmService.markNotificationHandled(event.notificationId);
      expect(fcmService.activeDeepLinkEvent, isNull);
    });

    testWidgets(
        'Trip workspace opens Recommendation Evaluation Sheet (TRO-U2), toggles fallback, and deep-links from FCM alert banner to Members tab',
        (WidgetTester tester) async {
      final authService = AuthService();
      final itineraryService = ItineraryService();
      final searchService = ActivitySearchService();
      final collaborationService = CollaborationService();
      final recommendationService = RecommendationService();
      final messagingService = CloudMessagingService();

      await authService.signInWithEmailAndPassword(
        email: 'howard@tropicaguide.app',
        password: 'Tropica2026!',
      );

      await tester.pumpWidget(
        TropicaGuideApp(
          authService: authService,
          itineraryService: itineraryService,
          activitySearchService: searchService,
          collaborationService: collaborationService,
          recommendationService: recommendationService,
          cloudMessagingService: messagingService,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Miami Spring Break'));
      await tester.pumpAndSettle();

      // 1. Open Recommendation Evaluation Sheet from the Schedule & Packing Adjustment Card
      expect(
        find.byKey(const Key('schedule_adjustment_recommendation_card')),
        findsOneWidget,
      );
      await tester.tap(
        find.byKey(const Key('open_recommendation_evaluation_button')),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('metrics_comparison_card')), findsOneWidget);

      // Switch to Scenario 3 (Conflicting Preferences)
      await tester.tap(
        find.byKey(const Key('scenario_chip_conflicting_prefs')),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Scenario 3: Conflicting Member Preferences'),
        findsOneWidget,
      );

      // Toggle Missing-Data Fallback switch and verify fallback banner
      await tester.tap(find.byKey(const Key('toggle_fallback_mode_switch')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('recommendation_fallback_banner')),
        findsOneWidget,
      );

      // Close sheet
      await tester.tap(
        find.byKey(const Key('close_recommendation_sheet_button')),
      );
      await tester.pumpAndSettle();

      // 2. Trigger Cloud Function invitation FCM push notification and follow deep link to Members tab
      await tester.tap(
        find.byKey(const Key('trigger_fcm_cloud_function_button')),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('fcm_deep_link_banner')), findsOneWidget);
      await tester.tap(find.byKey(const Key('fcm_deep_link_open_button')));
      await tester.pumpAndSettle();

      expect(
        find.text('Invite Trip Collaborators & Role Controls'),
        findsOneWidget,
      );
    });
  });

  group(
      'Week 4 Part A — Remote Config, Analytics, Crashlytics & Full Verification Suite',
      () {
    test(
        'Remote Config flags toggle seasonal theme and packing badges while recording Analytics funnel events',
        () async {
      final observability = ObservabilityService();
      expect(observability.seasonalSunsetThemeEnabled, isFalse);
      expect(observability.gamifiedPackingBadgesEnabled, isTrue);

      await observability.toggleSeasonalSunsetTheme(true);
      expect(observability.seasonalSunsetThemeEnabled, isTrue);
      expect(
        observability.seasonalBannerTitle,
        contains('Sunset Coral Seasonal Palette Active'),
      );

      await observability.toggleGamifiedPackingBadges(false);
      expect(observability.gamifiedPackingBadgesEnabled, isFalse);

      final toggleEvents = observability.analyticsEvents
          .where((e) => e.eventName == 'remote_config_toggled')
          .toList();
      expect(toggleEvents, hasLength(2));
      expect(observability.funnelCounts['remote_config_toggled'], equals(2));

      final logged = await observability.logAnalyticsEvent(
        name: 'activity_filtered',
        parameters: const {'category': 'Local Food', 'max_budget': 40},
      );
      expect(logged.eventName, equals('activity_filtered'));
      expect(
        observability.funnelCounts['activity_filtered'],
        equals(2),
      );
    });

    test(
        'Crashlytics captures a forced test crash with symbolicated stack frames and logs the incident',
        () async {
      final observability = ObservabilityService();
      expect(observability.crashIncidents, isEmpty);

      final incident = await observability.triggerTestCrashReport();
      expect(incident.exceptionType, equals('StateError'));
      expect(incident.stackFrameSummary, contains('observability_service.dart'));
      expect(incident.isFatal, isFalse);
      expect(observability.crashIncidents, hasLength(1));
      expect(
        observability.analyticsEvents.first.eventName,
        equals('crashlytics_test_triggered'),
      );

      final fatalIncident =
          await observability.triggerTestCrashReport(fatalSimulation: true);
      expect(fatalIncident.isFatal, isTrue);
      expect(observability.crashIncidents, hasLength(2));
    });

    testWidgets(
        'Live Remote Config toggle switches seasonal theme and forced Crashlytics report appears in the Profile console',
        (WidgetTester tester) async {
      final authService = AuthService();
      final observability = ObservabilityService();
      await authService.signInWithEmailAndPassword(
        email: 'howard@tropicaguide.app',
        password: 'Tropica2026!',
      );

      await tester.pumpWidget(
        TropicaGuideApp(
          authService: authService,
          observabilityService: observability,
        ),
      );
      await tester.pumpAndSettle();

      MaterialApp app = tester.widget(find.byType(MaterialApp));
      expect(app.theme!.colorScheme.primary, equals(TropicaTheme.oceanTeal));

      // Open Profile tab and scroll to the observability console
      await tester.tap(find.text('Profile'));
      await tester.pumpAndSettle();

      final profileScrollable = find
          .descendant(
            of: find.byKey(const Key('profile_preferences_scroll_list')),
            matching: find.byType(Scrollable),
          )
          .first;

      final themeSwitch =
          find.byKey(const Key('remote_config_seasonal_theme_switch'));
      await tester.scrollUntilVisible(
        themeSwitch,
        200,
        scrollable: profileScrollable,
      );
      await tester.pumpAndSettle();
      await tester.tap(themeSwitch);
      await tester.pumpAndSettle();

      app = tester.widget(find.byType(MaterialApp));
      expect(
        app.theme!.colorScheme.primary,
        equals(TropicaTheme.sunsetCoralPrimary),
      );

      // Verify the seasonal banner appears back on the Trips tab
      await tester.tap(find.text('Trips'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('seasonal_sunset_banner')), findsOneWidget);

      // Return to Profile and force a Crashlytics test crash
      await tester.tap(find.text('Profile'));
      await tester.pumpAndSettle();
      final crashButton = find.byKey(const Key('force_test_crash_button'));
      await tester.scrollUntilVisible(
        crashButton,
        200,
        scrollable: profileScrollable,
      );
      await tester.pumpAndSettle();
      await tester.tap(crashButton);
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('crashlytics_captured_incident_card')),
        findsOneWidget,
      );
      expect(observability.crashIncidents, hasLength(1));
    });
  });
}
