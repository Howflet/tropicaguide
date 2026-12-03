import 'package:flutter/material.dart';

import '../models/activity_option.dart';
import '../models/trip_summary.dart';
import '../services/activity_search_service.dart';
import '../services/itinerary_service.dart';
import '../theme/tropica_theme.dart';

class ActivitySearchScreen extends StatefulWidget {
  final ActivitySearchService searchService;
  final TripSummary? activeTrip;
  final ItineraryService? itineraryService;
  final String? actorUid;
  final DateTime? targetDate;
  final String? initialLocationQuery;

  const ActivitySearchScreen({
    super.key,
    required this.searchService,
    this.activeTrip,
    this.itineraryService,
    this.actorUid,
    this.targetDate,
    this.initialLocationQuery,
  });

  @override
  State<ActivitySearchScreen> createState() => _ActivitySearchScreenState();
}

class _ActivitySearchScreenState extends State<ActivitySearchScreen> {
  late TextEditingController _locationController;
  String _selectedCategory = 'All Categories';
  double _maxBudget = 120.0;
  String? _addedBannerMessage;

  @override
  void initState() {
    super.initState();
    _locationController = TextEditingController(
      text: widget.initialLocationQuery ?? widget.activeTrip?.destination ?? '',
    );
  }

  @override
  void dispose() {
    _locationController.dispose();
    super.dispose();
  }

  Future<void> _addActivityToTrip(ActivityOption activity) async {
    final trip = widget.activeTrip;
    final itineraryService = widget.itineraryService;
    final actorUid = widget.actorUid;
    if (trip == null || itineraryService == null || actorUid == null) return;

    final date = widget.targetDate ?? trip.startDate;
    final existing = itineraryService.itemsForTripAndDate(trip.tripId, date);
    final nextStart = existing.isEmpty
        ? 10 * 60
        : (existing.last.endMinutes + 30).clamp(8 * 60, 20 * 60);
    final nextEnd = (nextStart + activity.typicalDurationMinutes)
        .clamp(nextStart + 30, 23 * 60);

    try {
      await itineraryService.addItineraryItem(
        trip: trip,
        actorUid: actorUid,
        date: date,
        title: activity.name,
        location: activity.location,
        category: activity.category,
        startMinutes: nextStart,
        endMinutes: nextEnd,
        estimatedCost: activity.budget,
      );
      if (!mounted) return;
      setState(() {
        _addedBannerMessage =
            'Added "${activity.name}" to ${trip.title} itinerary.';
      });
    } on ItineraryException catch (e) {
      if (!mounted) return;
      setState(() {
        _addedBannerMessage = e.message;
      });
    }
  }

  void _resetFilters() {
    setState(() {
      _locationController.clear();
      _selectedCategory = 'All Categories';
      _maxBudget = 180.0;
      widget.searchService.setSourceMode(ActivityDataSourceMode.live);
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.searchService,
      builder: (context, _) {
        final result = widget.searchService.searchActivities(
          locationQuery: _locationController.text,
          category: _selectedCategory,
          maxBudget: _maxBudget,
        );

        final canAddToTrip = widget.activeTrip != null &&
            widget.itineraryService != null &&
            widget.actorUid != null &&
            widget.activeTrip!.canEdit(widget.actorUid!);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_addedBannerMessage != null)
                    Container(
                      key: const Key('activity_added_to_trip_banner'),
                      padding: const EdgeInsets.all(12),
                      margin: const EdgeInsets.only(bottom: 8),
                      decoration: BoxDecoration(
                        color: Colors.teal.shade50,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.teal.shade300),
                      ),
                      child: Text(
                        _addedBannerMessage!,
                        style: TextStyle(
                          color: Colors.teal.shade900,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  _buildFeedStatusBanner(result),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                key: const Key('activity_search_list'),
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 88),
                children: [
                  Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Discover & Filter Activities',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      key: const Key('activity_location_filter_input'),
                      controller: _locationController,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        labelText: 'Location or Activity Keyword',
                        hintText: 'e.g., Miami, San Juan, Key West',
                        prefixIcon: const Icon(Icons.location_on_outlined),
                        suffixIcon: _locationController.text.isNotEmpty
                            ? IconButton(
                                key: const Key('clear_location_filter_button'),
                                icon: const Icon(Icons.clear),
                                onPressed: () {
                                  setState(() {
                                    _locationController.clear();
                                  });
                                },
                              )
                            : null,
                      ),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      key: const Key('activity_category_filter_dropdown'),
                      initialValue: _selectedCategory,
                      decoration: const InputDecoration(
                        labelText: 'Activity Category',
                        prefixIcon: Icon(Icons.category_outlined),
                      ),
                      items: ActivitySearchService.categories
                          .map(
                            (cat) => DropdownMenuItem(
                              value: cat,
                              child: Text(cat),
                            ),
                          )
                          .toList(),
                      onChanged: (value) {
                        if (value != null) {
                          setState(() {
                            _selectedCategory = value;
                          });
                        }
                      },
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Max Budget per Person: \$${_maxBudget.toStringAsFixed(0)}',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        TextButton(
                          key: const Key('reset_activity_filters_button'),
                          onPressed: _resetFilters,
                          child: const Text('Reset Filters'),
                        ),
                      ],
                    ),
                    Slider(
                      key: const Key('activity_budget_slider'),
                      value: _maxBudget,
                      min: 0,
                      max: 200,
                      divisions: 20,
                      label: '\$${_maxBudget.toStringAsFixed(0)}',
                      onChanged: (value) {
                        setState(() {
                          _maxBudget = value;
                        });
                      },
                    ),
                    const Divider(),
                    Text(
                      'Data Source / Network Condition:',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        ChoiceChip(
                          key: const Key('source_mode_live_chip'),
                          label: const Text('Live Index'),
                          selected: widget.searchService.sourceMode ==
                              ActivityDataSourceMode.live,
                          onSelected: (_) => widget.searchService
                              .setSourceMode(ActivityDataSourceMode.live),
                        ),
                        ChoiceChip(
                          key: const Key('source_mode_stale_chip'),
                          label: const Text('Stale Cache (Offline)'),
                          selected: widget.searchService.sourceMode ==
                              ActivityDataSourceMode.staleCache,
                          onSelected: (_) => widget.searchService
                              .setSourceMode(ActivityDataSourceMode.staleCache),
                        ),
                        ChoiceChip(
                          key: const Key('source_mode_unavailable_chip'),
                          label: const Text('Service Unavailable'),
                          selected: widget.searchService.sourceMode ==
                              ActivityDataSourceMode.unavailable,
                          onSelected: (_) => widget.searchService.setSourceMode(
                            ActivityDataSourceMode.unavailable,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
                  ),
                  const SizedBox(height: 10),
                  if (result.isUnavailable)
              _buildUnavailableStateCard()
            else if (result.isEmpty)
              _buildEmptyStateCard()
            else
              ...result.activities.map(
                (activity) => Card(
                  key: Key('activity_card_${activity.activityId}'),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            CircleAvatar(
                              backgroundColor: TropicaTheme.oceanTeal
                                  .withValues(alpha: 0.12),
                              child: const Icon(
                                Icons.local_activity_outlined,
                                color: TropicaTheme.oceanTeal,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    activity.name,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 15,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${activity.location} · ${activity.category}',
                                    style: TextStyle(
                                      color: Colors.blueGrey.shade700,
                                      fontSize: 13,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Chip(
                              label: Text(
                                activity.budget == 0
                                    ? 'FREE'
                                    : '\$${activity.budget.toStringAsFixed(0)}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              visualDensity: VisualDensity.compact,
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            Chip(
                              avatar: const Icon(
                                Icons.star_rounded,
                                size: 16,
                                color: Colors.amber,
                              ),
                              label: Text(
                                activity.rating.toStringAsFixed(1),
                              ),
                              visualDensity: VisualDensity.compact,
                            ),
                            Chip(
                              label: Text(
                                '${activity.typicalDurationMinutes} min',
                              ),
                              visualDensity: VisualDensity.compact,
                            ),
                            Chip(
                              label: Text(activity.source),
                              visualDensity: VisualDensity.compact,
                            ),
                            if (canAddToTrip)
                              ElevatedButton.icon(
                                key: Key(
                                  'add_activity_to_trip_${activity.activityId}',
                                ),
                                onPressed: () => _addActivityToTrip(activity),
                                icon: const Icon(Icons.add, size: 18),
                                label: const Text('Add to Trip'),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildFeedStatusBanner(ActivitySearchResult result) {
    Color bg;
    Color border;
    Color text;
    IconData icon;
    Key bannerKey;

    switch (result.status) {
      case ActivityFeedStatus.live:
        bg = Colors.teal.shade50;
        border = Colors.teal.shade300;
        text = Colors.teal.shade900;
        icon = Icons.cloud_done_outlined;
        bannerKey = const Key('activity_status_live_banner');
      case ActivityFeedStatus.staleCache:
        bg = Colors.amber.shade50;
        border = Colors.amber.shade700;
        text = Colors.amber.shade900;
        icon = Icons.history_toggle_off;
        bannerKey = const Key('activity_status_stale_banner');
      case ActivityFeedStatus.unavailable:
        bg = Colors.red.shade50;
        border = Colors.red.shade400;
        text = Colors.red.shade900;
        icon = Icons.cloud_off_outlined;
        bannerKey = const Key('activity_status_unavailable_banner');
      case ActivityFeedStatus.empty:
        bg = Colors.blueGrey.shade50;
        border = Colors.blueGrey.shade300;
        text = Colors.blueGrey.shade900;
        icon = Icons.search_off_outlined;
        bannerKey = const Key('activity_status_empty_banner');
    }

    return Container(
      key: bannerKey,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: border),
      ),
      child: Row(
        children: [
          Icon(icon, color: text),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              result.statusNotice,
              style: TextStyle(color: text, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildUnavailableStateCard() {
    return Card(
      key: const Key('activity_unavailable_state_card'),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            Icon(
              Icons.wifi_off_rounded,
              size: 48,
              color: Colors.red.shade700,
            ),
            const SizedBox(height: 12),
            const Text(
              'Activity Feed Unavailable',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            const Text(
              'Unable to reach the live Places endpoint. Switch to Stale Cache to browse previously synced activities offline, or retry live connection.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 10,
              children: [
                ElevatedButton.icon(
                  key: const Key('fallback_to_stale_cache_button'),
                  onPressed: () => widget.searchService
                      .setSourceMode(ActivityDataSourceMode.staleCache),
                  icon: const Icon(Icons.inventory_2_outlined),
                  label: const Text('Use Cached Activities'),
                ),
                OutlinedButton.icon(
                  key: const Key('retry_live_activity_feed_button'),
                  onPressed: () => widget.searchService
                      .setSourceMode(ActivityDataSourceMode.live),
                  icon: const Icon(Icons.refresh),
                  label: const Text('Retry Live'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyStateCard() {
    return Card(
      key: const Key('activity_empty_state_card'),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            const Icon(
              Icons.filter_alt_off_outlined,
              size: 48,
              color: TropicaTheme.oceanTeal,
            ),
            const SizedBox(height: 12),
            const Text(
              'Zero Matching Activities',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            const Text(
              'No activities satisfy all active location, category, and budget filters.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 14),
            OutlinedButton.icon(
              key: const Key('empty_state_reset_filters_button'),
              onPressed: _resetFilters,
              icon: const Icon(Icons.restart_alt),
              label: const Text('Clear All Filters'),
            ),
          ],
        ),
      ),
    );
  }
}
