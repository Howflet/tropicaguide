import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/checklist_and_packing.dart';
import '../models/trip_summary.dart';

class CollaborationException implements Exception {
  final String code;
  final String message;

  const CollaborationException(this.code, this.message);

  @override
  String toString() => message;
}

class CollaborationService extends ChangeNotifier {
  static const String _checklistStorageKey = 'tropicaguide_checklists_v1';
  static const String _packingStorageKey = 'tropicaguide_packing_lists_v1';

  final bool useCloudFirebase;
  final Map<String, List<ChecklistTask>> _checklistsByTrip = {};
  final Map<String, List<ChecklistTask>> _checklistBackupsByTrip = {};
  final Map<String, List<PackingItem>> _packingByTrip = {};
  final List<SyncConflictRecord> _conflictLog = [];

  CollaborationService({this.useCloudFirebase = false}) {
    _seedDefaultLists();
  }

  List<SyncConflictRecord> conflictsForTrip(String tripId) => _conflictLog
      .where((c) => c.tripId == tripId)
      .toList()
    ..sort((a, b) => b.occurredAt.compareTo(a.occurredAt));

  bool hasChecklistBackup(String tripId) =>
      (_checklistBackupsByTrip[tripId]?.isNotEmpty ?? false);

  void _seedDefaultLists() {
    final seedTime = DateTime(2026, 3, 10, 9, 0);
    _checklistsByTrip['trip-miami-spring'] = [
      ChecklistTask(
        taskId: 'chk-miami-1',
        tripId: 'trip-miami-spring',
        label: 'Book South Beach boutique hotel rooms',
        done: true,
        assigneeUid: 'uid-howard',
        assigneeName: 'Howard Fletcher',
        version: 1,
        updatedBy: 'uid-howard',
        updatedAt: seedTime,
      ),
      ChecklistTask(
        taskId: 'chk-miami-2',
        tripId: 'trip-miami-spring',
        label: 'Reserve Biscayne double kayaks',
        done: false,
        assigneeUid: 'uid-maya',
        assigneeName: 'Maya Lin',
        version: 1,
        updatedBy: 'uid-maya',
        updatedAt: seedTime,
      ),
      ChecklistTask(
        taskId: 'chk-miami-3',
        tripId: 'trip-miami-spring',
        label: 'Confirm airport shuttle pickup times',
        done: false,
        assigneeUid: 'uid-howard',
        assigneeName: 'Howard Fletcher',
        version: 1,
        updatedBy: 'uid-howard',
        updatedAt: seedTime,
      ),
    ];

    _packingByTrip['trip-miami-spring'] = [
      PackingItem(
        itemId: 'pack-miami-1',
        tripId: 'trip-miami-spring',
        label: 'Reef-Safe Sunscreen SPF 50',
        category: 'Beach Gear',
        packed: true,
        packedByUid: 'uid-howard',
        packedByName: 'Howard Fletcher',
        version: 1,
        updatedBy: 'uid-howard',
        updatedAt: seedTime,
      ),
      PackingItem(
        itemId: 'pack-miami-2',
        tripId: 'trip-miami-spring',
        label: 'Waterproof Phone Pouch',
        category: 'Beach Gear',
        packed: false,
        version: 1,
        updatedBy: 'uid-maya',
        updatedAt: seedTime,
      ),
      PackingItem(
        itemId: 'pack-miami-3',
        tripId: 'trip-miami-spring',
        label: 'Portable Power Bank & Cables',
        category: 'Electronics',
        packed: false,
        version: 1,
        updatedBy: 'uid-howard',
        updatedAt: seedTime,
      ),
      PackingItem(
        itemId: 'pack-miami-4',
        tripId: 'trip-miami-spring',
        label: 'Group First-Aid Kit',
        category: 'Essentials',
        packed: false,
        version: 1,
        updatedBy: 'uid-howard',
        updatedAt: seedTime,
      ),
    ];
  }

  List<ChecklistTask> checklistForTrip(String tripId) =>
      List.unmodifiable(_checklistsByTrip[tripId] ?? const <ChecklistTask>[]);

  List<PackingItem> packingListForTrip(String tripId) =>
      List.unmodifiable(_packingByTrip[tripId] ?? const <PackingItem>[]);

  void _ensureCanEdit(TripSummary trip, String actorUid) {
    if (!trip.canEdit(actorUid)) {
      throw const CollaborationException(
        'permission-denied',
        'Only trip owners and editors can modify checklists or packing lists.',
      );
    }
  }

  Future<void> saveToLocalCache() async {
    final prefs = await SharedPreferences.getInstance();
    final checklistJson = <String, dynamic>{};
    for (final entry in _checklistsByTrip.entries) {
      checklistJson[entry.key] = entry.value.map((e) => e.toMap()).toList();
    }
    final packingJson = <String, dynamic>{};
    for (final entry in _packingByTrip.entries) {
      packingJson[entry.key] = entry.value.map((e) => e.toMap()).toList();
    }
    await prefs.setString(_checklistStorageKey, jsonEncode(checklistJson));
    await prefs.setString(_packingStorageKey, jsonEncode(packingJson));
  }

  Future<void> loadFromLocalCache() async {
    final prefs = await SharedPreferences.getInstance();
    final rawChecklist = prefs.getString(_checklistStorageKey);
    if (rawChecklist != null && rawChecklist.isNotEmpty) {
      final decoded = jsonDecode(rawChecklist) as Map<String, dynamic>;
      _checklistsByTrip.clear();
      for (final entry in decoded.entries) {
        _checklistsByTrip[entry.key] = (entry.value as List<dynamic>)
            .map(
              (e) => ChecklistTask.fromMap(
                Map<String, dynamic>.from(e as Map),
              ),
            )
            .toList();
      }
    }

    final rawPacking = prefs.getString(_packingStorageKey);
    if (rawPacking != null && rawPacking.isNotEmpty) {
      final decoded = jsonDecode(rawPacking) as Map<String, dynamic>;
      _packingByTrip.clear();
      for (final entry in decoded.entries) {
        _packingByTrip[entry.key] = (entry.value as List<dynamic>)
            .map(
              (e) => PackingItem.fromMap(
                Map<String, dynamic>.from(e as Map),
              ),
            )
            .toList();
      }
    }
    notifyListeners();
  }

  // -------------------- CHECKLIST OPERATIONS --------------------

  Future<ChecklistTask> addChecklistTask({
    required TripSummary trip,
    required String actorUid,
    required String label,
    required String assigneeUid,
    required String assigneeName,
  }) async {
    _ensureCanEdit(trip, actorUid);
    final trimmed = label.trim();
    if (trimmed.isEmpty) {
      throw const CollaborationException(
        'invalid-label',
        'Checklist task label cannot be empty.',
      );
    }

    final task = ChecklistTask(
      taskId: 'chk-${DateTime.now().microsecondsSinceEpoch}',
      tripId: trip.tripId,
      label: trimmed,
      done: false,
      assigneeUid: assigneeUid,
      assigneeName: assigneeName,
      version: 1,
      updatedBy: actorUid,
      updatedAt: DateTime.now(),
    );

    final list = _checklistsByTrip.putIfAbsent(trip.tripId, () => []);
    list.add(task);
    await saveToLocalCache();

    if (useCloudFirebase) {
      try {
        await FirebaseFirestore.instance
            .collection('checklists')
            .doc(task.taskId)
            .set(task.toMap());
      } catch (_) {}
    }
    notifyListeners();
    return task;
  }

  Future<ChecklistTask> toggleChecklistTask({
    required TripSummary trip,
    required String actorUid,
    required String taskId,
    bool? targetDoneState,
  }) async {
    _ensureCanEdit(trip, actorUid);
    final list = _checklistsByTrip[trip.tripId];
    if (list == null) {
      throw const CollaborationException(
        'not-found',
        'Checklist task not found.',
      );
    }
    final index = list.indexWhere((t) => t.taskId == taskId);
    if (index == -1) {
      throw const CollaborationException(
        'not-found',
        'Checklist task not found.',
      );
    }

    final current = list[index];
    final nextDone = targetDoneState ?? !current.done;
    final updated = current.copyWith(
      done: nextDone,
      version: current.version + 1,
      updatedBy: actorUid,
      updatedAt: DateTime.now(),
    );
    list[index] = updated;
    await saveToLocalCache();
    notifyListeners();
    return updated;
  }

  Future<ChecklistTask> reassignChecklistTask({
    required TripSummary trip,
    required String actorUid,
    required String taskId,
    required String assigneeUid,
    required String assigneeName,
  }) async {
    _ensureCanEdit(trip, actorUid);
    final list = _checklistsByTrip[trip.tripId];
    if (list == null) {
      throw const CollaborationException(
        'not-found',
        'Checklist task not found.',
      );
    }
    final index = list.indexWhere((t) => t.taskId == taskId);
    if (index == -1) {
      throw const CollaborationException(
        'not-found',
        'Checklist task not found.',
      );
    }

    final current = list[index];
    final updated = current.copyWith(
      assigneeUid: assigneeUid,
      assigneeName: assigneeName,
      version: current.version + 1,
      updatedBy: actorUid,
      updatedAt: DateTime.now(),
    );
    list[index] = updated;
    await saveToLocalCache();
    notifyListeners();
    return updated;
  }

  Future<void> resetChecklistCompletion({
    required TripSummary trip,
    required String actorUid,
  }) async {
    _ensureCanEdit(trip, actorUid);
    final list = _checklistsByTrip[trip.tripId];
    if (list == null || list.isEmpty) return;

    // Save snapshot prior to reset so restoreChecklistCompletion can recover state
    _checklistBackupsByTrip[trip.tripId] = List<ChecklistTask>.from(list);

    final now = DateTime.now();
    for (var i = 0; i < list.length; i++) {
      list[i] = list[i].copyWith(
        done: false,
        version: list[i].version + 1,
        updatedBy: actorUid,
        updatedAt: now,
      );
    }
    await saveToLocalCache();
    notifyListeners();
  }

  Future<void> restoreChecklistCompletion({
    required TripSummary trip,
    required String actorUid,
  }) async {
    _ensureCanEdit(trip, actorUid);
    final backup = _checklistBackupsByTrip[trip.tripId];
    if (backup == null || backup.isEmpty) {
      throw const CollaborationException(
        'no-backup',
        'No prior checklist state available to restore.',
      );
    }
    _checklistsByTrip[trip.tripId] = List<ChecklistTask>.from(backup);
    _checklistBackupsByTrip.remove(trip.tripId);
    await saveToLocalCache();
    notifyListeners();
  }

  // -------------------- PACKING LIST & CONCURRENCY (TRO-U1) --------------------

  Future<PackingItem> addPackingItem({
    required TripSummary trip,
    required String actorUid,
    required String label,
    String category = 'Essentials',
  }) async {
    _ensureCanEdit(trip, actorUid);
    final trimmed = label.trim();
    if (trimmed.isEmpty) {
      throw const CollaborationException(
        'invalid-label',
        'Packing item label cannot be empty.',
      );
    }

    final list = _packingByTrip.putIfAbsent(trip.tripId, () => []);
    final normalized = trimmed.toLowerCase();
    final duplicateExists = list.any(
      (item) => item.normalizedLabel == normalized,
    );
    if (duplicateExists) {
      throw CollaborationException(
        'duplicate-item',
        '"$trimmed" is already on this shared packing list.',
      );
    }

    final item = PackingItem(
      itemId: 'pack-${DateTime.now().microsecondsSinceEpoch}',
      tripId: trip.tripId,
      label: trimmed,
      category: category,
      packed: false,
      version: 1,
      updatedBy: actorUid,
      updatedAt: DateTime.now(),
    );
    list.add(item);
    await saveToLocalCache();

    if (useCloudFirebase) {
      try {
        await FirebaseFirestore.instance
            .collection('packingLists')
            .doc(item.itemId)
            .set(item.toMap());
      } catch (_) {}
    }
    notifyListeners();
    return item;
  }

  /// Atomic per-item check-off with optimistic version compare-and-set.
  /// - If [expectedVersion] matches the item's current version, applies the update and increments version.
  /// - If [expectedVersion] is stale (another member modified the same item concurrently):
  ///   - When both actors requested the same `desiredPacked` state (e.g., two travelers checking off
  ///     the same packing item at the same time), resolves idempotently without duplicating the item
  ///     or double-toggling it back to unpacked, and records a conflict resolution audit entry.
  ///   - When the two actors requested opposing states on the same base version, preserves the
  ///     committed winner and logs the conflict resolution banner for the second actor.
  Future<PackingItem> setPackingItemStateAtomically({
    required TripSummary trip,
    required String actorUid,
    required String actorName,
    required String itemId,
    required bool desiredPacked,
    int? expectedVersion,
  }) async {
    _ensureCanEdit(trip, actorUid);
    final list = _packingByTrip[trip.tripId];
    if (list == null) {
      throw const CollaborationException(
        'not-found',
        'Packing item not found.',
      );
    }
    final index = list.indexWhere((i) => i.itemId == itemId);
    if (index == -1) {
      throw const CollaborationException(
        'not-found',
        'Packing item not found.',
      );
    }

    final current = list[index];
    final baseVersion = expectedVersion ?? current.version;

    // Concurrent edit detected on the same item (baseVersion < current.version)
    if (baseVersion < current.version) {
      final firstWinner = current.packedByName ?? current.updatedBy;
      if (current.packed == desiredPacked) {
        final conflict = SyncConflictRecord(
          conflictId: 'conf-${DateTime.now().microsecondsSinceEpoch}',
          tripId: trip.tripId,
          targetId: current.itemId,
          targetLabel: current.label,
          firstActorName: firstWinner,
          secondActorName: actorName,
          wasIdempotentNoOp: true,
          resolutionSummary:
              'Simultaneous check-off on "${current.label}" (base v$baseVersion → v${current.version}): $firstWinner and $actorName both marked packed. Applied once idempotently with zero duplicates.',
          occurredAt: DateTime.now(),
        );
        _conflictLog.add(conflict);
        notifyListeners();
        return current;
      } else {
        final conflict = SyncConflictRecord(
          conflictId: 'conf-${DateTime.now().microsecondsSinceEpoch}',
          tripId: trip.tripId,
          targetId: current.itemId,
          targetLabel: current.label,
          firstActorName: firstWinner,
          secondActorName: actorName,
          wasIdempotentNoOp: false,
          resolutionSummary:
              'Version conflict on "${current.label}" (base v$baseVersion vs committed v${current.version} by $firstWinner). Preserved committed state and refreshed client.',
          occurredAt: DateTime.now(),
        );
        _conflictLog.add(conflict);
        notifyListeners();
        return current;
      }
    }

    // Normal atomic per-item write (does not touch any sibling packing items)
    final updated = current.copyWith(
      packed: desiredPacked,
      packedByUid: desiredPacked ? actorUid : null,
      packedByName: desiredPacked ? actorName : null,
      clearPackedBy: !desiredPacked,
      version: current.version + 1,
      updatedBy: actorUid,
      updatedAt: DateTime.now(),
    );
    list[index] = updated;
    await saveToLocalCache();
    notifyListeners();
    return updated;
  }

  /// Demonstrates two members simultaneously checking off the same packing item
  /// from the same snapshot version (TRO-U1 live demonstration helper).
  Future<SyncConflictRecord> simulateSimultaneousCheckOff({
    required TripSummary trip,
    required String itemId,
    String firstUid = 'uid-howard',
    String firstName = 'Howard Fletcher',
    String secondUid = 'uid-maya',
    String secondName = 'Maya Lin',
  }) async {
    final list = _packingByTrip[trip.tripId];
    if (list == null) {
      throw const CollaborationException(
        'not-found',
        'Packing list not found.',
      );
    }
    final index = list.indexWhere((i) => i.itemId == itemId);
    if (index == -1) {
      throw const CollaborationException(
        'not-found',
        'Packing item not found.',
      );
    }

    // Ensure item starts unpacked at a known snapshot version
    final startItem = list[index].copyWith(
      packed: false,
      clearPackedBy: true,
    );
    list[index] = startItem;
    final sharedSnapshotVersion = startItem.version;

    // Both Howard and Maya tap "Check off" against the exact same sharedSnapshotVersion
    await setPackingItemStateAtomically(
      trip: trip,
      actorUid: firstUid,
      actorName: firstName,
      itemId: itemId,
      desiredPacked: true,
      expectedVersion: sharedSnapshotVersion,
    );
    await setPackingItemStateAtomically(
      trip: trip,
      actorUid: secondUid,
      actorName: secondName,
      itemId: itemId,
      desiredPacked: true,
      expectedVersion: sharedSnapshotVersion,
    );

    return conflictsForTrip(trip.tripId).first;
  }
}
