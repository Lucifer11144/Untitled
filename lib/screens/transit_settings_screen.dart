import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:voyager/core/state/settings_provider.dart';
import 'package:voyager/core/state/transit_provider.dart';
import 'package:voyager/core/theme/app_theme.dart';
import 'package:voyager/core/widgets/common.dart';

/// Transit settings: enable/disable GTFS layer, choose which routes to show.
class TransitSettingsScreen extends StatefulWidget {
  const TransitSettingsScreen({super.key});

  @override
  State<TransitSettingsScreen> createState() => _TransitSettingsScreenState();
}

class _TransitSettingsScreenState extends State<TransitSettingsScreen> {
  @override
  Widget build(BuildContext context) {
    final settingsProvider = context.watch<SettingsProvider>();
    final settings = settingsProvider.settings;
    final colors = AppColors.forSettings(settings);
    final theme = Theme.of(context);
    final transit = context.watch<TransitProvider>();

    return AppPage(
      title: 'City Transit',
      leading: IconButton(
        tooltip: 'Back',
        onPressed: () => Navigator.of(context).pop(),
        icon: const Icon(Icons.arrow_back_rounded),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionLabel('Transit layer'),
          SettingsGroup(
            children: [
              SettingsRow(
                icon: Icons.directions_transit_rounded,
                title: 'Show transit routes on map',
                subtitle: 'Render GTFS bus route shapes as overlay lines',
                trailing: Switch(
                  value: settings.offlineMaps,
                  onChanged: (value) =>
                      settingsProvider.setBool('offlineMaps', value),
                ),
              ),
              SettingsRow(
                icon: Icons.location_on_rounded,
                title: 'Show nearby stops',
                subtitle: 'Display transit stop markers around your location',
                trailing: Switch(
                  value: settings.offlineMaps,
                  onChanged: (value) =>
                      settingsProvider.setBool('offlineMaps', value),
                ),
              ),
              SettingsRow(
                icon: Icons.access_time_rounded,
                title: 'Next-departure announcements',
                subtitle: 'Speak upcoming bus times at your stop',
                trailing: Switch(
                  value: settings.voiceGuidance,
                  onChanged: (value) =>
                      settingsProvider.setBool('voiceGuidance', value),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const SectionLabel('GTFS data'),
          SettingsGroup(
            children: [
              SettingsRow(
                icon: Icons.storage_rounded,
                title: 'Bundled dataset',
                subtitle:
                    'Chennai MTC (sample) · ${transit.routeCount} routes · ${transit.stopCount} stops',
                trailing: MonoPill(
                  label: transit.ready ? 'Loaded' : 'Loading',
                ),
              ),
              SettingsRow(
                icon: Icons.refresh_rounded,
                title: 'Reload GTFS data',
                subtitle: 'Re-parse the bundled transit asset',
                onTap: () async {
                  await transit.load();
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('GTFS data reloaded'),
                    ),
                  );
                },
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            'City transit uses bundled GTFS data (offline, no network). '
            'Route shapes appear on the map when transit layer is enabled. '
            'Sample data is for Chennai, India — replace with your city\'s '
            'GTFS feed in assets/data/gtfs_<city>.json.',
            style: theme.textTheme.bodySmall?.copyWith(color: colors.muted),
          ),
        ],
      ),
    );
  }
}
