import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:voyager/core/state/settings_provider.dart';
import 'package:voyager/core/state/scene_assist_provider.dart';
import 'package:voyager/core/theme/app_theme.dart';
import 'package:voyager/core/widgets/common.dart';

/// Scene assist settings: enable/disable camera-based obstacle detection.
class SceneAssistSettingsScreen extends StatefulWidget {
  const SceneAssistSettingsScreen({super.key});

  @override
  State<SceneAssistSettingsScreen> createState() =>
      _SceneAssistSettingsScreenState();
}

class _SceneAssistSettingsScreenState
    extends State<SceneAssistSettingsScreen> {
  @override
  Widget build(BuildContext context) {
    final settingsProvider = context.watch<SettingsProvider>();
    final settings = settingsProvider.settings;
    final colors = AppColors.forSettings(settings);
    final theme = Theme.of(context);
    final scene = context.watch<SceneAssistProvider>();

    return AppPage(
      title: 'AR Scene Assist',
      leading: IconButton(
        tooltip: 'Back',
        onPressed: () => Navigator.of(context).pop(),
        icon: const Icon(Icons.arrow_back_rounded),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionLabel('On-device scene assist'),
          SettingsGroup(
            children: [
              SettingsRow(
                icon: Icons.view_in_ar_rounded,
                title: 'Camera-based obstacle cues',
                subtitle:
                    'Speaks obstacle directions (left/center/right) during AR nav',
                trailing: Switch(
                  value: settings.captions,
                  onChanged: (value) =>
                      settingsProvider.setBool('captions', value),
                ),
              ),
              SettingsRow(
                icon: Icons.volume_up_rounded,
                title: 'Speak obstacle cues',
                subtitle: 'Read aloud detected obstacles via TTS',
                trailing: Switch(
                  value: settings.voiceGuidance,
                  onChanged: (value) =>
                      settingsProvider.setBool('voiceGuidance', value),
                ),
              ),
              SettingsRow(
                icon: Icons.vibration_rounded,
                title: 'Haptic obstacle alerts',
                subtitle: 'Vibrate when an obstacle is nearby',
                trailing: Switch(
                  value: settings.haptics,
                  onChanged: (value) =>
                      settingsProvider.setBool('haptics', value),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const SectionLabel('Camera'),
          SettingsGroup(
            children: [
              SettingsRow(
                icon: scene.isActive
                    ? Icons.videocam_rounded
                    : Icons.videocam_off_rounded,
                title: scene.isActive ? 'Camera active' : 'Start camera',
                subtitle: scene.isAnalysing
                    ? 'Analysing scene...'
                    : 'Local processing only — no data leaves device',
                trailing: scene.initialising || scene.isAnalysing
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : MonoPill(
                        label: scene.isActive ? 'On' : 'Off',
                      ),
                onTap: scene.initialising || scene.isAnalysing
                    ? null
                    : () async {
                        if (scene.isActive) {
                          await scene.stop();
                        } else {
                          final ok = await scene.initialise();
                          if (!mounted) return;
                          if (ok) {
                            await scene.start();
                          } else {
                            if (!mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                    'No camera available on this device'),
                              ),
                            );
                          }
                        }
                        if (!mounted) return;
                        setState(() {});
                      },
              ),
              if (scene.isActive) ...[
                const SizedBox(height: 8),
                _CueList(scene: scene),
              ],
            ],
          ),
          const SizedBox(height: 16),
          Text(
            'Scene assist runs entirely on your phone. Camera frames are '
            'analysed locally using lightweight heuristics — no images are '
            'saved, uploaded, or sent to any server. This is assistive '
            'guidance, not a mobility aid; always follow standard safety '
            'practices when navigating.',
            style: theme.textTheme.bodySmall?.copyWith(color: colors.muted),
          ),
        ],
      ),
    );
  }
}

/// Shows the latest scene analysis cues.
class _CueList extends StatelessWidget {
  const _CueList({required this.scene});

  final SceneAssistProvider scene;

  @override
  Widget build(BuildContext context) {
    final analysis = scene.lastAnalysis;
    if (analysis.cues.isEmpty) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 8),
        Text(
          'Latest scene cues',
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: AppColors.forSettings(
                  context.read<SettingsProvider>().settings,
                ).muted,
              ),
        ),
        const SizedBox(height: 8),
        for (final cue in analysis.cues.where((c) => c.confidence > 0.5))
          Container(
            margin: const EdgeInsets.only(bottom: 6),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: cue.isActionable
                  ? AppColors.forSettings(
                        context.read<SettingsProvider>().settings,
                      ).accent.withValues(alpha: 0.15)
                  : AppColors.forSettings(
                        context.read<SettingsProvider>().settings,
                      ).soft,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: cue.isActionable
                    ? AppColors.forSettings(
                          context.read<SettingsProvider>().settings,
                        ).accent
                    : AppColors.forSettings(
                          context.read<SettingsProvider>().settings,
                        ).hairline,
              ),
            ),
            child: Row(
              children: [
                Icon(
                  cue.distance == 'near'
                      ? Icons.warning_rounded
                      : Icons.info_rounded,
                  size: 16,
                  color: cue.isActionable
                      ? AppColors.forSettings(
                            context.read<SettingsProvider>().settings,
                          ).accent
                      : AppColors.forSettings(
                            context.read<SettingsProvider>().settings,
                          ).muted,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${cue.description} (${cue.distance})',
                    style: Theme.of(context).textTheme.bodySmall,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
