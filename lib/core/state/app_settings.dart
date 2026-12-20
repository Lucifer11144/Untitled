import 'dart:convert';

import 'package:voyager/core/models/route_mode.dart';

class AppSettings {
  /// Bumped when stored defaults need a one-time migration.
  static const int currentVersion = 3;

  /// Layout ids the map knows about (kept literal so this model stays plain
  /// Dart and decoupled from the Flutter map state).
  static const Set<String> _mapLayouts = {
    'ink',
    'blueprint',
    'paper',
    'midnight',
    'streets',
    'auto',
    'satellite',
    'terrain',
    'transit',
    'traffic',
  };

  int settingsVersion = currentVersion;
  bool onboarded = false;
  bool reduceMotion = false;
  bool highContrast = false;
  double textScale = 1.0;
  bool boldText = false;
  bool screenReaderHints = false;
  bool haptics = true;
  bool oneHanded = false;
  bool simplifiedMode = false;
  bool largeTargets = false;
  bool captions = false;
  bool visualAlerts = false;
  bool voiceGuidance = false;
  bool offlineMaps = false;
  bool accessibleRouting = true;
  bool notificationsEnabled = true;
  bool aiEnabled = true;
  bool modelDownloaded = false;
  double modelSizeMb = 0;
  // Voice assistant: custom Hugging Face STT model / endpoint / key.
  String? voiceModelId;
  String? voiceEndpoint;
  bool voiceReplies = false;
  // Default navigation mode id (e.g. 'walk_noon', 'bicycle_rapid').
  String routeModeId = RouteMode.defaultMode.id;
  // Appearance: default launch state is Graphite (Dark), persisted below.
  String themeMode = 'dark';
  String themeId = 'graphite';
  // Map: Auto follows the active Light/Dark appearance by default.
  String mapLayout = 'auto';
  // Default map provider chosen at first launch. null = not yet chosen;
  // showing the provider-selection popup is mandatory until a value is set.
  String? mapProvider;
  String displayName = '';
  String email = '';

  /// Legacy per-token overrides from the pre-theme Appearance UI.
  /// Still decoded/stored for migration compatibility, but no longer
  /// applied (Appearance now offers only Mode + Theme).
  Map<String, int> colorOverrides = {};
  Map<String, List<String>> onboardingAnswers = {};
  List<String> readNotificationIds = [];
  List<String> travelModes = ['walk'];
  List<String> routePreferences = [];

  Map<String, dynamic> toJson() => {
    'settingsVersion': settingsVersion,
    'onboarded': onboarded,
    'reduceMotion': reduceMotion,
    'highContrast': highContrast,
    'textScale': textScale,
    'boldText': boldText,
    'screenReaderHints': screenReaderHints,
    'haptics': haptics,
    'oneHanded': oneHanded,
    'simplifiedMode': simplifiedMode,
    'largeTargets': largeTargets,
    'captions': captions,
    'visualAlerts': visualAlerts,
    'voiceGuidance': voiceGuidance,
    'offlineMaps': offlineMaps,
    'accessibleRouting': accessibleRouting,
    'notificationsEnabled': notificationsEnabled,
    'aiEnabled': aiEnabled,
    'modelDownloaded': modelDownloaded,
    'modelSizeMb': modelSizeMb,
    'voiceModelId': voiceModelId,
    'voiceEndpoint': voiceEndpoint,
    'voiceReplies': voiceReplies,
    'routeModeId': routeModeId,
    'themeMode': themeMode,
    'themeId': themeId,
    'mapLayout': mapLayout,
    'mapProvider': mapProvider,
    'displayName': displayName,
    'email': email,
    'colorOverrides': colorOverrides,
    'onboardingAnswers': onboardingAnswers,
    'readNotificationIds': readNotificationIds,
    'travelModes': travelModes,
    'routePreferences': routePreferences,
  };

  static AppSettings fromJson(Map<String, dynamic> json) {
    final settings = AppSettings();
    settings.onboarded = json['onboarded'] as bool? ?? false;
    settings.reduceMotion = json['reduceMotion'] as bool? ?? false;
    settings.highContrast = json['highContrast'] as bool? ?? false;
    settings.textScale = (json['textScale'] as num?)?.toDouble() ?? 1.0;
    settings.boldText = json['boldText'] as bool? ?? false;
    settings.screenReaderHints = json['screenReaderHints'] as bool? ?? false;
    settings.haptics = json['haptics'] as bool? ?? true;
    settings.oneHanded = json['oneHanded'] as bool? ?? false;
    settings.simplifiedMode = json['simplifiedMode'] as bool? ?? false;
    settings.largeTargets = json['largeTargets'] as bool? ?? false;
    settings.captions = json['captions'] as bool? ?? false;
    settings.visualAlerts = json['visualAlerts'] as bool? ?? false;
    settings.voiceGuidance = json['voiceGuidance'] as bool? ?? false;
    settings.offlineMaps = json['offlineMaps'] as bool? ?? false;
    settings.accessibleRouting = json['accessibleRouting'] as bool? ?? true;
    settings.notificationsEnabled =
        json['notificationsEnabled'] as bool? ?? true;
    settings.aiEnabled = json['aiEnabled'] as bool? ?? true;
    settings.modelDownloaded = json['modelDownloaded'] as bool? ?? false;
    settings.modelSizeMb = (json['modelSizeMb'] as num?)?.toDouble() ?? 0;
    settings.voiceModelId = json['voiceModelId'] as String?;
    settings.voiceEndpoint = json['voiceEndpoint'] as String?;
    settings.voiceReplies = json['voiceReplies'] as bool? ?? false;
    settings.routeModeId =
        _migrateRouteModeId(
          json['routeModeId'] as String? ?? RouteMode.defaultMode.id,
        );
    final mode = json['themeMode'] as String? ?? 'dark';
    settings.themeMode = mode == 'light' ? 'light' : 'dark';
    final themeId = json['themeId'] as String? ?? 'graphite';
    settings.themeId =
        const {'hive', 'bloom', 'glass', 'graphite'}.contains(themeId)
        ? themeId
        : 'graphite';
    settings.mapLayout = _migrateMapLayout(json);
    settings.mapProvider = json['mapProvider'] as String?;
    settings.settingsVersion = currentVersion;
    settings.displayName = json['displayName'] as String? ?? '';
    settings.email = json['email'] as String? ?? '';
    settings.colorOverrides =
        (json['colorOverrides'] as Map?)?.map(
          (key, value) => MapEntry(key.toString(), (value as num).toInt()),
        ) ??
        {};
    settings.onboardingAnswers =
        (json['onboardingAnswers'] as Map?)?.map(
          (key, value) => MapEntry(
            key.toString(),
            (value as List).map((item) => item.toString()).toList(),
          ),
        ) ??
        {};
    settings.readNotificationIds =
        (json['readNotificationIds'] as List?)
            ?.map((e) => e.toString())
            .toList() ??
        [];
    settings.travelModes =
        (json['travelModes'] as List?)?.map((e) => e.toString()).toList() ??
        ['walk'];
    settings.routePreferences =
        (json['routePreferences'] as List?)
            ?.map((e) => e.toString())
            .toList() ??
        [];
    return settings;
  }

  /// v1 installs stored `ink` as the implicit map default. Move them onto
  /// `auto` once (so the map follows Light/Dark); a later explicit `ink`
  /// choice is recorded at the current version and preserved.
  static String _migrateMapLayout(Map<String, dynamic> json) {
    final stored = json['mapLayout'] as String?;
    final version = (json['settingsVersion'] as num?)?.toInt() ?? 1;
    var layout = stored ?? 'auto';
    // v1 installed `ink` as the implicit default → move those to `auto` once.
    // A later explicit `ink` choice (v2+) is preserved; this migration is
    // one-time and not re-run on later version bumps.
    if (version < 2 && (stored == null || stored == 'ink')) {
      layout = 'auto';
    }
    return _mapLayouts.contains(layout) ? layout : 'auto';
  }

  /// v2→v3: ids renamed for the expanded mode matrix so saved defaults keep
  /// resolving (e.g. `car` → `car_normal`, `bicycle_rapid` → `bicycle_competition`).
  static String _migrateRouteModeId(String id) {
    switch (id) {
      case 'car':
        return 'car_normal';
      case 'bicycle_rapid':
        return 'bicycle_competition';
      default:
        return id;
    }
  }

  String encode() => jsonEncode(toJson());

  static AppSettings decode(String value) {
    try {
      return fromJson(jsonDecode(value) as Map<String, dynamic>);
    } catch (_) {
      return AppSettings();
    }
  }
}
