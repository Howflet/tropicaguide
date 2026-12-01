import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tropicaguide/main.dart';
import 'package:tropicaguide/models/trip_summary.dart';
import 'package:tropicaguide/services/auth_service.dart';
import 'package:tropicaguide/services/itinerary_service.dart';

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

      await tester.drag(
        find.byKey(const Key('itinerary_reorderable_list')),
        const Offset(0, -250),
      );
      await tester.pumpAndSettle();
      expect(find.text('Perez Art Museum Evening Tour'), findsOneWidget);
    });
  });
}
