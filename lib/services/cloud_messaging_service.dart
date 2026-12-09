import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import '../models/recommendation_models.dart';

class CloudMessagingService extends ChangeNotifier {
  final bool useCloudFirebase;
  final Set<String> _subscribedTopics = {'trip_trip-miami-spring_alerts'};
  final List<PushNotificationEvent> _inbox = [];
  final Set<String> _processedNotificationIds = {};
  PushNotificationEvent? _activeDeepLinkEvent;

  CloudMessagingService({this.useCloudFirebase = false}) {
    _seedInitialNotifications();
  }

  Set<String> get subscribedTopics => Set.unmodifiable(_subscribedTopics);
  List<PushNotificationEvent> get inbox => List.unmodifiable(_inbox);
  PushNotificationEvent? get activeDeepLinkEvent => _activeDeepLinkEvent;

  void _seedInitialNotifications() {
    final seedEvent = PushNotificationEvent(
      notificationId: 'fcm-init-miami-1',
      topic: 'trip_trip-miami-spring_alerts',
      title: 'Schedule Overlap Detected on Day 1',
      body:
          'Cloud Function onItineraryOverlapAudit flagged a 1:00 PM conflict on Miami Spring Break.',
      deepLinkRoute: 'tropicaguide://trip/trip-miami-spring?tab=itinerary',
      targetTripId: 'trip-miami-spring',
      targetTabName: 'Itinerary',
      deliveredAt: DateTime(2026, 3, 14, 9, 15),
    );
    _inbox.add(seedEvent);
    _processedNotificationIds.add(seedEvent.notificationId);
  }

  Future<void> subscribeToTripTopic(String tripId) async {
    final topic = 'trip_${tripId}_alerts';
    _subscribedTopics.add(topic);
    if (useCloudFirebase) {
      try {
        await FirebaseMessaging.instance.subscribeToTopic(topic);
      } catch (_) {}
    }
    notifyListeners();
  }

  Future<void> unsubscribeFromTripTopic(String tripId) async {
    final topic = 'trip_${tripId}_alerts';
    _subscribedTopics.remove(topic);
    if (useCloudFirebase) {
      try {
        await FirebaseMessaging.instance.unsubscribeFromTopic(topic);
      } catch (_) {}
    }
    notifyListeners();
  }

  /// Dispatches an FCM push notification and deduplicates by [notificationId]
  /// so repeated Cloud Function trigger deliveries never produce duplicate alerts.
  bool deliverPushNotification(PushNotificationEvent event) {
    if (_processedNotificationIds.contains(event.notificationId)) {
      return false;
    }
    _processedNotificationIds.add(event.notificationId);
    _inbox.insert(0, event);
    _activeDeepLinkEvent = event;
    notifyListeners();
    return true;
  }

  /// Simulates Cloud Function #1 (`onTripInvitationDispatched`) firing on Firestore
  /// write and delivering an FCM topic notification with a deep link to the Members tab.
  PushNotificationEvent triggerInvitationCloudFunction({
    required String tripId,
    required String tripTitle,
    required String invitedEmail,
    required String assignedRole,
  }) {
    final event = PushNotificationEvent(
      notificationId: 'fcm-invite-$tripId-$invitedEmail-$assignedRole',
      topic: 'trip_${tripId}_alerts',
      title: 'New Collaborator Invited · $tripTitle',
      body:
          '$invitedEmail joined as ${assignedRole.toUpperCase()} via Cloud Function onTripInvitationDispatched.',
      deepLinkRoute: 'tropicaguide://trip/$tripId?tab=members',
      targetTripId: tripId,
      targetTabName: 'Members',
      deliveredAt: DateTime.now(),
    );
    deliverPushNotification(event);
    return event;
  }

  /// Simulates Cloud Function #2 (`onItineraryScheduleAudit`) firing on Firestore
  /// write and delivering an FCM topic notification with a deep link to the Itinerary tab.
  PushNotificationEvent triggerScheduleAuditCloudFunction({
    required String tripId,
    required String tripTitle,
    required int overlapCount,
  }) {
    final event = PushNotificationEvent(
      notificationId:
          'fcm-audit-$tripId-$overlapCount-${DateTime.now().millisecondsSinceEpoch}',
      topic: 'trip_${tripId}_alerts',
      title: overlapCount > 0
          ? 'Itinerary Audit: $overlapCount Overlap(s) Found'
          : 'Itinerary Audit: Schedule Conflict Resolved',
      body: overlapCount > 0
          ? 'Cloud Function onItineraryScheduleAudit detected $overlapCount overlapping stop(s) in $tripTitle.'
          : 'All dated stops in $tripTitle are conflict-free.',
      deepLinkRoute: 'tropicaguide://trip/$tripId?tab=itinerary',
      targetTripId: tripId,
      targetTabName: 'Itinerary',
      deliveredAt: DateTime.now(),
    );
    deliverPushNotification(event);
    return event;
  }

  void markNotificationHandled(String notificationId) {
    final index = _inbox.indexWhere((e) => e.notificationId == notificationId);
    if (index != -1) {
      _inbox[index] = _inbox[index].copyWith(handled: true);
    }
    if (_activeDeepLinkEvent?.notificationId == notificationId) {
      _activeDeepLinkEvent = null;
    }
    notifyListeners();
  }
}
