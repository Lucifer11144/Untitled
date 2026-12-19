import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/state/settings_provider.dart';

/// First-launch modal: asks the user to pick their default map provider.
///
/// Blocks all interaction until a choice is made, then saves it permanently
/// in SharedPreferences via [SettingsProvider]. The popup never reappears
/// once a choice has been recorded.
class MapProviderSelectionDialog extends StatelessWidget {
  const MapProviderSelectionDialog({super.key});

  static const String openStreetMap = 'openstreetmap';
  static const String googleMaps = 'googlemaps';

  @override
  Widget build(BuildContext context) {
    final settingsProvider = context.read<SettingsProvider>();
    final colors = settingsProvider.colors;
    final theme = Theme.of(context);

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(24),
      child: Container(
        width: double.infinity,
        constraints: const BoxConstraints(maxWidth: 420),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: colors.hairline),
          boxShadow: [
            BoxShadow(
              color: colors.ink.withValues(alpha: 0.25),
              blurRadius: 24,
              offset: const Offset(0, 12),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Choose your default map',
                    style: theme.textTheme.titleLarge?.copyWith(
                      color: colors.ink,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'This can be changed anytime in Settings â†’ Default map.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.muted,
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 18, 24, 24),
              child: Column(
                children: [
                  _ProviderOption(
                    title: 'OpenStreetMap',
                    subtitle: 'Keyless, open-source, works offline',
                    icon: Icons.public_rounded,
                    onTap: () {
                      settingsProvider.setMapProvider(MapProviderSelectionDialog.openStreetMap);
                      Navigator.of(context).pop();
                    },
                  ),
                  const SizedBox(height: 12),
                  _ProviderOption(
                    title: 'Google Maps',
                    subtitle: 'Embedded desktop Google Maps in a WebView',
                    icon: Icons.map_rounded,
                    onTap: () {
                      settingsProvider.setMapProvider(MapProviderSelectionDialog.googleMaps);
                      Navigator.of(context).pop();
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProviderOption extends StatelessWidget {
  const _ProviderOption({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final settingsProvider = context.watch<SettingsProvider>();
    final colors = settingsProvider.colors;
    final theme = Theme.of(context);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: colors.hairline),
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: colors.accentSoft,
                shape: BoxShape.circle,
                border: Border.all(color: colors.hairline),
              ),
              child: Icon(icon, size: 20, color: colors.accent),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: colors.ink,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.muted,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              size: 18,
              color: colors.muted,
            ),
          ],
        ),
      ),
    );
  }
}
