import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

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
import 'profile_preferences_screen.dart';
import 'trip_workspace_screen.dart';

class HomeTripsScreen extends StatefulWidget {
  final AuthService authService;
  final ItineraryService itineraryService;
  final ActivitySearchService activitySearchService;
  final CollaborationService collaborationService;
  final RecommendationService recommendationService;
  final CloudMessagingService cloudMessagingService;
  final ObservabilityService observabilityService;

  const HomeTripsScreen({
    super.key,
    required this.authService,
    required this.itineraryService,
    required this.activitySearchService,
    required this.collaborationService,
    required this.recommendationService,
    required this.cloudMessagingService,
    required this.observabilityService,
  });

  @override
  State<HomeTripsScreen> createState() => _HomeTripsScreenState();
}

class _HomeTripsScreenState extends State<HomeTripsScreen> {
  int _bottomTabIndex = 0;
  String _searchQuery = '';

  void _openTripDetail(TripSummary trip) {
    widget.observabilityService.logAnalyticsEvent(
      name: 'trip_opened',
      parameters: {
        'trip_id': trip.tripId,
        'destination': trip.destination,
      },
    );
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TripWorkspaceScreen(
          trip: trip,
          authService: widget.authService,
          itineraryService: widget.itineraryService,
          activitySearchService: widget.activitySearchService,
          collaborationService: widget.collaborationService,
          recommendationService: widget.recommendationService,
          cloudMessagingService: widget.cloudMessagingService,
          observabilityService: widget.observabilityService,
        ),
      ),
    );
  }

  Future<void> _showCreateTripDialog() async {
    final titleController = TextEditingController();
    final destinationController = TextEditingController();
    final budgetController = TextEditingController(text: '1400');
    String? dialogError;

    await showDialog<void>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            return AlertDialog(
              title: const Text('Start New Collaborative Trip'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (dialogError != null) ...[
                      Text(
                        dialogError!,
                        style: TextStyle(color: Colors.red.shade700),
                      ),
                      const SizedBox(height: 8),
                    ],
                    TextField(
                      key: const Key('new_trip_title_input'),
                      controller: titleController,
                      decoration: const InputDecoration(
                        labelText: 'Trip Title',
                        hintText: 'e.g., Nassau Island Hop',
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      key: const Key('new_trip_destination_input'),
                      controller: destinationController,
                      decoration: const InputDecoration(
                        labelText: 'Destination',
                        hintText: 'e.g., Nassau, Bahamas',
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      key: const Key('new_trip_budget_input'),
                      controller: budgetController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Group Budget (\$)',
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  key: const Key('confirm_create_trip_button'),
                  onPressed: () async {
                    try {
                      final budget =
                          double.tryParse(budgetController.text.trim()) ??
                              1200.0;
                      await widget.authService.createTrip(
                        title: titleController.text,
                        destination: destinationController.text,
                        startDate: DateTime(2026, 7, 10),
                        endDate: DateTime(2026, 7, 14),
                        groupBudget: budget,
                      );
                      if (ctx.mounted) Navigator.of(ctx).pop();
                    } on AuthException catch (e) {
                      setDialogState(() {
                        dialogError = e.message;
                      });
                    }
                  },
                  child: const Text('Create Trip'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.authService,
      builder: (context, _) {
        final trips = widget.authService.trips.where((trip) {
          if (_searchQuery.trim().isEmpty) return true;
          final q = _searchQuery.toLowerCase();
          return trip.title.toLowerCase().contains(q) ||
              trip.destination.toLowerCase().contains(q);
        }).toList();

        return Scaffold(
          appBar: AppBar(
            title: Text(
              _bottomTabIndex == 0
                  ? 'TropicaGuide · Upcoming Trips'
                  : _bottomTabIndex == 1
                      ? 'Explore Destinations'
                      : 'Traveler Profile & Preferences',
            ),
            actions: [
              if (_bottomTabIndex == 0)
                Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: FilledButton.tonalIcon(
                    key: const Key('new_trip_button'),
                    onPressed: _showCreateTripDialog,
                    icon: const Icon(Icons.add),
                    label: const Text('New Trip'),
                  ),
                ),
            ],
          ),
          body: IndexedStack(
            index: _bottomTabIndex,
            children: [
              _buildTripsTab(context, trips),
              ActivitySearchScreen(
                searchService: widget.activitySearchService,
                initialLocationQuery: '',
              ),
              ProfilePreferencesScreen(
                authService: widget.authService,
                observabilityService: widget.observabilityService,
              ),
            ],
          ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _bottomTabIndex,
            onDestinationSelected: (index) {
              setState(() {
                _bottomTabIndex = index;
              });
            },
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.luggage_outlined),
                selectedIcon: Icon(Icons.luggage),
                label: 'Trips',
              ),
              NavigationDestination(
                icon: Icon(Icons.search_outlined),
                selectedIcon: Icon(Icons.search),
                label: 'Explore',
              ),
              NavigationDestination(
                icon: Icon(Icons.person_outline),
                selectedIcon: Icon(Icons.person),
                label: 'Profile',
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildTripsTab(BuildContext context, List<TripSummary> trips) {
    final dateFormat = DateFormat('MMM d, yyyy');
    final activeTrips = trips.where((t) => !t.isInvitation).toList();
    final invites = trips.where((t) => t.isInvitation).toList();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (widget.observabilityService.seasonalSunsetThemeEnabled) ...[
          Container(
            key: const Key('seasonal_sunset_banner'),
            padding: const EdgeInsets.all(12),
            margin: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(
              color: TropicaTheme.sunsetAmber,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: TropicaTheme.sunsetCoralPrimary),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.wb_twilight,
                  color: TropicaTheme.sunsetCoralPrimary,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    widget.observabilityService.seasonalBannerTitle,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: TropicaTheme.sunsetCoralPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        TextField(
          key: const Key('trip_search_input'),
          onChanged: (value) => setState(() => _searchQuery = value),
          decoration: const InputDecoration(
            hintText: 'Search upcoming trips or destinations...',
            prefixIcon: Icon(Icons.search),
          ),
        ),
        const SizedBox(height: 16),
        ...activeTrips.map((trip) {
          return Card(
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 10,
              ),
              leading: CircleAvatar(
                backgroundColor: TropicaTheme.oceanTeal.withValues(alpha: 0.14),
                child: const Icon(
                  Icons.flight_takeoff,
                  color: TropicaTheme.oceanTeal,
                ),
              ),
              title: Text(
                trip.title,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: Text(
                '${trip.destination}\n${dateFormat.format(trip.startDate)} – ${dateFormat.format(trip.endDate)}',
              ),
              isThreeLine: true,
              trailing: Chip(
                label: Text(
                  trip
                      .roleFor(widget.authService.currentProfile!.uid)
                      .toUpperCase(),
                ),
              ),
              onTap: () => _openTripDetail(trip),
            ),
          );
        }),
        if (invites.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(
            'Pending Group Invitations',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
          ),
          const SizedBox(height: 8),
          ...invites.map((invite) {
            return Card(
              color: TropicaTheme.sunsetAmber.withValues(alpha: 0.45),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Trip Invite: ${invite.title}',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${invite.destination} · Budget \$${invite.groupBudget.toStringAsFixed(0)}',
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        ElevatedButton(
                          key: Key('accept_invite_${invite.tripId}'),
                          onPressed: () {
                            widget.authService.respondToTripInvite(
                              tripId: invite.tripId,
                              accept: true,
                            );
                          },
                          child: const Text('Accept Invite'),
                        ),
                        const SizedBox(width: 8),
                        OutlinedButton(
                          key: Key('decline_invite_${invite.tripId}'),
                          onPressed: () {
                            widget.authService.respondToTripInvite(
                              tripId: invite.tripId,
                              accept: false,
                            );
                          },
                          child: const Text('Decline'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          }),
        ],
      ],
    );
  }
}
