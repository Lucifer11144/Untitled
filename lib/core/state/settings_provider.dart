import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:voyager/core/theme/app_theme.dart';
import 'package:voyager/core/state/app_settings.dart';
import 'package:voyager/core/models/route_mode.dart';

class SettingsProvider extends ChangeNotifier {
  SettingsProvider(this._prefs) {
    _load();
  }

  static const _storageKey = 'untitled.settings.v1';

  final SharedPreferences _prefs;
  AppSettings _settings = AppSettings();

  AppSettings get settings => _settings;

  AppColors get colors => AppColors.forSettings(_settings);

  ThemeData get theme => AppTheme.build(_settings);

  double get textScale => _settings.textScale;

  void _load() {
    final value = _prefs.getString(_storageKey);
    if (value != null) {
      _settings = AppSettings.decode(value);
    }
    notifyListeners();
  }

  Future<void> _save() async {
    await _prefs.setString(_storageKey, _settings.encode());
  }

  void update(void Function(AppSettings settings) mutate) {
    mutate(_settings);
    _save();
    notifyListeners();
  }

  void setBool(String key, bool value) {
    update((settings) {
      switch (key) {
        case 'reduceMotion':
          settings.reduceMotion = value;
        case 'highContrast':
          settings.highContrast = value;
        case 'boldText':
          settings.boldText = value;
        case 'screenReaderHints':
          settings.screenReaderHints = value;
        case 'haptics':
          settings.haptics = value;
        case 'oneHanded':
          settings.oneHanded = value;
        case 'simplifiedMode':
          settings.simplifiedMode = value;
        case 'largeTargets':
          settings.largeTargets = value;
        case 'captions':
          settings.captions = value;
        case 'visualAlerts':
          settings.visualAlerts = value;
        case 'voiceGuidance':
          settings.voiceGuidance = value;
        case 'voiceReplies':
          settings.voiceReplies = value;
        case 'offlineMaps':
          settings.offlineMaps = value;
        case 'accessibleRouting':
          settings.accessibleRouting = value;
        case 'notificationsEnabled':
          settings.notificationsEnabled = value;
        case 'aiEnabled':
          settings.aiEnabled = value;
        case 'modelDownloaded':
          settings.modelDownloaded = value;
          settings.modelSizeMb = value ? 430 : 0;
      }
    });
  }

  void setTextScale(double value) {
    update((settings) => settings.textScale = value);
  }

  void setThemeMode(String mode) {
    update((settings) =>
        settings.themeMode = mode == 'dark' ? 'dark' : 'light');
  }

  void setThemeId(String themeId) {
    update((settings) => settings.themeId =
        AppThemeId.fromId(themeId).id);
  }

  bool get isDark => _settings.themeMode == 'dark';

  AppThemeId get themeId => AppThemeId.fromId(_settings.themeId);

  void setMapLayout(String layout) {
    update((settings) => settings.mapLayout = layout);
  }

  void setMapProvider(String? provider) {
    update((settings) => settings.mapProvider = provider);
  }

  RouteMode get routeMode => RouteMode.fromId(settings.routeModeId);

  void setRouteMode(String id) {
    update((settings) => settings.routeModeId = id);
  }

  void setVoiceModelId(String? value) {
    update((settings) => settings.voiceModelId = value);
  }

  void setVoiceEndpoint(String? value) {
    update((settings) => settings.voiceEndpoint = value);
  }

  void applyRecommendations(Set<String> keys) {
    update((settings) {
      if (keys.contains('largeText')) settings.textScale = 1.15;
      if (keys.contains('extraLargeText')) settings.textScale = 1.3;
      if (keys.contains('highContrast')) settings.highContrast = true;
      if (keys.contains('reduceMotion')) settings.reduceMotion = true;
      if (keys.contains('darkMode')) settings.themeMode = 'dark';
      if (keys.contains('screenReaderHints')) settings.screenReaderHints = true;
      if (keys.contains('visualAlerts')) settings.visualAlerts = true;
      if (keys.contains('voiceGuidance')) settings.voiceGuidance = true;
      if (keys.contains('largeTargets')) settings.largeTargets = true;
      if (keys.contains('oneHanded')) settings.oneHanded = true;
      if (keys.contains('simplifiedMode')) settings.simplifiedMode = true;
      if (keys.contains('offlineMaps')) settings.offlineMaps = true;
      if (keys.contains('notificationsEnabled')) {
        settings.notificationsEnabled = true;
      }
      if (keys.contains('haptics')) settings.haptics = true;
      if (keys.contains('captions')) settings.captions = true;
      if (keys.contains('accessibleRouting')) {
        settings.accessibleRouting = true;
      }
    });
  }

  void saveOnboardingAnswers(Map<String, List<String>> answers) {
    update((settings) {
      settings.onboardingAnswers = answers;
      settings.onboarded = true;
      settings.travelModes = answers['travel'] ?? settings.travelModes;
      settings.routePreferences =
          answers['routes'] ?? settings.routePreferences;
    });
  }

  void completeOnboarding() {
    update((settings) => settings.onboarded = true);
  }

  void resetAll() {
    _settings = AppSettings();
    _save();
    notifyListeners();
  }
}

