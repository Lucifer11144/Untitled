import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:voyager/core/state/app_settings.dart';

void main() {
  group('AppSettings', () {
    test('defaults are Graphite Dark and not yet onboarded', () {
      final settings = AppSettings();
      expect(settings.onboarded, isFalse);
      expect(settings.themeMode, 'dark');
      expect(settings.themeId, 'graphite');
      expect(settings.mapLayout, 'auto');
      expect(settings.colorOverrides, isEmpty);
      expect(settings.textScale, 1.0);
      expect(settings.accessibleRouting, isTrue);
    });

    test('round-trips every persisted field', () {
      final settings = AppSettings()
        ..onboarded = true
        ..reduceMotion = true
        ..highContrast = true
        ..textScale = 1.3
        ..boldText = true
        ..screenReaderHints = true
        ..haptics = false
        ..oneHanded = true
        ..simplifiedMode = true
        ..largeTargets = true
        ..captions = true
        ..visualAlerts = true
        ..voiceGuidance = true
        ..offlineMaps = true
        ..accessibleRouting = false
        ..notificationsEnabled = false
        ..aiEnabled = false
        ..modelDownloaded = true
        ..modelSizeMb = 400
        ..themeMode = 'dark'
        ..themeId = 'bloom'
        ..mapLayout = 'satellite'
        ..displayName = 'Ari'
        ..email = 'ari@example.com'
        ..colorOverrides = {'ink': 0xFF112233}
        ..onboardingAnswers = {
          'travel': ['walk', 'wheelchair'],
        }
        ..readNotificationIds = ['welcome']
        ..travelModes = ['wheelchair']
        ..routePreferences = ['step_free', 'avoid_stairs'];

      final decoded = AppSettings.decode(settings.encode());

      expect(decoded.onboarded, isTrue);
      expect(decoded.reduceMotion, isTrue);
      expect(decoded.highContrast, isTrue);
      expect(decoded.textScale, 1.3);
      expect(decoded.boldText, isTrue);
      expect(decoded.screenReaderHints, isTrue);
      expect(decoded.haptics, isFalse);
      expect(decoded.oneHanded, isTrue);
      expect(decoded.simplifiedMode, isTrue);
      expect(decoded.largeTargets, isTrue);
      expect(decoded.captions, isTrue);
      expect(decoded.visualAlerts, isTrue);
      expect(decoded.voiceGuidance, isTrue);
      expect(decoded.offlineMaps, isTrue);
      expect(decoded.accessibleRouting, isFalse);
      expect(decoded.notificationsEnabled, isFalse);
      expect(decoded.aiEnabled, isFalse);
      expect(decoded.modelDownloaded, isTrue);
      expect(decoded.modelSizeMb, 400);
      expect(decoded.themeMode, 'dark');
      expect(decoded.themeId, 'bloom');
      expect(decoded.mapLayout, 'satellite');
      expect(decoded.displayName, 'Ari');
      expect(decoded.email, 'ari@example.com');
      expect(decoded.colorOverrides['ink'], 0xFF112233);
      expect(decoded.onboardingAnswers['travel'], ['walk', 'wheelchair']);
      expect(decoded.readNotificationIds, ['welcome']);
      expect(decoded.travelModes, ['wheelchair']);
      expect(decoded.routePreferences, ['step_free', 'avoid_stairs']);
    });

    test('invalid data falls back to defaults instead of crashing', () {
      final decoded = AppSettings.decode(jsonEncode({'textScale': 'large'}));
      expect(decoded.textScale, 1.0);
      expect(decoded.onboarded, isFalse);
    });

    test('v1 ink default migrates to auto once', () {
      final decoded = AppSettings.decode(jsonEncode({'mapLayout': 'ink'}));
      expect(decoded.mapLayout, 'auto');
      expect(decoded.settingsVersion, AppSettings.currentVersion);
    });

    test('a v2 explicit ink choice is preserved', () {
      final decoded = AppSettings.decode(
        jsonEncode({'settingsVersion': 2, 'mapLayout': 'ink'}),
      );
      expect(decoded.mapLayout, 'ink');
    });

    test('every street style round-trips', () {
      for (final id in [
        'ink',
        'blueprint',
        'paper',
        'midnight',
        'streets',
        'auto',
      ]) {
        final settings = AppSettings()..mapLayout = id;
        expect(AppSettings.decode(settings.encode()).mapLayout, id, reason: id);
      }
    });

    test('unknown layout ids fall back to auto', () {
      final decoded = AppSettings.decode(
        jsonEncode({'settingsVersion': 2, 'mapLayout': 'sepia'}),
      );
      expect(decoded.mapLayout, 'auto');
    });

    test('v2 car id migrates to car_normal', () {
      final decoded = AppSettings.decode(
        jsonEncode({'settingsVersion': 2, 'routeModeId': 'car'}),
      );
      expect(decoded.routeModeId, 'car_normal');
    });

    test('v2 bicycle_rapid id migrates to bicycle_competition', () {
      final decoded = AppSettings.decode(
        jsonEncode({'settingsVersion': 2, 'routeModeId': 'bicycle_rapid'}),
      );
      expect(decoded.routeModeId, 'bicycle_competition');
    });

    test('v3 route mode ids are preserved as-is', () {
      final decoded = AppSettings.decode(
        jsonEncode({'settingsVersion': 3, 'routeModeId': 'walk_exercise'}),
      );
      expect(decoded.routeModeId, 'walk_exercise');
    });
  });
}

