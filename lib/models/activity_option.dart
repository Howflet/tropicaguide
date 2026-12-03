class ActivityOption {
  final String activityId;
  final String name;
  final String category;
  final double budget;
  final String location;
  final String source;
  final double rating;
  final int typicalDurationMinutes;
  final DateTime cachedAt;

  const ActivityOption({
    required this.activityId,
    required this.name,
    required this.category,
    required this.budget,
    required this.location,
    required this.source,
    this.rating = 4.6,
    this.typicalDurationMinutes = 90,
    required this.cachedAt,
  });

  ActivityOption copyWith({
    String? activityId,
    String? name,
    String? category,
    double? budget,
    String? location,
    String? source,
    double? rating,
    int? typicalDurationMinutes,
    DateTime? cachedAt,
  }) {
    return ActivityOption(
      activityId: activityId ?? this.activityId,
      name: name ?? this.name,
      category: category ?? this.category,
      budget: budget ?? this.budget,
      location: location ?? this.location,
      source: source ?? this.source,
      rating: rating ?? this.rating,
      typicalDurationMinutes:
          typicalDurationMinutes ?? this.typicalDurationMinutes,
      cachedAt: cachedAt ?? this.cachedAt,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'activityId': activityId,
      'name': name,
      'category': category,
      'budget': budget,
      'location': location,
      'source': source,
      'rating': rating,
      'typicalDurationMinutes': typicalDurationMinutes,
      'cachedAt': cachedAt.toIso8601String(),
    };
  }

  factory ActivityOption.fromMap(Map<String, dynamic> map) {
    return ActivityOption(
      activityId: (map['activityId'] ?? '') as String,
      name: (map['name'] ?? '') as String,
      category: (map['category'] ?? 'Sightseeing') as String,
      budget: ((map['budget'] ?? 0.0) as num).toDouble(),
      location: (map['location'] ?? '') as String,
      source: (map['source'] ?? 'Cached Catalog') as String,
      rating: ((map['rating'] ?? 4.5) as num).toDouble(),
      typicalDurationMinutes:
          ((map['typicalDurationMinutes'] ?? 90) as num).toInt(),
      cachedAt: DateTime.parse(
        (map['cachedAt'] ?? DateTime.now().toIso8601String()) as String,
      ),
    );
  }
}

enum ActivityFeedStatus {
  live,
  staleCache,
  unavailable,
  empty,
}

class ActivitySearchResult {
  final ActivityFeedStatus status;
  final List<ActivityOption> activities;
  final DateTime? cacheTimestamp;
  final String statusNotice;

  const ActivitySearchResult({
    required this.status,
    required this.activities,
    this.cacheTimestamp,
    required this.statusNotice,
  });

  bool get isStale => status == ActivityFeedStatus.staleCache;
  bool get isUnavailable => status == ActivityFeedStatus.unavailable;
  bool get isEmpty => status == ActivityFeedStatus.empty;
  bool get isLive => status == ActivityFeedStatus.live;
}
