import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'package:voyager/core/config/app_config.dart';
import 'package:voyager/core/state/settings_provider.dart';
import 'package:voyager/core/theme/app_theme.dart';
import 'package:voyager/core/widgets/common.dart';
import 'package:voyager/core/widgets/voyager_logo.dart';
import 'package:provider/provider.dart';

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>().settings;
    final colors = AppColors.forSettings(settings);
    final theme = Theme.of(context);

    return AppPage(
      title: 'About',
      leading: IconButton(
        tooltip: 'Back',
        onPressed: () => Navigator.of(context).pop(),
        icon: const Icon(Icons.arrow_back_rounded),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 8),
          Center(
            child: Column(
              children: [
                Container(
                  width: 96,
                  height: 96,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: colors.ink, width: 1.2),
                  ),
                  child: Center(
                    child: VoyagerMark(size: 68, color: colors.ink),
                  ),
                ),
                const SizedBox(height: 18),
                Text('voyager', style: theme.textTheme.displayMedium),
                const SizedBox(height: 4),
                Text(
                  'A quiet map for everyone',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.muted,
                    fontStyle: FontStyle.italic,
                  ),
                ),
                const SizedBox(height: 10),
                FutureBuilder<PackageInfo>(
                  future: PackageInfo.fromPlatform(),
                  builder: (context, snapshot) {
                    final info = snapshot.data;
                    return Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        MonoPill(
                          label: info == null
                              ? 'Version ${AppConfig.appVersionLabel}'
                              : 'Version ${info.version} (${info.buildNumber}) · beta',
                        ),
                        const SizedBox(width: 8),
                        const MonoPill(label: 'Beta'),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 10),
                Text(
                  'Beta release — under active development. Some providers '
                  'and features are intentionally not configured yet.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.muted,
                  ),
                ),
              ],
            ),
          ),
          const SectionLabel('Why voyager'),
          Text(
            'voyager is built for people who need a map '
            'that is legible, calm, and honest about what it can and cannot do. '
            'The palette starts monochrome so that information, not decoration, '
            'leads the way. This is a Beta release (v0.1.0-beta): please report '
            'problems and rough edges via GitHub Issues.',
            style: theme.textTheme.bodyMedium?.copyWith(height: 1.6),
          ),
          const SectionLabel('Credits'),
          SettingsGroup(
            children: [
              for (final credit in AppConfig.appAttributions)
                SettingsRow(
                  icon: Icons.copyright_rounded,
                  title: credit,
                ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            '${AppConfig.sentinelAttribution}. Satellite imagery is used under '
            'CC BY-NC-SA 4.0 for non-commercial use and requires attribution.',
            style: theme.textTheme.bodySmall,
          ),
          const SectionLabel('Privacy'),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(colors.cardRadius),
              border: Border.all(color: colors.hairline),
            ),
            child: Text(
              'Settings, routes, and chats stay on this device by default. '
              'Firebase is used only for optional account sync and problem reports. '
              'Provider keys live in secure storage. No analytics or advertising '
              'SDKs are included.',
              style: theme.textTheme.bodyMedium?.copyWith(height: 1.55),
            ),
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: () => showLicensePage(
              context: context,
              applicationName: AppConfig.appName,
              applicationVersion: AppConfig.appVersionLabel,
            ),
            icon: const Icon(Icons.description_outlined, size: 18),
            label: const Text('Open source licences'),
          ),
          const SizedBox(height: 24),
          Center(
            child: Text(
              'Made with care. No trackers, no noise.',
              style: theme.textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }
}

