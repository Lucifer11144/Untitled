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

  group('Theme', () {
    test('default light theme is monochrome serif', () {
      final settings = AppSettings();
      final theme = AppTheme.build(settings);
      expect(theme.textTheme.bodyMedium?.fontFamily, 'SourceSerif4');
      expect(theme.scaffoldBackgroundColor, const Color(0xFFF6F6F3));
      expect(theme.colorScheme.primary, const Color(0xFF0B0B0B));
    });

    test('dark theme switches the semantic palette', () {
      final settings = AppSettings()..themeMode = 'dark';
      final colors = AppColors.forSettings(settings);
      expect(colors.background, const Color(0xFF0E0E0E));
      expect(colors.ink, const Color(0xFFF4F4F0));
    });

    test('high contrast overrides custom colours', () {
      final settings = AppSettings()
        ..highContrast = true
        ..colorOverrides = {'ink': 0xFF112233};
      final colors = AppColors.forSettings(settings);
      expect(colors.ink, const Color(0xFF000000));
      expect(colors.background, const Color(0xFFFFFFFF));
    });
  });
}
