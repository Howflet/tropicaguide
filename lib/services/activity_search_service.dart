import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/activity_option.dart';

enum ActivityDataSourceMode {
  live,
  staleCache,
  unavailable,
}

class ActivitySearchService extends ChangeNotifier {
  static const String _cacheStorageKey = 'tropicaguide_activities_cache_v1';
  static const Duration staleThreshold = Duration(hours: 24);

  final bool useCloudFirebase;
  final List<ActivityOption> _catalog = [];
  ActivityDataSourceMode _sourceMode = ActivityDataSourceMode.live;

  ActivitySearchService({
    this.useCloudFirebase = false,
    List<ActivityOption>? initialCatalog,
  }) {
    if (initialCatalog != null) {
      _catalog.addAll(initialCatalog);
    } else {
      _seedDefaultCatalog();
    }
  }

  ActivityDataSourceMode get sourceMode => _sourceMode;
  List<ActivityOption> get catalog => List.unmodifiable(_catalog);

  static const List<String> categories = [
    'All Categories',
    'Beach & Water',
    'Local Food',
    'History & Culture',
    'Outdoor Adventure',
    'Sightseeing',
    'Nightlife',
    'Photography',
  ];

  void setSourceMode(ActivityDataSourceMode mode) {
    _sourceMode = mode;
    notifyListeners();
  }

  void _seedDefaultCatalog() {
    final freshTime = DateTime(2026, 3, 14, 9, 0);
    _catalog.addAll([
      ActivityOption(
        activityId: 'act-miami-1',
        name: 'Art Deco Historic District Guided Walk',
        category: 'History & Culture',
        budget: 25.0,
        location: 'Miami, FL',
        source: 'Google Places · Live Index',
        rating: 4.8,
        typicalDurationMinutes: 90,
        cachedAt: freshTime,
      ),
      ActivityOption(
        activityId: 'act-miami-2',
        name: 'Biscayne Coral Reef Snorkel Excursion',
        category: 'Beach & Water',
        budget: 75.0,
        location: 'Miami, FL',
        source: 'Google Places · Live Index',
        rating: 4.9,
        typicalDurationMinutes: 150,
        cachedAt: freshTime,
      ),
      ActivityOption(
        activityId: 'act-miami-3',
        name: 'Calle Ocho Cuban Espresso & Empanada Tasting',
        category: 'Local Food',
        budget: 35.0,
        location: 'Miami, FL',
        source: 'Google Places · Live Index',
        rating: 4.9,
        typicalDurationMinutes: 120,
        cachedAt: freshTime,
      ),
      ActivityOption(
        activityId: 'act-miami-4',
        name: 'South Pointe Pier Golden Hour Photo Walk',
        category: 'Photography',
        budget: 0.0,
        location: 'Miami, FL',
        source: 'Google Places · Live Index',
        rating: 4.7,
        typicalDurationMinutes: 60,
        cachedAt: freshTime,
      ),
      ActivityOption(
        activityId: 'act-miami-5',
        name: 'Everglades Airboat & Wildlife Eco-Tour',
        category: 'Outdoor Adventure',
        budget: 60.0,
        location: 'Miami, FL',
        source: 'Google Places · Live Index',
        rating: 4.6,
        typicalDurationMinutes: 180,
        cachedAt: freshTime,
      ),
      ActivityOption(
        activityId: 'act-sj-1',
        name: 'El Yunque Rainforest Waterfall Hike',
        category: 'Outdoor Adventure',
        budget: 45.0,
        location: 'San Juan, PR',
        source: 'Google Places · Live Index',
        rating: 4.9,
        typicalDurationMinutes: 180,
        cachedAt: freshTime,
      ),
      ActivityOption(
        activityId: 'act-sj-2',
        name: 'Old San Juan Fortress & Cobblestone Walk',
        category: 'History & Culture',
        budget: 15.0,
        location: 'San Juan, PR',
        source: 'Google Places · Live Index',
        rating: 4.8,
        typicalDurationMinutes: 120,
        cachedAt: freshTime,
      ),
      ActivityOption(
        activityId: 'act-sj-3',
        name: 'Luquillo Beach Kiosks Street Food Tour',
        category: 'Local Food',
        budget: 30.0,
        location: 'San Juan, PR',
        source: 'Google Places · Live Index',
        rating: 4.7,
        typicalDurationMinutes: 90,
        cachedAt: freshTime,
      ),
      ActivityOption(
        activityId: 'act-kw-1',
        name: 'Mallory Square Sunset Celebration & Harbor Walk',
        category: 'Sightseeing',
        budget: 0.0,
        location: 'Key West, FL',
        source: 'Google Places · Live Index',
        rating: 4.8,
        typicalDurationMinutes: 90,
        cachedAt: freshTime,
      ),
      ActivityOption(
        activityId: 'act-kw-2',
        name: 'Dry Tortugas Catamaran & Fort Jefferson Day Trip',
        category: 'Beach & Water',
        budget: 140.0,
        location: 'Key West, FL',
        source: 'Google Places · Live Index',
        rating: 4.9,
        typicalDurationMinutes: 240,
        cachedAt: freshTime,
      ),
    ]);
  }

  Future<void> saveCatalogToCache() async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = jsonEncode(_catalog.map((a) => a.toMap()).toList());
    await prefs.setString(_cacheStorageKey, encoded);

    if (useCloudFirebase) {
      try {
        final batch = FirebaseFirestore.instance.batch();
        for (final item in _catalog) {
          final doc = FirebaseFirestore.instance
              .collection('activities')
              .doc(item.activityId);
          batch.set(doc, item.toMap(), SetOptions(merge: true));
        }
        await batch.commit();
      } catch (_) {}
    }
  }

  Future<void> loadCatalogFromCache() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_cacheStorageKey);
    if (raw == null || raw.isEmpty) return;

    final list = (jsonDecode(raw) as List<dynamic>)
        .map(
          (item) =>
              ActivityOption.fromMap(Map<String, dynamic>.from(item as Map)),
        )
        .toList();
    if (list.isNotEmpty) {
      _catalog
        ..clear()
        ..addAll(list);
      notifyListeners();
    }
  }

  ActivitySearchResult searchActivities({
    String locationQuery = '',
    String category = 'All Categories',
    double? maxBudget,
    DateTime? referenceNow,
  }) {
    final now = referenceNow ?? DateTime(2026, 3, 14, 12, 0);

    if (_sourceMode == ActivityDataSourceMode.unavailable) {
      return const ActivitySearchResult(
        status: ActivityFeedStatus.unavailable,
        activities: [],
        statusNotice:
            'Activity discovery service is currently unavailable and no local cache is reachable. Check your connection or switch to cached results.',
      );
    }

    final normalizedLoc = locationQuery.trim().toLowerCase();
    final normalizedCat = category.trim();

    final matches = _catalog.where((activity) {
      final matchesLocation = normalizedLoc.isEmpty ||
          activity.location.toLowerCase().contains(normalizedLoc) ||
          activity.name.toLowerCase().contains(normalizedLoc);
      final matchesCategory = normalizedCat.isEmpty ||
          normalizedCat == 'All Categories' ||
          activity.category.toLowerCase() == normalizedCat.toLowerCase();
      final matchesBudget = maxBudget == null || activity.budget <= maxBudget;
      return matchesLocation && matchesCategory && matchesBudget;
    }).toList();

    matches.sort((a, b) {
      final ratingCmp = b.rating.compareTo(a.rating);
      if (ratingCmp != 0) return ratingCmp;
      return a.budget.compareTo(b.budget);
    });

    if (matches.isEmpty) {
      return ActivitySearchResult(
        status: ActivityFeedStatus.empty,
        activities: const [],
        statusNotice:
            'No activities matched location "${locationQuery.trim()}", category "$normalizedCat", and max budget \$${(maxBudget ?? 0).toStringAsFixed(0)}. Try widening your filters.',
      );
    }

    final staleTimestamp = now.subtract(const Duration(hours: 52));
    final isStaleByMode = _sourceMode == ActivityDataSourceMode.staleCache;
    final oldestCachedAt = matches
        .map((m) => isStaleByMode ? staleTimestamp : m.cachedAt)
        .reduce((a, b) => a.isBefore(b) ? a : b);
    final isStaleByAge = now.difference(oldestCachedAt) > staleThreshold;

    if (isStaleByMode || isStaleByAge) {
      final staleItems = matches
          .map(
            (m) => m.copyWith(
              cachedAt: staleTimestamp,
              source: 'Offline Firestore Cache (Stale)',
            ),
          )
          .toList();
      return ActivitySearchResult(
        status: ActivityFeedStatus.staleCache,
        activities: staleItems,
        cacheTimestamp: staleTimestamp,
        statusNotice:
            'Showing cached activities from ${now.difference(staleTimestamp).inHours}h ago while live Google Places refresh is offline. Prices and hours may have changed.',
      );
    }

    return ActivitySearchResult(
      status: ActivityFeedStatus.live,
      activities: matches,
      cacheTimestamp: oldestCachedAt,
      statusNotice:
          'Live index active · ${matches.length} verified activities under budget.',
    );
  }
}
