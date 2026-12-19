import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/services/ai_service.dart';
import 'core/services/feedback_service.dart';
import 'core/services/hybrid_search_service.dart';
import 'core/services/places_firebase_service.dart';
import 'core/services/seen_places_store.dart';
import 'core/services/tn_places_store.dart';
import 'core/services/routing_service.dart';
import 'core/services/secret_store.dart';
import 'core/services/storage_service.dart';
import 'core/services/traffic_service.dart';
import 'core/state/auth_provider.dart';
import 'core/state/location_provider.dart';
import 'core/state/map_view_provider.dart';
import 'core/state/search_provider.dart';
import 'core/state/settings_provider.dart';
import 'core/theme/app_theme.dart';
import 'screens/login_screen.dart';
import 'screens/main_shell.dart';
import 'widgets/map_provider_selection_dialog.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final prefs = await SharedPreferences.getInstance();
  final settings = SettingsProvider(prefs);
  final auth = AuthProvider(prefs);
  await auth.init();

  final secrets = SecretStore(prefs);
  final mapView = MapViewProvider();
  final location = LocationProvider();
  final tnPlaces = TnPlacesStore();
  final hybridSearch = HybridSearchService(
    placesFirebase: const PlacesFirebaseService(),
    seenPlaces: SeenPlacesStore(prefs),
    tnPlaces: tnPlaces,
  );
  // Kick off the offline index without blocking the first frame.
  unawaited(tnPlaces.load());

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: settings),
        ChangeNotifierProvider.value(value: auth),
        ChangeNotifierProvider.value(value: mapView),
        ChangeNotifierProvider.value(value: location),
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
        Provider(create: (_) => RoutingService(secrets)),
        Provider(create: (_) => TomTomTrafficService(secrets)),
        Provider(create: (_) => AiAssistantService(secrets)),
        Provider(create: (_) => StorageService()),
        Provider(create: (_) => FeedbackService()),
      ],
      child: const UntitledApp(),
    ),
  );
}

class UntitledApp extends StatefulWidget {
  const UntitledApp({super.key});

  @override
  State<UntitledApp> createState() => _UntitledAppState();
}

class _UntitledAppState extends State<UntitledApp> {
  bool _providerDialogShown = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_providerDialogShown) {
      final settingsProvider = context.read<SettingsProvider>();
      if (settingsProvider.settings.mapProvider == null) {
        _providerDialogShown = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          showDialog<void>(
            context: context,
            barrierDismissible: false,
            builder: (_) => const MapProviderSelectionDialog(),
          );
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final theme = AppTheme.build(settings.settings);
    final scale = settings.settings.textScale;

    return MaterialApp(
      title: 'untitled',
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
