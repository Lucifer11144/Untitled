import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:voyager/core/state/settings_provider.dart';
import 'package:voyager/core/state/strava_provider.dart';
import 'package:voyager/core/theme/app_theme.dart';
import 'package:voyager/core/widgets/common.dart';

/// Strava settings: connect/disconnect, view athlete, record walks.
class StravaSettingsScreen extends StatefulWidget {
  const StravaSettingsScreen({super.key});

  @override
  State<StravaSettingsScreen> createState() => _StravaSettingsScreenState();
}

class _StravaSettingsScreenState extends State<StravaSettingsScreen> {
  @override
  Widget build(BuildContext context) {
    final settingsProvider = context.watch<SettingsProvider>();
    final settings = settingsProvider.settings;
    final colors = AppColors.forSettings(settings);
    final theme = Theme.of(context);
    final strava = context.watch<StravaProvider>();
    final connected = strava.isAuthenticated;

    return AppPage(
      title: 'Strava',
      leading: IconButton(
        tooltip: 'Back',
        onPressed: () => Navigator.of(context).pop(),
        icon: const Icon(Icons.arrow_back_rounded),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionLabel('Strava connection'),
          SettingsGroup(
            children: [
              SettingsRow(
                icon: Icons.directions_run_rounded,
                title: connected ? 'Connected' : 'Connect Strava',
                subtitle: connected
                    ? 'Record walks and upload to Strava as exercise'
                    : 'Connect your Strava account to record walks as exercise',
                trailing: strava.authenticating
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : MonoPill(
                        label: connected ? 'Connected' : 'Not connected',
                      ),
                onTap: strava.authenticating
                    ? null
                    : () async {
                        if (connected) {
                          await strava.disconnect();
                        } else {
                          await strava.connect();
                        }
                        if (!mounted) return;
                        setState(() {});
                      },
              ),
              if (connected) ...[
                const SizedBox(height: 8),
                SettingsRow(
                  icon: Icons.person_rounded,
                  title: 'Athlete',
                  subtitle: strava.athleteName ?? 'Strava athlete',
                  trailing: const MonoPill(
                    label: 'Verified',
                  ),
                ),
                const SizedBox(height: 8),
                SettingsRow(
                  icon: Icons.upload_rounded,
                  title: 'Upload walk to Strava',
                  subtitle:
                      'Upload your last recorded walk as a GPX activity',
                  trailing: const MonoPill(label: 'Available'),
                  onTap: () {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Walk recording upload coming soon'),
                      ),
                    );
                  },
                ),
              ],
            ],
          ),
          const SizedBox(height: 16),
          Text(
            'Strava uses OAuth2 (PKCE) for secure authentication. Your access '
            'token is stored in secure device storage — never sent to us. '
            'Walk recordings are uploaded as GPX activities with '
            'activity_type=walk so even busy office walks count as exercise.',
            style: theme.textTheme.bodySmall?.copyWith(color: colors.muted),
          ),
        ],
      ),
    );
  }
}
