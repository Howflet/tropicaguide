import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter/foundation.dart';

class AnalyticsEventRecord {
  final String eventName;
  final Map<String, Object> parameters;
  final DateTime timestamp;

  const AnalyticsEventRecord({
    required this.eventName,
    required this.parameters,
    required this.timestamp,
  });
}

class CrashlyticsIncidentRecord {
  final String incidentId;
  final String exceptionType;
  final String reason;
  final String stackFrameSummary;
  final bool isFatal;
  final DateTime capturedAt;

  const CrashlyticsIncidentRecord({
    required this.incidentId,
    required this.exceptionType,
    required this.reason,
    required this.stackFrameSummary,
    required this.isFatal,
    required this.capturedAt,
  });
}

class ObservabilityService extends ChangeNotifier {
  final bool useCloudFirebase;

  // Remote Config runtime flags (Service #6)
  bool _seasonalSunsetThemeEnabled = false;
  bool _gamifiedPackingBadgesEnabled = true;
  String _seasonalBannerTitle =
      'Winter Sun Island Escape · Live Collaborative Sprint';

  // Firebase Analytics custom event log & funnel metrics (Service #7)
  final List<AnalyticsEventRecord> _analyticsEvents = [];
  final Map<String, int> _funnelCounts = {
    'trip_opened': 1,
    'itinerary_reordered': 1,
    'activity_filtered': 1,
    'packing_item_checked': 1,
    'recommendation_evaluated': 1,
  };

  // Firebase Crashlytics symbolicated incident log (Service #8)
  final List<CrashlyticsIncidentRecord> _crashIncidents = [];

  // Real service error surfacing
  String? _lastServiceError;
  String? _remoteConfigStatus;
  Map<String, String> _remoteConfigValues = const {};

  ObservabilityService({this.useCloudFirebase = false}) {
    _seedInitialTelemetry();
  }

  bool get seasonalSunsetThemeEnabled => _seasonalSunsetThemeEnabled;
  bool get gamifiedPackingBadgesEnabled => _gamifiedPackingBadgesEnabled;
  String get seasonalBannerTitle => _seasonalBannerTitle;
  String? get lastServiceError => _lastServiceError;
  String? get remoteConfigStatus => _remoteConfigStatus;
  Map<String, String> get remoteConfigValues =>
      Map.unmodifiable(_remoteConfigValues);

  List<AnalyticsEventRecord> get analyticsEvents =>
      List.unmodifiable(_analyticsEvents);
  Map<String, int> get funnelCounts => Map.unmodifiable(_funnelCounts);
  List<CrashlyticsIncidentRecord> get crashIncidents =>
      List.unmodifiable(_crashIncidents);

  void _seedInitialTelemetry() {
    _analyticsEvents.addAll([
      AnalyticsEventRecord(
        eventName: 'trip_opened',
        parameters: const {
          'trip_id': 'trip-miami-spring',
          'destination': 'Miami, FL',
        },
        timestamp: DateTime(2026, 3, 14, 9, 0),
      ),
      AnalyticsEventRecord(
        eventName: 'recommendation_evaluated',
        parameters: const {
          'scenario_id': 'tight_budget',
          'preference_coverage': 1.0,
          'feasibility_rate': 1.0,
        },
        timestamp: DateTime(2026, 3, 14, 9, 5),
      ),
    ]);
  }

  Future<void> initializeRemoteConfig() async {
    await refreshRemoteConfig();
  }

  /// Re-fetches Remote Config from Firebase so a console change can be shown
  /// live without restarting the app.
  Future<void> refreshRemoteConfig() async {
    if (!useCloudFirebase) {
      _remoteConfigStatus = 'Remote Config disabled (offline demo mode).';
      notifyListeners();
      return;
    }
    try {
      final remoteConfig = FirebaseRemoteConfig.instance;
      await remoteConfig.setConfigSettings(
        RemoteConfigSettings(
          fetchTimeout: const Duration(seconds: 30),
          // Zero for the classroom demo so console edits appear immediately.
          minimumFetchInterval: Duration.zero,
        ),
      );
      await remoteConfig.setDefaults(const {
        'seasonal_sunset_theme_enabled': false,
        'gamified_packing_badges_enabled': true,
        'seasonal_banner_title':
            'Winter Sun Island Escape · Live Collaborative Sprint',
      });
      final activated = await remoteConfig.fetchAndActivate();
      _seasonalSunsetThemeEnabled =
          remoteConfig.getBool('seasonal_sunset_theme_enabled');
      _gamifiedPackingBadgesEnabled =
          remoteConfig.getBool('gamified_packing_badges_enabled');
      _seasonalBannerTitle = remoteConfig.getString('seasonal_banner_title');
      _remoteConfigValues = remoteConfig.getAll().map(
        (key, value) => MapEntry(key, value.asString()),
      );
      final now = DateTime.now();
      final stamp =
          '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}';
      _remoteConfigStatus =
          '${activated ? 'Activated' : 'Using cached'} ${_remoteConfigValues.length} parameters at $stamp.';
      _lastServiceError = null;
    } catch (e) {
      _remoteConfigStatus = 'Fetch failed - showing defaults.';
      _lastServiceError = 'Remote Config: $e';
    }
    notifyListeners();
  }

  Future<void> toggleSeasonalSunsetTheme(bool enabled) async {
    _seasonalSunsetThemeEnabled = enabled;
    _seasonalBannerTitle = enabled
        ? 'Sunset Coral Seasonal Palette Active (Remote Config)'
        : 'Ocean Teal Default Palette Active (Remote Config)';
    await logAnalyticsEvent(
      name: 'remote_config_toggled',
      parameters: {
        'flag': 'seasonal_sunset_theme_enabled',
        'enabled': enabled ? 1 : 0,
      },
    );
    notifyListeners();
  }

  Future<void> toggleGamifiedPackingBadges(bool enabled) async {
    _gamifiedPackingBadgesEnabled = enabled;
    await logAnalyticsEvent(
      name: 'remote_config_toggled',
      parameters: {
        'flag': 'gamified_packing_badges_enabled',
        'enabled': enabled ? 1 : 0,
      },
    );
    notifyListeners();
  }

  Future<AnalyticsEventRecord> logAnalyticsEvent({
    required String name,
    Map<String, Object> parameters = const {},
  }) async {
    final record = AnalyticsEventRecord(
      eventName: name,
      parameters: parameters,
      timestamp: DateTime.now(),
    );
    _analyticsEvents.insert(0, record);
    _funnelCounts[name] = (_funnelCounts[name] ?? 0) + 1;

    if (useCloudFirebase) {
      try {
        await FirebaseAnalytics.instance.logEvent(
          name: name,
          parameters: parameters,
        );
      } on Exception catch (e) {
        _lastServiceError = 'Analytics: $e';
      }
    }
    notifyListeners();
    return record;
  }

  Future<CrashlyticsIncidentRecord> triggerTestCrashReport({
    bool fatalSimulation = false,
  }) async {
    final incident = CrashlyticsIncidentRecord(
      incidentId: 'crash-${DateTime.now().millisecondsSinceEpoch}',
      exceptionType: 'StateError',
      reason:
          'Forced Crashlytics verification exception from TropicaGuide Diagnostic Console.',
      stackFrameSummary:
          '#0 ObservabilityService.triggerTestCrashReport (package:tropicaguide/services/observability_service.dart:164)\n'
          '#1 ProfilePreferencesScreen._handleForceTestCrash (package:tropicaguide/screens/profile_preferences_screen.dart:92)',
      isFatal: fatalSimulation,
      capturedAt: DateTime.now(),
    );
    _crashIncidents.insert(0, incident);

    if (useCloudFirebase) {
      try {
        await FirebaseCrashlytics.instance.recordError(
          StateError(incident.reason),
          StackTrace.current,
          reason: 'TropicaGuide Demo Crashlytics Verification',
          fatal: fatalSimulation,
        );
      } on Exception catch (e) {
        _lastServiceError = 'Crashlytics: $e';
      }
    }

    await logAnalyticsEvent(
      name: 'crashlytics_test_triggered',
      parameters: {
        'incident_id': incident.incidentId,
        'fatal': fatalSimulation ? 1 : 0,
      },
    );
    notifyListeners();
    return incident;
  }
}
