class ItineraryItem {
  final String itemId;
  final String tripId;
  final DateTime date;
  final String title;
  final String location;
  final String category;
  final int startMinutes;
  final int endMinutes;
  final double estimatedCost;
  final int order;
  final String? photoUrl;
  final String updatedBy;
  final DateTime updatedAt;

  const ItineraryItem({
    required this.itemId,
    required this.tripId,
    required this.date,
    required this.title,
    required this.location,
    this.category = 'Sightseeing',
    required this.startMinutes,
    required this.endMinutes,
    this.estimatedCost = 0.0,
    required this.order,
    this.photoUrl,
    required this.updatedBy,
    required this.updatedAt,
  });

  ItineraryItem copyWith({
    String? itemId,
    String? tripId,
    DateTime? date,
    String? title,
    String? location,
    String? category,
    int? startMinutes,
    int? endMinutes,
    double? estimatedCost,
    int? order,
    String? photoUrl,
    String? updatedBy,
    DateTime? updatedAt,
  }) {
    return ItineraryItem(
      itemId: itemId ?? this.itemId,
      tripId: tripId ?? this.tripId,
      date: date ?? this.date,
      title: title ?? this.title,
      location: location ?? this.location,
      category: category ?? this.category,
      startMinutes: startMinutes ?? this.startMinutes,
      endMinutes: endMinutes ?? this.endMinutes,
      estimatedCost: estimatedCost ?? this.estimatedCost,
      order: order ?? this.order,
      photoUrl: photoUrl ?? this.photoUrl,
      updatedBy: updatedBy ?? this.updatedBy,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  String get formattedTimeRange =>
      '${formatMinutes(startMinutes)} – ${formatMinutes(endMinutes)}';

  static String formatMinutes(int totalMinutes) {
    final hours24 = (totalMinutes ~/ 60) % 24;
    final minutes = totalMinutes % 60;
    final period = hours24 >= 12 ? 'PM' : 'AM';
    final hours12 = hours24 % 12 == 0 ? 12 : hours24 % 12;
    final hStr = hours12.toString().padLeft(2, '0');
    final mStr = minutes.toString().padLeft(2, '0');
    return '$hStr:$mStr $period';
  }

  static int? parseTimeInput(String input) {
    final trimmed = input.trim().toUpperCase();
    final regex = RegExp(r'^(\d{1,2}):(\d{2})(?:\s*(AM|PM))?$');
    final match = regex.firstMatch(trimmed);
    if (match == null) return null;

    var hour = int.tryParse(match.group(1)!) ?? -1;
    final minute = int.tryParse(match.group(2)!) ?? -1;
    final meridiem = match.group(3);

    if (minute < 0 || minute > 59) return null;

    if (meridiem != null) {
      if (hour < 1 || hour > 12) return null;
      if (meridiem == 'PM' && hour != 12) hour += 12;
      if (meridiem == 'AM' && hour == 12) hour = 0;
    } else {
      if (hour < 0 || hour > 23) return null;
    }

    return hour * 60 + minute;
  }

  static bool isSameCalendarDay(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  bool overlapsWith(ItineraryItem other) {
    if (itemId == other.itemId) return false;
    if (!isSameCalendarDay(date, other.date)) return false;
    return startMinutes < other.endMinutes && endMinutes > other.startMinutes;
  }

  Map<String, dynamic> toMap() {
    return {
      'itemId': itemId,
      'tripId': tripId,
      'date': DateTime(date.year, date.month, date.day).toIso8601String(),
      'title': title,
      'location': location,
      'category': category,
      'startMinutes': startMinutes,
      'endMinutes': endMinutes,
      'startTime': formatMinutes(startMinutes),
      'endTime': formatMinutes(endMinutes),
      'estimatedCost': estimatedCost,
      'order': order,
      'photoUrl': photoUrl,
      'updatedBy': updatedBy,
      'updatedAt': updatedAt.toIso8601String(),
    };
  }

  factory ItineraryItem.fromMap(Map<String, dynamic> map) {
    return ItineraryItem(
      itemId: (map['itemId'] ?? '') as String,
      tripId: (map['tripId'] ?? '') as String,
      date: DateTime.parse(
        (map['date'] ?? DateTime.now().toIso8601String()) as String,
      ),
      title: (map['title'] ?? '') as String,
      location: (map['location'] ?? '') as String,
      category: (map['category'] ?? 'Sightseeing') as String,
      startMinutes: ((map['startMinutes'] ?? 540) as num).toInt(),
      endMinutes: ((map['endMinutes'] ?? 600) as num).toInt(),
      estimatedCost: ((map['estimatedCost'] ?? 0.0) as num).toDouble(),
      order: ((map['order'] ?? 0) as num).toInt(),
      photoUrl: map['photoUrl'] as String?,
      updatedBy: (map['updatedBy'] ?? 'uid-howard') as String,
      updatedAt: DateTime.parse(
        (map['updatedAt'] ?? DateTime.now().toIso8601String()) as String,
      ),
    );
  }
}

class ScheduleOverlapPair {
  final ItineraryItem first;
  final ItineraryItem second;

  const ScheduleOverlapPair({
    required this.first,
    required this.second,
  });

  String get summary =>
      '${first.title} (${first.formattedTimeRange}) overlaps with ${second.title} (${second.formattedTimeRange})';
}
