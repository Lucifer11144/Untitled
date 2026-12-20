import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:voyager/core/state/settings_provider.dart';
import 'package:voyager/core/theme/app_theme.dart';
import 'package:voyager/core/widgets/common.dart';

/// Appearance offers exactly two controls:
/// 1. Mode — Light / Dark
/// 2. Theme — Hive, Bloom, Glass, Graphite (in this order)
///
/// The selected theme automatically uses its Light or Dark variant
/// according to the Mode toggle. Both choices persist locally.
class AppearanceScreen extends StatelessWidget {
  const AppearanceScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<SettingsProvider>();
    final settings = provider.settings;
    final colors = AppColors.forSettings(settings);
    final theme = Theme.of(context);
    final isDark = settings.themeMode == 'dark';
    final selectedTheme = AppThemeId.fromId(settings.themeId);

    return AppPage(
      title: 'Appearance',
      leading: IconButton(
        tooltip: 'Back',
        onPressed: () => Navigator.of(context).pop(),
        icon: const Icon(Icons.arrow_back_rounded),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Choose a mode and a theme. Your choice is saved on this device.',
            style: theme.textTheme.bodyMedium?.copyWith(color: colors.muted),
          ),
          const SectionLabel('Mode'),
          Row(
            children: [
              Expanded(
                child: _ModeButton(
                  label: 'Light',
                  icon: Icons.light_mode_outlined,
                  selected: !isDark,
                  onTap: () => provider.setThemeMode('light'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _ModeButton(
                  label: 'Dark',
                  icon: Icons.dark_mode_outlined,
                  selected: isDark,
                  onTap: () => provider.setThemeMode('dark'),
                ),
              ),
            ],
          ),
          const SectionLabel('Theme'),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 2.0,
            children: [
              for (final themeId in AppThemeId.ordered)
                _ThemeCard(
                  themeId: themeId,
                  dark: isDark,
                  selected: themeId == selectedTheme,
                  onTap: () => provider.setThemeId(themeId.id),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ModeButton extends StatelessWidget {
  const _ModeButton({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>().settings;
    final colors = AppColors.forSettings(settings);
    final theme = Theme.of(context);
    final radius = BorderRadius.circular(colors.buttonRadius);
    return Semantics(
      button: true,
      selected: selected,
      label: '$label mode',
      child: InkWell(
        onTap: onTap,
        borderRadius: radius,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
          decoration: BoxDecoration(
            color: selected ? colors.accent : colors.surface,
            borderRadius: radius,
            border: Border.all(
              color: selected ? colors.accent : colors.hairline,
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 18,
                color: selected ? colors.onAccent : colors.ink,
              ),
              const SizedBox(width: 8),
              Text(
                label,
                style: theme.textTheme.titleMedium?.copyWith(
                  color: selected ? colors.onAccent : colors.ink,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One selectable theme, previewed with the exact tokens it would apply
/// in the current Mode (Light/Dark variant).
class _ThemeCard extends StatelessWidget {
  const _ThemeCard({
    required this.themeId,
    required this.dark,
    required this.selected,
    required this.onTap,
  });

  final AppThemeId themeId;
  final bool dark;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = AppColors.resolve(themeId, dark);
    final theme = Theme.of(context);
    final radius = BorderRadius.circular(
      tokens.cardRadius >= 100 ? 24 : tokens.cardRadius,
    );
    return Semantics(
      button: true,
      selected: selected,
      label: '${themeId.label} theme, ${dark ? 'dark' : 'light'} variant',
      child: InkWell(
        onTap: onTap,
        borderRadius: radius,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 14),
          decoration: BoxDecoration(
            color: tokens.surface,
            borderRadius: radius,
            border: Border.all(
              color: selected ? tokens.accent : tokens.hairline,
              width: selected ? 2 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      color: tokens.background,
                      borderRadius: BorderRadius.circular(
                        tokens.pillRadius >= 100 ? 999 : 6,
                      ),
                      border: Border.all(color: tokens.hairline),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      themeId.label,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontFamily: tokens.headingFamily,
                      ),
                    ),
                  ),
                  if (selected)
                    Icon(
                      Icons.check_circle_rounded,
                      size: 20,
                      color: tokens.accent,
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  _Swatch(color: tokens.background),
                  const SizedBox(width: 6),
                  _Swatch(color: tokens.featured),
                  const SizedBox(width: 6),
                  _Swatch(color: tokens.accent),
                  const SizedBox(width: 6),
                  _Swatch(color: tokens.ink),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 20,
      height: 20,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(2),
        border: Border.all(
          color: Colors.black.withValues(alpha: 0.08),
        ),
      ),
    );
  }
}
