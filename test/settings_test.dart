import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:untitled/core/state/app_settings.dart';

void main() {
  group('AppSettings', () {
    test('defaults are monochrome and not yet onboarded', () {
      final settings = AppSettings();
      expect(settings.onboarded, isFalse);
      expect(settings.themeMode, 'light');
      expect(settings.mapLayout, 'ink');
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
  });
}
