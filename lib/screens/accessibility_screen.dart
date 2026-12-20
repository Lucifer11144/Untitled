import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:voyager/core/state/settings_provider.dart';
import 'package:voyager/core/theme/app_theme.dart';
import 'package:voyager/core/widgets/common.dart';

class AccessibilityScreen extends StatelessWidget {
  const AccessibilityScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<SettingsProvider>();
    final settings = provider.settings;
    final colors = AppColors.forSettings(settings);
    final theme = Theme.of(context);

    return AppPage(
      title: 'Accessibility',
      leading: IconButton(
        tooltip: 'Back',
        onPressed: () => Navigator.of(context).pop(),
        icon: const Icon(Icons.arrow_back_rounded),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Shape the map around your needs. Changes apply immediately and stay '
            'on this device.',
            style: theme.textTheme.bodyMedium?.copyWith(color: colors.muted),
          ),
          const SectionLabel('Reading'),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(colors.cardRadius),
              border: Border.all(color: colors.hairline),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text('Text size', style: theme.textTheme.titleMedium),
                    const Spacer(),
                    MonoPill(
                      label: '${(settings.textScale * 100).round()}%',
                      filled: true,
                    ),
                  ],
                ),
                Slider(
                  value: settings.textScale.clamp(1.0, 1.4),
                  min: 1.0,
                  max: 1.4,
                  divisions: 4,
                  label: '${(settings.textScale * 100).round()}%',
                  onChanged: provider.setTextScale,
                ),
                Row(
                  children: [
                    Text('A', style: theme.textTheme.bodySmall),
                    const Spacer(),
                    Text(
                      'A',
                      style: theme.textTheme.headlineMedium?.copyWith(
                        color: colors.ink,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  'The museum is a twelve minute step-free walk from here.',
                  style: theme.textTheme.bodyMedium,
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          SettingsGroup(
            children: [
              SettingsRow(
                icon: Icons.contrast_rounded,
                title: 'High contrast',
                subtitle: 'Pure ink and paper, stronger borders',
                trailing: Switch(
                  value: settings.highContrast,
                  onChanged: (v) => provider.setBool('highContrast', v),
                ),
              ),
              SettingsRow(
                icon: Icons.format_bold_rounded,
                title: 'Bold text',
                subtitle: 'Heavier strokes for every label',
                trailing: Switch(
                  value: settings.boldText,
                  onChanged: (v) => provider.setBool('boldText', v),
                ),
              ),
              SettingsRow(
                icon: Icons.record_voice_over_rounded,
                title: 'Screen reader hints',
                subtitle: 'More spoken context on map controls',
                trailing: Switch(
                  value: settings.screenReaderHints,
                  onChanged: (v) => provider.setBool('screenReaderHints', v),
                ),
              ),
            ],
          ),
          const SectionLabel('Comfort'),
          SettingsGroup(
            children: [
              SettingsRow(
                icon: Icons.motion_photos_off_rounded,
                title: 'Reduce motion',
                subtitle: 'Minimise transitions and map animation',
                trailing: Switch(
                  value: settings.reduceMotion,
                  onChanged: (v) => provider.setBool('reduceMotion', v),
                ),
              ),
              SettingsRow(
                icon: Icons.dark_mode_outlined,
                title: 'Dark surface',
                subtitle: 'A calmer palette for bright rooms',
                trailing: Switch(
                  value: settings.themeMode == 'dark',
                  onChanged: (v) =>
                      provider.setThemeMode(v ? 'dark' : 'light'),
                ),
              ),
              SettingsRow(
                icon: Icons.closed_caption_outlined,
                title: 'Captions and transcripts',
                subtitle: 'Prefer text where sound is used',
                trailing: Switch(
                  value: settings.captions,
                  onChanged: (v) => provider.setBool('captions', v),
                ),
              ),
              SettingsRow(
                icon: Icons.visibility_outlined,
                title: 'Visual alerts',
                subtitle: 'A clear cue for important alerts',
                trailing: Switch(
                  value: settings.visualAlerts,
                  onChanged: (v) => provider.setBool('visualAlerts', v),
                ),
              ),
            ],
          ),
          const SectionLabel('Control'),
          SettingsGroup(
            children: [
              SettingsRow(
                icon: Icons.touch_app_outlined,
                title: 'Larger touch targets',
                subtitle: 'More room around every control',
                trailing: Switch(
                  value: settings.largeTargets,
                  onChanged: (v) => provider.setBool('largeTargets', v),
                ),
              ),
              SettingsRow(
                icon: Icons.phone_android_rounded,
                title: 'One-handed layout',
                subtitle: 'Keep primary controls within reach',
                trailing: Switch(
                  value: settings.oneHanded,
                  onChanged: (v) => provider.setBool('oneHanded', v),
                ),
              ),
              SettingsRow(
                icon: Icons.filter_list_rounded,
                title: 'Simplified mode',
                subtitle: 'Essentials first, advanced options tucked away',
                trailing: Switch(
                  value: settings.simplifiedMode,
                  onChanged: (v) => provider.setBool('simplifiedMode', v),
                ),
              ),
              SettingsRow(
                icon: Icons.vibration_rounded,
                title: 'Haptic feedback',
                subtitle: 'A gentle confirmation for actions',
                trailing: Switch(
                  value: settings.haptics,
                  onChanged: (v) => provider.setBool('haptics', v),
                ),
              ),
              SettingsRow(
                icon: Icons.spatial_audio_off_rounded,
                title: 'Spoken guidance',
                subtitle: 'Read route and app guidance aloud',
                trailing: Switch(
                  value: settings.voiceGuidance,
                  onChanged: (v) => provider.setBool('voiceGuidance', v),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Text(
            'voyager follows your system text scale as a starting point. Use the '
            'slider above to add more room without changing other apps.',
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

