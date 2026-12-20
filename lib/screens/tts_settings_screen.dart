import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:voyager/core/state/settings_provider.dart';
import 'package:voyager/core/state/tts_settings.dart';
import 'package:voyager/core/services/tts/system_tts_provider.dart';
import 'package:voyager/core/services/tts/voice_pack_manager.dart';
import 'package:voyager/core/theme/app_theme.dart';
import 'package:voyager/core/widgets/common.dart';

/// TTS settings: voice guidance toggle, language, rate, and voice pack selection.
class TtsSettingsScreen extends StatefulWidget {
  const TtsSettingsScreen({super.key});

  @override
  State<TtsSettingsScreen> createState() => _TtsSettingsScreenState();
}

class _TtsSettingsScreenState extends State<TtsSettingsScreen> {
  @override
  Widget build(BuildContext context) {
    final settingsProvider = context.watch<SettingsProvider>();
    final settings = settingsProvider.settings;
    final colors = AppColors.forSettings(settings);
    final theme = Theme.of(context);
    final ttsSettings = context.watch<TtsSettings>();
    final voicePack = context.watch<VoicePackManager>();
    final tts = context.watch<SystemTtsProvider>();

    return AppPage(
      title: 'Voice & TTS',
      leading: IconButton(
        tooltip: 'Back',
        onPressed: () => Navigator.of(context).pop(),
        icon: const Icon(Icons.arrow_back_rounded),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionLabel('Voice guidance'),
          SettingsGroup(
            children: [
              SettingsRow(
                icon: Icons.volume_up_rounded,
                title: 'Voice guidance',
                subtitle: 'Speak navigation cues and AR descriptions aloud',
                trailing: Switch(
                  value: ttsSettings.voiceGuidance,
                  onChanged: (value) =>
                      ttsSettings.voiceGuidance = value,
                ),
              ),
              SettingsRow(
                icon: Icons.speed_rounded,
                title: 'Speech rate',
                subtitle: 'How fast the voice speaks',
                trailing: DropdownButton<double>(
                  value: ttsSettings.ttsRate,
                  items: const [
                    DropdownMenuItem(
                      value: 0.5,
                      child: Text('Slow'),
                    ),
                    DropdownMenuItem(
                      value: 0.75,
                      child: Text('Normal'),
                    ),
                    DropdownMenuItem(
                      value: 1.0,
                      child: Text('Fast'),
                    ),
                  ],
                  onChanged: (value) {
                    if (value != null) {
                      ttsSettings.ttsRate = value;
                      tts.setSpeechRate(value);
                    }
                  },
                ),
              ),
              SettingsRow(
                icon: Icons.translate_rounded,
                title: 'Language',
                subtitle: 'Voice and translation language',
                trailing: DropdownButton<String>(
                  value: ttsSettings.ttsLanguage,
                  items: const [
                    DropdownMenuItem(value: 'en', child: Text('English')),
                    DropdownMenuItem(
                        value: 'ta-IN', child: Text('Tamil (India)')),
                    DropdownMenuItem(value: 'hi-IN', child: Text('Hindi')),
                    DropdownMenuItem(value: 'te-IN', child: Text('Telugu')),
                    DropdownMenuItem(value: 'kn-IN', child: Text('Kannada')),
                    DropdownMenuItem(value: 'ml-IN', child: Text('Malayalam')),
                  ],
                  onChanged: (value) {
                    if (value != null) {
                      ttsSettings.ttsLanguage = value;
                    }
                  },
                ),
              ),
            ],
          ),
          const SectionLabel('Voice packs'),
          SettingsGroup(
            children: [
              for (final pack in voicePack.packs)
                SettingsRow(
                  icon: pack.downloadable
                      ? Icons.cloud_download_rounded
                      : Icons.check_circle_rounded,
                  title: pack.name,
                  subtitle:
                      '${pack.languages.join(', ')} · ${pack.sizeMb.toStringAsFixed(0)} MB',
                  trailing: MonoPill(
                    label: pack.installed
                        ? 'Installed'
                        : pack.downloadable
                            ? 'Downloadable'
                            : 'Built-in',
                  ),
                  onTap: pack.downloadable && !pack.installed
                      ? () => _downloadPack(context, pack)
                      : null,
                ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            'DhVaani-0.5 and Gradium Phonon are placeholders. Install them when '
            'mobile-ready ONNX exports are available. Until then, system TTS '
            'provides on-device voice guidance without sending data anywhere.',
            style: theme.textTheme.bodySmall?.copyWith(color: colors.muted),
          ),
        ],
      ),
    );
  }

  Future<void> _downloadPack(BuildContext context, VoicePack pack) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    messenger.showSnackBar(
      SnackBar(
        content: Text('Downloading ${pack.name} (${pack.sizeMb.toStringAsFixed(0)} MB)…'),
        duration: const Duration(seconds: 3),
      ),
    );
  }
}
