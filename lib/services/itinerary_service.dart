import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/itinerary_item.dart';
import '../models/trip_summary.dart';

class ItineraryException implements Exception {
  final String code;
  final String message;

  const ItineraryException(this.code, this.message);

  @override
  String toString() => message;
}

class ItineraryService extends ChangeNotifier {
  static const String _storageKey = 'tropicaguide_itinerary_items_v1';

  final bool useCloudFirebase;
  final bool useCloudStorage;
  final Map<String, List<ItineraryItem>> _itemsByTrip = {};
  final Map<String, double> _uploadProgressByItem = {};

  ItineraryService({
    this.useCloudFirebase = false,
    this.useCloudStorage = false,
    Map<String, List<ItineraryItem>>? initialItems,
  }) {
    if (initialItems != null) {
      for (final entry in initialItems.entries) {
        _itemsByTrip[entry.key] = List<ItineraryItem>.from(entry.value);
      }
    } else {
      _seedDefaultItinerary();
    }
  }

  void _seedDefaultItinerary() {
    final now = DateTime(2026, 3, 14, 8, 0);
    _itemsByTrip['trip-miami-spring'] = [
      ItineraryItem(
        itemId: 'item-miami-1',
        tripId: 'trip-miami-spring',
        date: DateTime(2026, 3, 14),
        title: 'South Beach Morning Walk',
        location: 'Ocean Drive, Miami Beach',
        category: 'Beach & Water',
        startMinutes: 9 * 60,
        endMinutes: 10 * 60 + 30,
        estimatedCost: 0.0,
        order: 0,
        updatedBy: 'uid-howard',
        updatedAt: now,
      ),
      ItineraryItem(
        itemId: 'item-miami-2',
        tripId: 'trip-miami-spring',
        date: DateTime(2026, 3, 14),
        title: 'Little Havana Food Tour',
        location: 'Calle Ocho, Miami',
        category: 'Local Food',
        startMinutes: 11 * 60,
        endMinutes: 13 * 60 + 30,
        estimatedCost: 65.0,
        order: 1,
        updatedBy: 'uid-howard',
        updatedAt: now,
      ),
      ItineraryItem(
        itemId: 'item-miami-3',
        tripId: 'trip-miami-spring',
        date: DateTime(2026, 3, 14),
        title: 'Biscayne Bay Kayaking',
        location: 'Key Biscayne Marina',
        category: 'Outdoor Adventure',
        startMinutes: 13 * 60,
        endMinutes: 15 * 60,
        estimatedCost: 55.0,
        order: 2,
        photoUrl: 'https://storage.googleapis.com/tropicaguide-mad26.firebasestorage.app/trips/trip-miami-spring/biscayne_kayak.jpg',
        updatedBy: 'uid-maya',
        updatedAt: now,
      ),
      ItineraryItem(
        itemId: 'item-miami-4',
        tripId: 'trip-miami-spring',
        date: DateTime(2026, 3, 15),
        title: 'Wynwood Walls Street Art Walk',
        location: '2516 NW 2nd Ave, Miami',
        category: 'History & Culture',
        startMinutes: 10 * 60,
        endMinutes: 12 * 60,
        estimatedCost: 15.0,
        order: 0,
        updatedBy: 'uid-howard',
        updatedAt: now,
      ),
    ];

    _itemsByTrip['trip-san-juan'] = [
      ItineraryItem(
        itemId: 'item-sj-1',
        tripId: 'trip-san-juan',
        date: DateTime(2026, 12, 18),
        title: 'Castillo San Felipe del Morro Tour',
        location: 'Old San Juan, PR',
        category: 'History & Culture',
        startMinutes: 9 * 60 + 30,
        endMinutes: 11 * 60 + 30,
        estimatedCost: 10.0,
        order: 0,
        updatedBy: 'uid-howard',
        updatedAt: now,
      ),
    ];
  }

  double? uploadProgressFor(String itemId) => _uploadProgressByItem[itemId];

  List<DateTime> tripDays(TripSummary trip) {
    final start = DateTime(
      trip.startDate.year,
      trip.startDate.month,
      trip.startDate.day,
    );
    final end = DateTime(
      trip.endDate.year,
      trip.endDate.month,
      trip.endDate.day,
    );
    final days = <DateTime>[];
    var cursor = start;
    while (!cursor.isAfter(end)) {
      days.add(cursor);
      cursor = DateTime(cursor.year, cursor.month, cursor.day + 1);
    }
    return days;
  }

  List<ItineraryItem> itemsForTripAndDate(String tripId, DateTime date) {
    final items = (_itemsByTrip[tripId] ?? const <ItineraryItem>[])
        .where((item) => ItineraryItem.isSameCalendarDay(item.date, date))
        .toList();
    items.sort((a, b) {
      final orderCmp = a.order.compareTo(b.order);
      if (orderCmp != 0) return orderCmp;
      return a.startMinutes.compareTo(b.startMinutes);
    });
    return items;
  }

  List<ItineraryItem> allItemsForTrip(String tripId) {
    final items = List<ItineraryItem>.from(
      _itemsByTrip[tripId] ?? const <ItineraryItem>[],
    );
    items.sort((a, b) {
      final dayCmp = a.date.compareTo(b.date);
      if (dayCmp != 0) return dayCmp;
      return a.order.compareTo(b.order);
    });
    return items;
  }

  List<ScheduleOverlapPair> detectOverlapsForDate(
    String tripId,
    DateTime date,
  ) {
    final items = itemsForTripAndDate(tripId, date);
    final pairs = <ScheduleOverlapPair>[];
    for (var i = 0; i < items.length; i++) {
      for (var j = i + 1; j < items.length; j++) {
        if (items[i].overlapsWith(items[j])) {
          pairs.add(ScheduleOverlapPair(first: items[i], second: items[j]));
        }
      }
    }
    return pairs;
  }

  Set<String> overlappingItemIdsForDate(String tripId, DateTime date) {
    final overlaps = detectOverlapsForDate(tripId, date);
    final ids = <String>{};
    for (final pair in overlaps) {
      ids.add(pair.first.itemId);
      ids.add(pair.second.itemId);
    }
    return ids;
  }

  Future<void> saveToLocalCache() async {
    final prefs = await SharedPreferences.getInstance();
    final serialized = <String, dynamic>{};
    for (final entry in _itemsByTrip.entries) {
      serialized[entry.key] = entry.value.map((e) => e.toMap()).toList();
    }
    await prefs.setString(_storageKey, jsonEncode(serialized));
  }

  Future<void> loadFromLocalCache() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_storageKey);
    if (raw == null || raw.isEmpty) return;

    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    _itemsByTrip.clear();
    for (final entry in decoded.entries) {
      final list = (entry.value as List<dynamic>)
          .map((item) => ItineraryItem.fromMap(Map<String, dynamic>.from(item as Map)))
          .toList();
      _itemsByTrip[entry.key] = list;
    }
    notifyListeners();
  }

  void _ensureCanEdit(TripSummary trip, String actorUid) {
    if (!trip.canEdit(actorUid)) {
      throw const ItineraryException(
        'permission-denied',
        'Only trip owners and editors can modify itinerary items.',
      );
    }
  }

  void _validateItemFields({
    required String title,
    required String location,
    required int startMinutes,
    required int endMinutes,
    required double estimatedCost,
  }) {
    if (title.trim().isEmpty) {
      throw const ItineraryException(
        'invalid-title',
        'Itinerary item title cannot be empty.',
      );
    }
    if (location.trim().isEmpty) {
      throw const ItineraryException(
        'invalid-location',
        'Location is required for an itinerary item.',
      );
    }
    if (endMinutes <= startMinutes) {
      throw const ItineraryException(
        'invalid-time-range',
        'End time must be after start time.',
      );
    }
    if (estimatedCost < 0) {
      throw const ItineraryException(
        'invalid-cost',
        'Estimated cost cannot be negative.',
      );
    }
  }

  Future<ItineraryItem> addItineraryItem({
    required TripSummary trip,
    required String actorUid,
    required DateTime date,
    required String title,
    required String location,
    String category = 'Sightseeing',
    required int startMinutes,
    required int endMinutes,
    double estimatedCost = 0.0,
    String? photoUrl,
  }) async {
    _ensureCanEdit(trip, actorUid);
    _validateItemFields(
      title: title,
      location: location,
      startMinutes: startMinutes,
      endMinutes: endMinutes,
      estimatedCost: estimatedCost,
    );

    final dayItems = itemsForTripAndDate(trip.tripId, date);
    final nextOrder = dayItems.length;
    final item = ItineraryItem(
      itemId: 'item-${DateTime.now().microsecondsSinceEpoch}',
      tripId: trip.tripId,
      date: DateTime(date.year, date.month, date.day),
      title: title.trim(),
      location: location.trim(),
      category: category,
      startMinutes: startMinutes,
      endMinutes: endMinutes,
      estimatedCost: estimatedCost,
      order: nextOrder,
      photoUrl: photoUrl,
      updatedBy: actorUid,
      updatedAt: DateTime.now(),
    );

    final tripItems = _itemsByTrip.putIfAbsent(trip.tripId, () => []);
    tripItems.add(item);

    await saveToLocalCache();
    if (useCloudFirebase) {
      try {
        await FirebaseFirestore.instance
            .collection('itineraryItems')
            .doc(item.itemId)
            .set(item.toMap());
      } catch (_) {}
    }

    notifyListeners();
    return item;
  }

  Future<ItineraryItem> updateItineraryItem({
    required TripSummary trip,
    required String actorUid,
    required String itemId,
    DateTime? date,
    String? title,
    String? location,
    String? category,
    int? startMinutes,
    int? endMinutes,
    double? estimatedCost,
    String? photoUrl,
  }) async {
    _ensureCanEdit(trip, actorUid);
    final tripItems = _itemsByTrip[trip.tripId];
    if (tripItems == null) {
      throw const ItineraryException('not-found', 'Itinerary item not found.');
    }
    final index = tripItems.indexWhere((e) => e.itemId == itemId);
    if (index == -1) {
      throw const ItineraryException('not-found', 'Itinerary item not found.');
    }

    final existing = tripItems[index];
    final nextTitle = title ?? existing.title;
    final nextLocation = location ?? existing.location;
    final nextStart = startMinutes ?? existing.startMinutes;
    final nextEnd = endMinutes ?? existing.endMinutes;
    final nextCost = estimatedCost ?? existing.estimatedCost;

    _validateItemFields(
      title: nextTitle,
      location: nextLocation,
      startMinutes: nextStart,
      endMinutes: nextEnd,
      estimatedCost: nextCost,
    );

    final updated = existing.copyWith(
      date: date != null
          ? DateTime(date.year, date.month, date.day)
          : existing.date,
      title: nextTitle.trim(),
      location: nextLocation.trim(),
      category: category ?? existing.category,
      startMinutes: nextStart,
      endMinutes: nextEnd,
      estimatedCost: nextCost,
      photoUrl: photoUrl ?? existing.photoUrl,
      updatedBy: actorUid,
      updatedAt: DateTime.now(),
    );

    tripItems[index] = updated;
    await saveToLocalCache();

    if (useCloudFirebase) {
      try {
        await FirebaseFirestore.instance
            .collection('itineraryItems')
            .doc(updated.itemId)
            .set(updated.toMap(), SetOptions(merge: true));
      } catch (_) {}
    }

    notifyListeners();
    return updated;
  }

  Future<void> deleteItineraryItem({
    required TripSummary trip,
    required String actorUid,
    required String itemId,
  }) async {
    _ensureCanEdit(trip, actorUid);
    final tripItems = _itemsByTrip[trip.tripId];
    if (tripItems == null) return;

    ItineraryItem? removed;
    for (final item in tripItems) {
      if (item.itemId == itemId) {
        removed = item;
        break;
      }
    }
    if (removed == null) return;

    tripItems.removeWhere((e) => e.itemId == itemId);
    _resequenceDayOrders(trip.tripId, removed.date);
    await saveToLocalCache();

    if (useCloudFirebase) {
      try {
        await FirebaseFirestore.instance
            .collection('itineraryItems')
            .doc(itemId)
            .delete();
      } catch (_) {}
    }
    notifyListeners();
  }

  Future<List<ItineraryItem>> reorderItemsForDate({
    required TripSummary trip,
    required String actorUid,
    required DateTime date,
    required int oldIndex,
    required int newIndex,
    bool preAdjustedIndex = false,
  }) async {
    _ensureCanEdit(trip, actorUid);
    final dayItems = itemsForTripAndDate(trip.tripId, date);
    if (oldIndex < 0 || oldIndex >= dayItems.length) {
      throw const ItineraryException('invalid-index', 'Invalid source index.');
    }

    var adjustedNewIndex = newIndex;
    if (!preAdjustedIndex && oldIndex < adjustedNewIndex) {
      adjustedNewIndex -= 1;
    }
    adjustedNewIndex = adjustedNewIndex.clamp(0, dayItems.length - 1);

    final moved = dayItems.removeAt(oldIndex);
    dayItems.insert(adjustedNewIndex, moved);

    final tripItems = _itemsByTrip[trip.tripId] ?? [];
    final now = DateTime.now();
    for (var i = 0; i < dayItems.length; i++) {
      final reordered = dayItems[i].copyWith(
        order: i,
        updatedBy: actorUid,
        updatedAt: now,
      );
      dayItems[i] = reordered;
      final masterIdx = tripItems.indexWhere(
        (e) => e.itemId == reordered.itemId,
      );
      if (masterIdx != -1) {
        tripItems[masterIdx] = reordered;
      }
    }

    // Optimistic UI notification before persistence completes
    notifyListeners();
    await saveToLocalCache();

    if (useCloudFirebase) {
      try {
        final batch = FirebaseFirestore.instance.batch();
        for (final item in dayItems) {
          final docRef = FirebaseFirestore.instance
              .collection('itineraryItems')
              .doc(item.itemId);
          batch.update(docRef, {
            'order': item.order,
            'updatedBy': actorUid,
            'updatedAt': now.toIso8601String(),
          });
        }
        await batch.commit();
      } catch (_) {}
    }

    return dayItems;
  }

  Future<String> uploadItemPhotoWithProgress({
    required TripSummary trip,
    required String actorUid,
    required String itemId,
    required String fileName,
    int fileSizeBytes = 1024 * 512,
  }) async {
    _ensureCanEdit(trip, actorUid);
    final cleanName = fileName.trim();
    if (cleanName.isEmpty) {
      throw const ItineraryException(
        'invalid-file',
        'Please select a valid image file to upload.',
      );
    }
    final lower = cleanName.toLowerCase();
    final isAllowedImage = lower.endsWith('.jpg') ||
        lower.endsWith('.jpeg') ||
        lower.endsWith('.png') ||
        lower.endsWith('.webp');
    if (!isAllowedImage) {
      throw const ItineraryException(
        'invalid-content-type',
        'Only image files (.jpg, .png, .webp) are allowed by storage rules.',
      );
    }
    if (fileSizeBytes > 8 * 1024 * 1024) {
      throw const ItineraryException(
        'file-too-large',
        'Trip photo exceeds the 8 MB Cloud Storage size limit.',
      );
    }

    final String storageUrl;
    if (useCloudStorage) {
      try {
        // A bundled demo image is uploaded so the flow is reproducible without
        // a platform file picker.
        final data = await rootBundle.load('assets/demo_photos/tropica_demo.jpg');
        final bytes = data.buffer.asUint8List();
        if (bytes.length > 8 * 1024 * 1024) {
          throw const ItineraryException(
            'file-too-large',
            'Trip photo exceeds the 8 MB Cloud Storage size limit.',
          );
        }
        final ref = FirebaseStorage.instance.ref(
          'trips/${trip.tripId}/$itemId-$cleanName',
        );
        final uploadTask = ref.putData(
          bytes,
          SettableMetadata(contentType: 'image/jpeg'),
        );
        uploadTask.snapshotEvents.listen((snapshot) {
          if (snapshot.totalBytes > 0) {
            _uploadProgressByItem[itemId] =
                snapshot.bytesTransferred / snapshot.totalBytes;
            notifyListeners();
          }
        });
        final snapshot = await uploadTask;
        storageUrl = await snapshot.ref.getDownloadURL();
      } on FirebaseException catch (e) {
        _uploadProgressByItem.remove(itemId);
        notifyListeners();
        throw ItineraryException(
          'storage-${e.code}',
          e.message ?? 'Cloud Storage upload failed (${e.code}).',
        );
      }
    } else {
      for (final step in const [0.25, 0.55, 0.85, 1.0]) {
        _uploadProgressByItem[itemId] = step;
        notifyListeners();
        await Future<void>.delayed(const Duration(milliseconds: 25));
      }
      storageUrl =
          'https://storage.googleapis.com/tropicaguide-mad26.firebasestorage.app/trips/${trip.tripId}/$itemId-$cleanName';
    }

    await updateItineraryItem(
      trip: trip,
      actorUid: actorUid,
      itemId: itemId,
      photoUrl: storageUrl,
    );

    _uploadProgressByItem.remove(itemId);
    notifyListeners();
    return storageUrl;
  }

  void _resequenceDayOrders(String tripId, DateTime date) {
    final dayItems = itemsForTripAndDate(tripId, date);
    final tripItems = _itemsByTrip[tripId];
    if (tripItems == null) return;
    for (var i = 0; i < dayItems.length; i++) {
      final updated = dayItems[i].copyWith(order: i);
      final idx = tripItems.indexWhere((e) => e.itemId == updated.itemId);
      if (idx != -1) {
        tripItems[idx] = updated;
      }
    }
  }
}
