import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:voyager/core/config/app_config.dart';
import 'package:voyager/core/state/settings_provider.dart';
import 'package:voyager/core/theme/app_theme.dart';
import 'package:voyager/core/widgets/common.dart';

class CommunityScreen extends StatelessWidget {
  const CommunityScreen({super.key});

  Future<void> _open(BuildContext context, String url) async {
    final uri = Uri.parse(url);
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && context.mounted) {
      showAppToast(context, 'Could not open $url');
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>().settings;
    final colors = AppColors.forSettings(settings);
    final theme = Theme.of(context);
    return AppPage(
      title: 'Community',
      leading: IconButton(
        tooltip: 'Back',
        onPressed: () => Navigator.of(context).pop(),
        icon: const Icon(Icons.arrow_back_rounded),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 8),
          Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Community',
                  style: theme.textTheme.headlineMedium,
                ),
                const SizedBox(width: 10),
                const MonoPill(label: 'Beta'),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'voyager is in Public Beta (${AppConfig.appVersionLabel}). '
            'The in-app community space is planned for a later release — '
            'for now, beta feedback lives on GitHub.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colors.muted,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 24),
          const SectionLabel('Beta feedback'),
          SettingsGroup(
            children: [
              SettingsRow(
                icon: Icons.bug_report_outlined,
                title: 'Report a beta issue',
                subtitle: 'Bugs, rough edges, and accessibility feedback',
                onTap: () => _open(context, AppConfig.issuesUrl),
              ),
              const Hairline(indent: 56),
              SettingsRow(
                icon: Icons.code_rounded,
                title: 'GitHub repository',
                subtitle: AppConfig.repositoryUrl,
                onTap: () => _open(context, AppConfig.repositoryUrl),
              ),
            ],
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: () => _open(context, AppConfig.issuesUrl),
            icon: const Icon(Icons.bug_report_outlined, size: 18),
            label: const Text('Open GitHub Issues'),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => _open(context, AppConfig.repositoryUrl),
            icon: const Icon(Icons.code_rounded, size: 18),
            label: const Text('View repository'),
          ),
          const SizedBox(height: 24),
          const SizedBox(
            height: 180,
            child: EmptyState(
              icon: Icons.people_outline_rounded,
              title: 'Community coming later',
              message:
                  'A shared space for routes, access notes, and quiet discoveries '
                  'is planned for a later release. When it arrives, community notes '
                  'will be opt-in, moderated, and kept separate from your private places.',
            ),
          ),
        ],
      ),
    );
  }
}

