import 'package:flutter_test/flutter_test.dart';
import 'package:untitled/core/data/onboarding_questions.dart';
import 'package:untitled/core/state/app_settings.dart';
import 'package:untitled/core/theme/app_theme.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('Onboarding', () {
    test('has thirteen questions with unique ids', () {
      expect(onboardingQuestions.length, 13);
      final ids = onboardingQuestions.map((question) => question.id).toSet();
      expect(ids.length, onboardingQuestions.length);
    });

    test('every option id is unique within its question', () {
      for (final question in onboardingQuestions) {
        final ids = question.options.map((option) => option.id).toSet();
        expect(
          ids.length,
          question.options.length,
          reason: 'duplicate option id in ${question.id}',
        );
      }
    });

    test('every recommendation has a description', () {
      final keys = <String>{};
      for (final question in onboardingQuestions) {
        for (final option in question.options) {
          keys.addAll(option.recommends);
        }
      }
      expect(keys, isNotEmpty);
      for (final key in keys) {
        expect(
          recommendationCatalog.containsKey(key),
          isTrue,
          reason: 'missing catalogue entry for $key',
        );
      }
      for (final entry in recommendationCatalog.values) {
        expect(entry.title, isNotEmpty);
        expect(entry.description, isNotEmpty);
      }
    });
  });

  group('Themes', () {
    test('selector order is Hive, Bloom, Glass, Graphite', () {
      expect(
        AppThemeId.ordered.map((theme) => theme.label),
        ['Hive', 'Bloom', 'Glass', 'Graphite'],
      );
      expect(
        AppThemeId.ordered.map((theme) => theme.id),
        ['hive', 'bloom', 'glass', 'graphite'],
      );
    });

    test('defaults to Graphite Dark', () {
      final settings = AppSettings();
      expect(settings.themeMode, 'dark');
      expect(settings.themeId, 'graphite');
      final colors = AppColors.forSettings(settings);
      expect(colors.background, const Color(0xFF0B0B0C));
      expect(colors.surface, const Color(0xFF121214));
      expect(colors.ink, const Color(0xFFFAFAFA));
      expect(colors.accent, const Color(0xFFF4F4F5));
      expect(colors.onAccent, const Color(0xFF09090B));
      expect(colors.cardRadius, 8);
      expect(colors.buttonRadius, 6);
      expect(colors.dropShadows, isFalse);
    });

    test('Hive light uses the warm honey palette and pattern', () {
      final settings = AppSettings()
        ..themeId = 'hive'
        ..themeMode = 'light';
      final colors = AppColors.forSettings(settings);
      expect(colors.background, const Color(0xFFF5EFE6));
      expect(colors.surface, const Color(0xFFF3E6D6));
      expect(colors.featured, const Color(0xFFF6DFC2));
      expect(colors.accent, const Color(0xFF8C581A));
      expect(colors.onAccent, const Color(0xFFFFFDF9));
      expect(colors.ink, const Color(0xFF241B12));
      expect(colors.muted, const Color(0xFF6E6154));
      expect(colors.hasPattern, isTrue);
      expect(colors.patternColor, const Color(0x14B47828));
      expect(colors.headingFamily, 'Inter');
    });

    test('Hive dark uses espresso + honey-amber palette', () {
      final settings = AppSettings()
        ..themeId = 'hive'
        ..themeMode = 'dark';
      final colors = AppColors.forSettings(settings);
      expect(colors.background, const Color(0xFF14110E));
      expect(colors.surface, const Color(0xFF1E1A16));
      expect(colors.featured, const Color(0xFF42311A));
      expect(colors.accent, const Color(0xFFE5A952));
      expect(colors.ink, const Color(0xFFF5F0EB));
      expect(colors.hasPattern, isTrue);
    });

    test('Bloom light/dark palettes and rounded type', () {
      final light = AppColors.forSettings(AppSettings()
        ..themeId = 'bloom'
        ..themeMode = 'light');
      expect(light.background, const Color(0xFFFDF6F6));
      expect(light.surface, const Color(0xFFF9EBEB));
      expect(light.accent, const Color(0xFF9E2A2B));
      expect(light.headingFamily, 'Nunito');
      expect(light.cardRadius, 24);

      final dark = AppColors.forSettings(AppSettings()
        ..themeId = 'bloom'
        ..themeMode = 'dark');
      expect(dark.background, const Color(0xFF131118));
      expect(dark.surface, const Color(0xFF1C1924));
      expect(dark.accent, const Color(0xFFA78BFA));
      expect(dark.ink, const Color(0xFFF3F0F8));
    });

    test('Glass light/dark are translucent with 20px blur tokens', () {
      final light = AppColors.forSettings(AppSettings()
        ..themeId = 'glass'
        ..themeMode = 'light');
      expect(light.background, const Color(0xFFF6EAE8));
      expect(light.backgroundAlt, const Color(0xFFF3EFEA));
      expect(light.surface, const Color(0x9EFFFAFA));
      expect(light.accent, const Color(0xFF9E2A2B));
      expect(light.blurSigma, 20);
      expect(light.isGlass, isTrue);

      final dark = AppColors.forSettings(AppSettings()
        ..themeId = 'glass'
        ..themeMode = 'dark');
      expect(dark.background, const Color(0xFF110F1A));
      expect(dark.backgroundAlt, const Color(0xFF1B1629));
      expect(dark.surface, const Color(0x8C1E1B2E));
      expect(dark.accentSoft, const Color(0x38C4B5FD));
      expect(dark.blurSigma, 20);
    });

    test('Graphite light is archival paper with serif + tracked mono', () {
      final colors = AppColors.forSettings(AppSettings()
        ..themeId = 'graphite'
        ..themeMode = 'light');
      expect(colors.background, const Color(0xFFF4F2EC));
      expect(colors.surface, const Color(0xFFFAF8F4));
      expect(colors.hairline, const Color(0xFFDCD8CE));
      expect(colors.accent, const Color(0xFF1A1A1A));
      expect(colors.buttonRadius, 6);
      expect(colors.headingFamily, 'SourceSerif4');
      expect(colors.labelFamily, 'JetBrainsMono');
      expect(colors.labelTracking, greaterThan(0));
    });

    test('built ThemeData follows the selected tokens', () {
      final settings = AppSettings()
        ..themeId = 'bloom'
        ..themeMode = 'light';
      final theme = AppTheme.build(settings);
      expect(theme.scaffoldBackgroundColor, const Color(0xFFFDF6F6));
      expect(theme.colorScheme.primary, const Color(0xFF9E2A2B));
      expect(theme.textTheme.headlineMedium?.fontFamily, 'Nunito');
      expect(theme.textTheme.labelSmall?.fontFamily, 'Nunito');
    });

    test('high contrast still overrides palette colours', () {
      final settings = AppSettings()
        ..highContrast = true
        ..themeMode = 'light';
      final colors = AppColors.forSettings(settings);
      expect(colors.ink, const Color(0xFF000000));
      expect(colors.background, const Color(0xFFFFFFFF));
    });
  });
}
