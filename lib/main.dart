import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'firebase_options.dart';
import 'screens/home_trips_screen.dart';
import 'screens/welcome_sign_in_screen.dart';
import 'services/activity_search_service.dart';
import 'services/auth_service.dart';
import 'services/itinerary_service.dart';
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
  final itineraryService = ItineraryService();
  await itineraryService.loadFromLocalCache();
  final activitySearchService = ActivitySearchService();
  await activitySearchService.loadCatalogFromCache();
  runApp(
    TropicaGuideApp(
      authService: AuthService(),
      itineraryService: itineraryService,
      activitySearchService: activitySearchService,
    ),
  );
}

class TropicaGuideApp extends StatelessWidget {
  final AuthService authService;
  final ItineraryService? itineraryService;
  final ActivitySearchService? activitySearchService;

  const TropicaGuideApp({
    super.key,
    required this.authService,
    this.itineraryService,
    this.activitySearchService,
  });

  @override
  Widget build(BuildContext context) {
    final activeItineraryService = itineraryService ?? ItineraryService();
    final activeSearchService =
        activitySearchService ?? ActivitySearchService();

    return MaterialApp(
      title: 'TropicaGuide',
      debugShowCheckedModeBanner: false,
      theme: TropicaTheme.light(),
      home: ListenableBuilder(
        listenable: authService,
        builder: (context, _) {
          if (authService.isAuthenticated) {
            return HomeTripsScreen(
              authService: authService,
              itineraryService: activeItineraryService,
              activitySearchService: activeSearchService,
            );
          }
          return WelcomeSignInScreen(authService: authService);
        },
      ),
    );
  }
}
