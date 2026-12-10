import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/itinerary_item.dart';
import '../models/trip_summary.dart';
import '../services/activity_search_service.dart';
import '../services/auth_service.dart';
import '../services/cloud_messaging_service.dart';
import '../services/collaboration_service.dart';
import '../services/itinerary_service.dart';
import '../services/observability_service.dart';
import '../services/recommendation_service.dart';
import '../theme/tropica_theme.dart';
import 'activity_search_screen.dart';
import 'add_edit_itinerary_item_screen.dart';
import 'members_invitations_screen.dart';
import 'recommendation_evaluation_sheet.dart';
import 'shared_packing_list_screen.dart';
import 'trip_checklist_screen.dart';

class TripWorkspaceScreen extends StatefulWidget {
  final TripSummary trip;
  final AuthService authService;
  final ItineraryService itineraryService;
  final ActivitySearchService activitySearchService;
  final CollaborationService collaborationService;
  final RecommendationService recommendationService;
  final CloudMessagingService cloudMessagingService;
  final ObservabilityService observabilityService;

  const TripWorkspaceScreen({
    super.key,
    required this.trip,
    required this.authService,
    required this.itineraryService,
    required this.activitySearchService,
    required this.collaborationService,
    required this.recommendationService,
    required this.cloudMessagingService,
    required this.observabilityService,
  });

  @override
  State<TripWorkspaceScreen> createState() => _TripWorkspaceScreenState();
}

class _TripWorkspaceScreenState extends State<TripWorkspaceScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  late DateTime _selectedDate;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 5, vsync: this)
      ..addListener(() {
        if (mounted) {
          setState(() {});
        }
      });
    _selectedDate = DateTime(
      widget.trip.startDate.year,
      widget.trip.startDate.month,
      widget.trip.startDate.day,
    );
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _openAddEditItineraryItem({ItineraryItem? existingItem}) async {
    final actorUid = widget.authService.currentProfile?.uid ?? 'uid-howard';
    await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => AddEditItineraryItemScreen(
          trip: widget.trip,
          itineraryService: widget.itineraryService,
          actorUid: actorUid,
          initialDate: _selectedDate,
          existingItem: existingItem,
        ),
      ),
    );
  }

  void _openRecommendationEvaluationSheet(TripSummary activeTrip) {
    widget.observabilityService.logAnalyticsEvent(
      name: 'recommendation_evaluated',
      parameters: {
        'trip_id': activeTrip.tripId,
        'scenario_id': widget.recommendationService.selectedScenarioId,
      },
    );
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => RecommendationEvaluationSheet(
        trip: activeTrip,
        authService: widget.authService,
        itineraryService: widget.itineraryService,
        activitySearchService: widget.activitySearchService,
        collaborationService: widget.collaborationService,
        recommendationService: widget.recommendationService,
      ),
    );
  }

  void _handleDeepLinkNavigation(String targetTabName, String notificationId) {
    final tabMap = <String, int>{
      'Itinerary': 0,
      'Search': 1,
      'Checklist': 2,
      'Packing': 3,
      'Members': 4,
    };
    final index = tabMap[targetTabName] ?? 0;
    _tabController.animateTo(index);
    widget.cloudMessagingService.markNotificationHandled(notificationId);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        widget.itineraryService,
        widget.authService,
        widget.collaborationService,
        widget.recommendationService,
        widget.cloudMessagingService,
      ]),
      builder: (context, _) {
        final activeTrip =
            widget.authService.tripById(widget.trip.tripId) ?? widget.trip;
        final uid = widget.authService.currentProfile?.uid ?? 'uid-howard';
        final role = activeTrip.roleFor(uid);
        final canEdit = activeTrip.canEdit(uid);
        final activeAlert = widget.cloudMessagingService.activeDeepLinkEvent;

        return Scaffold(
          appBar: AppBar(
            title: Text(activeTrip.title),
            actions: [
              IconButton(
                key: const Key('trigger_fcm_cloud_function_button'),
                tooltip: 'Run Cloud Function & Send FCM Alert',
                onPressed: () {
                  widget.cloudMessagingService.triggerInvitationCloudFunction(
                    tripId: activeTrip.tripId,
                    tripTitle: activeTrip.title,
                    invitedEmail: 'maya@tropicaguide.app',
                    assignedRole: 'editor',
                  );
                },
                icon: const Icon(Icons.notifications_active_outlined),
              ),
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: Chip(
                  label: Text(role.toUpperCase()),
                  backgroundColor: TropicaTheme.lagoonMint,
                ),
              ),
            ],
            bottom: TabBar(
              controller: _tabController,
              isScrollable: true,
              labelColor: Colors.white,
              unselectedLabelColor: Colors.white70,
              indicatorColor: TropicaTheme.sunsetAmber,
              tabs: const [
                Tab(text: 'Itinerary', icon: Icon(Icons.schedule)),
                Tab(text: 'Search', icon: Icon(Icons.travel_explore)),
                Tab(text: 'Checklist', icon: Icon(Icons.checklist)),
                Tab(text: 'Packing', icon: Icon(Icons.backpack_outlined)),
                Tab(text: 'Members', icon: Icon(Icons.group_outlined)),
              ],
            ),
          ),
          body: Column(
            children: [
              if (activeAlert != null &&
                  activeAlert.targetTripId == activeTrip.tripId &&
                  !activeAlert.handled)
                Container(
                  key: const Key('fcm_deep_link_banner'),
                  margin: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.indigo.shade50,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.indigo.shade300),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.notifications_active,
                        color: Colors.indigo.shade800,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'FCM Topic (${activeAlert.topic}): ${activeAlert.title}',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                                color: Colors.indigo.shade900,
                              ),
                            ),
                            Text(
                              activeAlert.body,
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.indigo.shade800,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      TextButton(
                        key: const Key('fcm_deep_link_open_button'),
                        onPressed: () => _handleDeepLinkNavigation(
                          activeAlert.targetTabName,
                          activeAlert.notificationId,
                        ),
                        child: Text('Open ${activeAlert.targetTabName}'),
                      ),
                    ],
                  ),
                ),
              Expanded(
                child: TabBarView(
                  controller: _tabController,
                  children: [
                    _buildDatedItineraryTab(context, activeTrip, uid, canEdit),
                    ActivitySearchScreen(
                      searchService: widget.activitySearchService,
                      activeTrip: activeTrip,
                      itineraryService: widget.itineraryService,
                      actorUid: uid,
                      targetDate: _selectedDate,
                    ),
                    TripChecklistScreen(
                      trip: activeTrip,
                      authService: widget.authService,
                      collaborationService: widget.collaborationService,
                    ),
                    SharedPackingListScreen(
                      trip: activeTrip,
                      authService: widget.authService,
                      collaborationService: widget.collaborationService,
                    ),
                    MembersInvitationsScreen(
                      trip: activeTrip,
                      authService: widget.authService,
                    ),
                  ],
                ),
              ),
            ],
          ),
          floatingActionButton: (canEdit && _tabController.index == 0)
              ? FloatingActionButton.extended(
                  key: const Key('open_add_itinerary_item_button'),
                  onPressed: () => _openAddEditItineraryItem(),
                  icon: const Icon(Icons.add),
                  label: const Text('Add Dated Itinerary Item'),
                )
              : null,
        );
      },
    );
  }

  Widget _buildDatedItineraryTab(
    BuildContext context,
    TripSummary activeTrip,
    String actorUid,
    bool canEdit,
  ) {
    final days = widget.itineraryService.tripDays(activeTrip);
    final chipFormat = DateFormat('MMM d');
    final dayItems = widget.itineraryService.itemsForTripAndDate(
      activeTrip.tripId,
      _selectedDate,
    );
    final overlaps = widget.itineraryService.detectOverlapsForDate(
      activeTrip.tripId,
      _selectedDate,
    );
    final overlappingIds = widget.itineraryService.overlappingItemIdsForDate(
      activeTrip.tripId,
      _selectedDate,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Day Selector Strip (Day 1 · Mar 14, Day 2 · Mar 15, ...)
        Container(
          color: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (var i = 0; i < days.length; i++) ...[
                  ChoiceChip(
                    key: Key('day_chip_${i + 1}'),
                    label: Text(
                      'Day ${i + 1} · ${chipFormat.format(days[i])}',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: ItineraryItem.isSameCalendarDay(
                          days[i],
                          _selectedDate,
                        )
                            ? Colors.white
                            : TropicaTheme.deepNavy,
                      ),
                    ),
                    selected: ItineraryItem.isSameCalendarDay(
                      days[i],
                      _selectedDate,
                    ),
                    selectedColor: TropicaTheme.deepNavy,
                    onSelected: (_) {
                      setState(() {
                        _selectedDate = days[i];
                      });
                    },
                  ),
                  const SizedBox(width: 8),
                ],
              ],
            ),
          ),
        ),
        if (overlaps.isNotEmpty)
          Container(
            key: const Key('overlap_alert_banner'),
            margin: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.amber.shade50,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.amber.shade700, width: 1.5),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.warning_amber_rounded,
                      color: Colors.amber.shade900,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Schedule Overlap Alert (${overlaps.length})',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Colors.amber.shade900,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                for (final pair in overlaps)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 2),
                    child: Text(
                      '• ${pair.summary}',
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.amber.shade900,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        Container(
          key: const Key('schedule_adjustment_recommendation_card'),
          margin: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: TropicaTheme.oceanTeal.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: TropicaTheme.oceanTeal.withValues(alpha: 0.4),
            ),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.tune_rounded,
                color: TropicaTheme.oceanTeal,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Schedule & Packing Adjustment Card',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                    Text(
                      'Compare constraint-ranked itinerary & packing suggestions against the rule-based shortlist baseline across 3 test scenarios.',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.blueGrey.shade800,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton(
                key: const Key('open_recommendation_evaluation_button'),
                onPressed: () =>
                    _openRecommendationEvaluationSheet(activeTrip),
                child: const Text('Evaluate'),
              ),
            ],
          ),
        ),
        Expanded(
          child: dayItems.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'No dated activities scheduled for ${chipFormat.format(_selectedDate)} yet.',
                      textAlign: TextAlign.center,
                    ),
                  ),
                )
              : ReorderableListView.builder(
                  key: const Key('itinerary_reorderable_list'),
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
                  itemCount: dayItems.length,
                  onReorderItem: (oldIndex, newIndex) {
                    if (!canEdit) return;
                    widget.observabilityService.logAnalyticsEvent(
                      name: 'itinerary_reordered',
                      parameters: {
                        'trip_id': activeTrip.tripId,
                        'old_index': oldIndex,
                        'new_index': newIndex,
                      },
                    );
                    widget.itineraryService.reorderItemsForDate(
                      trip: activeTrip,
                      actorUid: actorUid,
                      date: _selectedDate,
                      oldIndex: oldIndex,
                      newIndex: newIndex,
                      preAdjustedIndex: true,
                    );
                  },
                  itemBuilder: (context, index) {
                    final item = dayItems[index];
                    final hasOverlap = overlappingIds.contains(item.itemId);
                    final uploadProgress = widget.itineraryService
                        .uploadProgressFor(item.itemId);

                    return Card(
                      key: ValueKey(item.itemId),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                        side: BorderSide(
                          color: hasOverlap
                              ? Colors.amber.shade700
                              : TropicaTheme.lagoonMint.withValues(alpha: 0.45),
                          width: hasOverlap ? 1.8 : 1.0,
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                CircleAvatar(
                                  radius: 15,
                                  backgroundColor: hasOverlap
                                      ? Colors.amber.shade700
                                      : TropicaTheme.oceanTeal,
                                  child: Text(
                                    '${index + 1}',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 13,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        item.title,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 15,
                                        ),
                                      ),
                                      Text(
                                        '${item.formattedTimeRange} · ${item.location}',
                                        style: TextStyle(
                                          fontSize: 13,
                                          color: Colors.blueGrey.shade700,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (canEdit) ...[
                                  IconButton(
                                    key: Key('edit_item_${item.itemId}'),
                                    tooltip: 'Edit Item',
                                    icon: const Icon(
                                      Icons.edit_outlined,
                                      size: 20,
                                    ),
                                    onPressed: () =>
                                        _openAddEditItineraryItem(
                                      existingItem: item,
                                    ),
                                  ),
                                  IconButton(
                                    key: Key('delete_item_${item.itemId}'),
                                    tooltip: 'Delete Item',
                                    icon: const Icon(
                                      Icons.delete_outline,
                                      size: 20,
                                    ),
                                    onPressed: () {
                                      widget.itineraryService
                                          .deleteItineraryItem(
                                        trip: activeTrip,
                                        actorUid: actorUid,
                                        itemId: item.itemId,
                                      );
                                    },
                                  ),
                                ],
                                const Icon(
                                  Icons.drag_handle,
                                  color: Colors.blueGrey,
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              children: [
                                Chip(
                                  label: Text(item.category),
                                  visualDensity: VisualDensity.compact,
                                ),
                                Chip(
                                  label: Text(
                                    '\$${item.estimatedCost.toStringAsFixed(0)}',
                                  ),
                                  visualDensity: VisualDensity.compact,
                                ),
                                if (hasOverlap)
                                  Chip(
                                    backgroundColor: Colors.amber.shade100,
                                    label: Text(
                                      'Overlap Conflict',
                                      style: TextStyle(
                                        color: Colors.amber.shade900,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    visualDensity: VisualDensity.compact,
                                  ),
                                if (item.photoUrl != null)
                                  const Chip(
                                    avatar: Icon(
                                      Icons.photo_camera_outlined,
                                      size: 16,
                                    ),
                                    label: Text('Photo Attached'),
                                    visualDensity: VisualDensity.compact,
                                  ),
                              ],
                            ),
                            if (uploadProgress != null) ...[
                              const SizedBox(height: 8),
                              LinearProgressIndicator(value: uploadProgress),
                            ],
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
