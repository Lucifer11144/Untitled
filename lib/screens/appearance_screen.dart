import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/state/settings_provider.dart';
import '../core/theme/app_theme.dart';
import '../core/widgets/common.dart';

class AppearanceScreen extends StatelessWidget {
  const AppearanceScreen({super.key});

  static const _swatches = <int>[
    0xFFF6F6F3,
    0xFFFFFFFF,
    0xFFE4E4DE,
    0xFFC9C9C2,
    0xFF9A9A94,
    0xFF5C5C58,
    0xFF2A2A28,
    0xFF0E0E0E,
    0xFF000000,
    0xFF2F4858,
    0xFF3E5C50,
    0xFF6B4F3F,
    0xFF6E4B5E,
    0xFF8A6A2F,
  ];

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<SettingsProvider>();
    final settings = provider.settings;
    final colors = AppColors.forSettings(settings);
    final theme = Theme.of(context);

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
            'Monochrome is the default. Every token can be tinted, and a single '
            'tap brings the quiet palette back.',
            style: theme.textTheme.bodyMedium?.copyWith(color: colors.muted),
          ),
          const SectionLabel('Mode'),
          Row(
            children: [
              Expanded(
                child: _ModeButton(
                  label: 'Light',
                  icon: Icons.light_mode_outlined,
                  selected: settings.themeMode != 'dark',
                  onTap: () => provider.setThemeMode('light'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _ModeButton(
                  label: 'Dark',
                  icon: Icons.dark_mode_outlined,
                  selected: settings.themeMode == 'dark',
                  onTap: () => provider.setThemeMode('dark'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: colors.hairline),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Preview', style: theme.textTheme.titleMedium),
                const SizedBox(height: 8),
                Text(
                  'The map stays quiet; the words stay clear.',
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    MonoPill(label: 'Filled', filled: true),
                    const SizedBox(width: 8),
                    const MonoPill(label: 'Soft'),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Container(
                        height: 34,
                        decoration: BoxDecoration(
                          color: colors.soft,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: colors.hairline),
                        ),
                        alignment: Alignment.center,
                        child: Text('Surface', style: theme.textTheme.bodySmall),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          SectionLabel(
            'Colour tokens',
            trailing: TextButton(
              onPressed: provider.resetColors,
              child: const Text('Reset to monochrome'),
            ),
          ),
          for (final token in AppTheme.colorTokens) ...[
            _TokenBar(
              tokenKey: token.key,
              label: token.label,
              current: colors.byToken(token.key),
              selectedValue: settings.colorOverrides[token.key],
              swatches: _swatches,
              onPick: (value) => provider.setColorOverride(
                token.key,
                Color(value),
              ),
              onReset: () => provider.clearColorOverride(token.key),
            ),
            const SizedBox(height: 12),
          ],
          const SizedBox(height: 8),
          Text(
            'High contrast overrides custom colours while it is on. Turning it off '
            'returns to your chosen tokens.',
            style: theme.textTheme.bodySmall,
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
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
        decoration: BoxDecoration(
          color: selected ? colors.ink : colors.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? colors.ink : colors.hairline,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 18,
              color: selected ? colors.surface : colors.ink,
            ),
            const SizedBox(width: 8),
            Text(
              label,
              style: theme.textTheme.titleMedium?.copyWith(
                color: selected ? colors.surface : colors.ink,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TokenBar extends StatelessWidget {
  const _TokenBar({
    required this.tokenKey,
    required this.label,
    required this.current,
    required this.selectedValue,
    required this.swatches,
    required this.onPick,
    required this.onReset,
  });

  final String tokenKey;
  final String label;
  final Color current;
  final int? selectedValue;
  final List<int> swatches;
  final ValueChanged<int> onPick;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>().settings;
    final colors = AppColors.forSettings(settings);
    final theme = Theme.of(context);
    final override = selectedValue != null;

    return Semantics(
      label: '$label colour',
      hint: override ? 'Custom colour' : 'Default colour',
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 12, 10),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: colors.hairline),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(label, style: theme.textTheme.titleMedium),
                const Spacer(),
                if (override)
                  TextButton(
                    onPressed: onReset,
                    child: const Text('Default'),
                  ),
                Container(
                  width: 26,
                  height: 26,
                  decoration: BoxDecoration(
                    color: current,
                    borderRadius: BorderRadius.circular(7),
                    border: Border.all(color: colors.hairline),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 9),
            SizedBox(
              height: 34,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: swatches.length,
                separatorBuilder: (_, _) => const SizedBox(width: 7),
                itemBuilder: (context, index) {
                  final value = swatches[index];
                  final selected = selectedValue == value;
                  return Semantics(
                    button: true,
                    selected: selected,
                    label: 'Set $label to colour ${index + 1}',
                    child: InkWell(
                      onTap: () => onPick(value),
                      borderRadius: BorderRadius.circular(2),
                      child: Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: Color(value),
                          borderRadius: BorderRadius.circular(2),
                          border: Border.all(
                            color: selected ? colors.ink : colors.hairline,
                            width: selected ? 2 : 1,
                          ),
                        ),
                        child: selected
                            ? Icon(
                                Icons.check_rounded,
                                size: 16,
                                color: ThemeData.estimateBrightnessForColor(
                                          Color(value),
                                        ) ==
                                        Brightness.dark
                                    ? Colors.white
                                    : Colors.black,
                              )
                            : null,
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
