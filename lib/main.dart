import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'firebase_options.dart';
import 'screens/home_trips_screen.dart';
import 'screens/welcome_sign_in_screen.dart';
import 'services/activity_search_service.dart';
import 'services/auth_service.dart';
import 'services/cloud_messaging_service.dart';
import 'services/collaboration_service.dart';
import 'services/itinerary_service.dart';
import 'services/observability_service.dart';
import 'services/recommendation_service.dart';
import 'theme/tropica_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  } catch (_) {
    // Allows running in test or offline environments without platform channels
  }
  final itineraryService = ItineraryService(useCloudStorage: true);
  await itineraryService.loadFromLocalCache();
  final activitySearchService = ActivitySearchService();
  await activitySearchService.loadCatalogFromCache();
  final collaborationService = CollaborationService();
  await collaborationService.loadFromLocalCache();
  final observabilityService = ObservabilityService(useCloudFirebase: true);
  await observabilityService.initializeRemoteConfig();
  runApp(
    TropicaGuideApp(
      authService: AuthService(useCloudFirebase: true),
      itineraryService: itineraryService,
      activitySearchService: activitySearchService,
      collaborationService: collaborationService,
      recommendationService: RecommendationService(),
      cloudMessagingService: CloudMessagingService(),
      observabilityService: observabilityService,
    ),
  );
}

class TropicaGuideApp extends StatelessWidget {
  final AuthService authService;
  final ItineraryService? itineraryService;
  final ActivitySearchService? activitySearchService;
  final CollaborationService? collaborationService;
  final RecommendationService? recommendationService;
  final CloudMessagingService? cloudMessagingService;
  final ObservabilityService? observabilityService;

  const TropicaGuideApp({
    super.key,
    required this.authService,
    this.itineraryService,
    this.activitySearchService,
    this.collaborationService,
    this.recommendationService,
    this.cloudMessagingService,
    this.observabilityService,
  });

  @override
  Widget build(BuildContext context) {
    final activeItineraryService = itineraryService ?? ItineraryService();
    final activeSearchService =
        activitySearchService ?? ActivitySearchService();
    final activeCollaborationService =
        collaborationService ?? CollaborationService();
    final activeRecommendationService =
        recommendationService ?? RecommendationService();
    final activeMessagingService =
        cloudMessagingService ?? CloudMessagingService();
    final activeObservabilityService =
        observabilityService ?? ObservabilityService();

    return ListenableBuilder(
      listenable: activeObservabilityService,
      builder: (context, _) {
        return MaterialApp(
          title: 'TropicaGuide',
          debugShowCheckedModeBanner: false,
          theme: TropicaTheme.light(
            seasonalSunsetPalette:
                activeObservabilityService.seasonalSunsetThemeEnabled,
          ),
          home: ListenableBuilder(
            listenable: authService,
            builder: (context, _) {
              if (authService.isAuthenticated) {
                return HomeTripsScreen(
                  authService: authService,
                  itineraryService: activeItineraryService,
                  activitySearchService: activeSearchService,
                  collaborationService: activeCollaborationService,
                  recommendationService: activeRecommendationService,
                  cloudMessagingService: activeMessagingService,
                  observabilityService: activeObservabilityService,
                );
              }
              return WelcomeSignInScreen(authService: authService);
            },
          ),
        );
      },
    );
  }
}
