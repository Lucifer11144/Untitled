import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/services/ai_service.dart';
import 'core/services/feedback_service.dart';
import 'core/services/hybrid_search_service.dart';
import 'core/services/places_firebase_service.dart';
import 'core/services/routing_service.dart';
import 'core/services/secret_store.dart';
import 'core/services/seen_places_store.dart';
import 'core/services/storage_service.dart';
import 'core/services/tn_places_store.dart';
import 'core/services/traffic_service.dart';
import 'core/services/tts/system_tts_provider.dart';
import 'core/services/tts/tts_coordinator.dart';
import 'core/services/tts/voice_pack_manager.dart';
import 'core/services/scene_assist_service.dart';
import 'core/services/strava_service.dart';
import 'core/services/transit_service.dart';
import 'core/services/voice_recorder.dart';
import 'core/services/voice_service.dart';
import 'core/state/auth_provider.dart';
import 'core/state/location_provider.dart';
import 'core/state/map_view_provider.dart';
import 'core/state/navigation_provider.dart';
import 'core/state/search_provider.dart';
import 'core/state/scene_assist_provider.dart';
import 'core/state/settings_provider.dart';
import 'core/state/strava_provider.dart';
import 'core/state/transit_provider.dart';
import 'core/state/tts_settings.dart';
import 'core/theme/app_theme.dart';
import 'extensions/reclaim-buses/legacy/bus_schedule_store.dart';
import 'screens/login_screen.dart';
import 'screens/main_shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final prefs = await SharedPreferences.getInstance();
  final settings = SettingsProvider(prefs);
  final auth = AuthProvider(prefs);
  await auth.init();

  final secrets = SecretStore(prefs);
  final routing = RoutingService(secrets);
  final busSchedule = BusScheduleStore();
  final tnPlaces = TnPlacesStore();
  final hybridSearch = HybridSearchService(
    placesFirebase: const PlacesFirebaseService(),
    seenPlaces: SeenPlacesStore(prefs),
    tnPlaces: tnPlaces,
  );
  final mapView = MapViewProvider(hybridSearch);
  final location = LocationProvider();
  final navigation = NavigationProvider(
    location: location,
    mapView: mapView,
    routing: routing,
    settings: settings,
  );
  final ttsSettings = TtsSettings(prefs);
  final voicePackManager = VoicePackManager(prefs);
  final tts = SystemTtsProvider();
  final ttsCoordinator = TtsCoordinator(
    navigation: navigation,
    settings: settings,
    tts: tts,
  );
  final transit = TransitService();
  final transitProvider = TransitProvider(transit);
  final stravaService = StravaService(secrets);
  final stravaProvider = StravaProvider(stravaService);
  unawaited(stravaProvider.init());
  final sceneAssistService = SceneAssistService(tts);
  final sceneAssistProvider = SceneAssistProvider(sceneAssistService);
  // Kick off the offline indexes without blocking the first frame.
  unawaited(tnPlaces.load());
  unawaited(busSchedule.load());
  unawaited(transit.load());

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: settings),
        ChangeNotifierProvider.value(value: auth),
        ChangeNotifierProvider.value(value: mapView),
        ChangeNotifierProvider.value(value: location),
        ChangeNotifierProvider.value(value: navigation),
        ChangeNotifierProvider.value(value: ttsSettings),
        ChangeNotifierProvider.value(value: voicePackManager),
        Provider.value(value: tts),
        ChangeNotifierProvider.value(value: ttsCoordinator),
        ChangeNotifierProvider.value(value: busSchedule),
        ChangeNotifierProvider.value(value: transitProvider),
        ChangeNotifierProvider.value(value: stravaProvider),
        ChangeNotifierProvider.value(value: sceneAssistProvider),
        ChangeNotifierProvider(
          create: (_) => SearchProvider(
            hybridSearch,
            referenceOf: () {
              final fix = location.fix;
              if (fix != null) {
                return (lat: fix.latitude, lon: fix.longitude);
              }
              return (
                lat: mapView.cameraCenterLat,
                lon: mapView.cameraCenterLng,
              );
            },
          ),
        ),
        Provider.value(value: secrets),
        Provider.value(value: routing),
        Provider(create: (_) => TomTomTrafficService(secrets)),
        Provider(create: (_) => AiAssistantService(secrets)),
        Provider(
          create: (_) => VoiceService(secrets, settings.settings),
        ),
        Provider(create: (_) => VoiceRecorder()),
        Provider(create: (_) => StorageService()),
        Provider(create: (_) => FeedbackService()),
      ],
      child: const VoyagerApp(),
    ),
  );
}

class VoyagerApp extends StatefulWidget {
  const VoyagerApp({super.key});

  @override
  State<VoyagerApp> createState() => _VoyagerAppState();
}

class _VoyagerAppState extends State<VoyagerApp> {
  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final theme = AppTheme.build(settings.settings);
    final scale = settings.settings.textScale;

    return MaterialApp(
      title: 'Voyager',
      debugShowCheckedModeBanner: false,
      theme: theme,
      builder: (context, child) {
        final media = MediaQuery.of(context);
        return MediaQuery(
          data: media.copyWith(
            textScaler: TextScaler.linear(scale),
            boldText: settings.settings.boldText,
          ),
          child: ThemeBackdrop(child: child ?? const SizedBox.shrink()),
        );
      },
      home: settings.settings.onboarded
          ? const MainShell()
          : const LoginScreen(),
    );
  }
}

