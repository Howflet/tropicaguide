class ChecklistTask {
  final String taskId;
  final String tripId;
  final String label;
  final bool done;
  final String assigneeUid;
  final String assigneeName;
  final int version;
  final String updatedBy;
  final DateTime updatedAt;

  const ChecklistTask({
    required this.taskId,
    required this.tripId,
    required this.label,
    this.done = false,
    required this.assigneeUid,
    required this.assigneeName,
    this.version = 1,
    required this.updatedBy,
    required this.updatedAt,
  });

  ChecklistTask copyWith({
    String? taskId,
    String? tripId,
    String? label,
    bool? done,
    String? assigneeUid,
    String? assigneeName,
    int? version,
    String? updatedBy,
    DateTime? updatedAt,
  }) {
    return ChecklistTask(
      taskId: taskId ?? this.taskId,
      tripId: tripId ?? this.tripId,
      label: label ?? this.label,
      done: done ?? this.done,
      assigneeUid: assigneeUid ?? this.assigneeUid,
      assigneeName: assigneeName ?? this.assigneeName,
      version: version ?? this.version,
      updatedBy: updatedBy ?? this.updatedBy,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'taskId': taskId,
      'tripId': tripId,
      'label': label,
      'done': done,
      'assigneeUid': assigneeUid,
      'assigneeName': assigneeName,
      'version': version,
      'updatedBy': updatedBy,
      'updatedAt': updatedAt.toIso8601String(),
    };
  }

  factory ChecklistTask.fromMap(Map<String, dynamic> map) {
    return ChecklistTask(
      taskId: (map['taskId'] ?? '') as String,
      tripId: (map['tripId'] ?? '') as String,
      label: (map['label'] ?? '') as String,
      done: (map['done'] ?? false) as bool,
      assigneeUid: (map['assigneeUid'] ?? 'uid-howard') as String,
      assigneeName: (map['assigneeName'] ?? 'Howard Fletcher') as String,
      version: ((map['version'] ?? 1) as num).toInt(),
      updatedBy: (map['updatedBy'] ?? 'uid-howard') as String,
      updatedAt: DateTime.parse(
        (map['updatedAt'] ?? DateTime.now().toIso8601String()) as String,
      ),
    );
  }
}

class PackingItem {
  final String itemId;
  final String tripId;
  final String label;
  final String category;
  final bool packed;
  final String? packedByUid;
  final String? packedByName;
  final int version;
  final String updatedBy;
  final DateTime updatedAt;

  const PackingItem({
    required this.itemId,
    required this.tripId,
    required this.label,
    this.category = 'Essentials',
    this.packed = false,
    this.packedByUid,
    this.packedByName,
    this.version = 1,
    required this.updatedBy,
    required this.updatedAt,
  });

  String get normalizedLabel => label.trim().toLowerCase();

  PackingItem copyWith({
    String? itemId,
    String? tripId,
    String? label,
    String? category,
    bool? packed,
    String? packedByUid,
    String? packedByName,
    bool clearPackedBy = false,
    int? version,
    String? updatedBy,
    DateTime? updatedAt,
  }) {
    return PackingItem(
      itemId: itemId ?? this.itemId,
      tripId: tripId ?? this.tripId,
      label: label ?? this.label,
      category: category ?? this.category,
      packed: packed ?? this.packed,
      packedByUid: clearPackedBy ? null : (packedByUid ?? this.packedByUid),
      packedByName: clearPackedBy ? null : (packedByName ?? this.packedByName),
      version: version ?? this.version,
      updatedBy: updatedBy ?? this.updatedBy,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'itemId': itemId,
      'tripId': tripId,
      'label': label,
      'category': category,
      'packed': packed,
      'packedBy': packedByUid,
      'packedByName': packedByName,
      'version': version,
      'updatedBy': updatedBy,
      'updatedAt': updatedAt.toIso8601String(),
    };
  }

  factory PackingItem.fromMap(Map<String, dynamic> map) {
    return PackingItem(
      itemId: (map['itemId'] ?? '') as String,
      tripId: (map['tripId'] ?? '') as String,
      label: (map['label'] ?? '') as String,
      category: (map['category'] ?? 'Essentials') as String,
      packed: (map['packed'] ?? false) as bool,
      packedByUid: map['packedBy'] as String?,
      packedByName: map['packedByName'] as String?,
      version: ((map['version'] ?? 1) as num).toInt(),
      updatedBy: (map['updatedBy'] ?? 'uid-howard') as String,
      updatedAt: DateTime.parse(
        (map['updatedAt'] ?? DateTime.now().toIso8601String()) as String,
      ),
    );
  }
}

class SyncConflictRecord {
  final String conflictId;
  final String tripId;
  final String targetId;
  final String targetLabel;
  final String firstActorName;
  final String secondActorName;
  final String resolutionSummary;
  final bool wasIdempotentNoOp;
  final DateTime occurredAt;

  const SyncConflictRecord({
    required this.conflictId,
    required this.tripId,
    required this.targetId,
    required this.targetLabel,
    required this.firstActorName,
    required this.secondActorName,
    required this.resolutionSummary,
    required this.wasIdempotentNoOp,
    required this.occurredAt,
  });
}
