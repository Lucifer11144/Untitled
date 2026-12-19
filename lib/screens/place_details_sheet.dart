import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/state/location_provider.dart';
import '../core/state/map_view_provider.dart';
import '../core/state/settings_provider.dart';
import '../core/services/routing_service.dart';
import '../core/theme/app_theme.dart';
import '../core/widgets/common.dart';
import '../core/models/models.dart';
import '../core/models/search_place.dart';
import 'search_results_sheet.dart';

/// Place details bottom sheet: address, category, distance, rating,
/// Directions (OpenRouteService), and View on Google Maps.
class PlaceDetailsSheet extends StatelessWidget {
  const PlaceDetailsSheet({super.key, required this.place});

  final SearchPlace place;

  Future<void> _openDirections(BuildContext context) async {
    final map = context.read<MapViewProvider>();
    final location = context.read<LocationProvider>();
    final routing = context.read<RoutingService>();
    final settings = context.read<SettingsProvider>().settings;

    final fix = location.fix;
    final origin = fix != null
        ? Place(
            name: 'Your location',
            subtitle: '',
            category: 'My location',
            latitude: fix.latitude,
            longitude: fix.longitude,
          )
        : Place(
            name: 'Map centre',
            subtitle: '',
            category: 'Map centre',
            latitude: map.cameraCenterLat,
            longitude: map.cameraCenterLng,
          );

    final route = await routing.route(
      origin: origin,
      destination: Place(
        name: place.name,
        subtitle: place.subtitle,
        category: place.categoryLabel,
        latitude: place.latitude,
        longitude: place.longitude,
      ),
      mode: map.routeMode,
      accessibleRouting: settings.accessibleRouting,
      preferences: settings.routePreferences,
    );

    if (context.mounted) {
      map.showDestination(
        Place(
          name: place.name,
          subtitle: place.subtitle,
          category: place.categoryLabel,
          latitude: place.latitude,
          longitude: place.longitude,
        ),
        route,
        origin: origin,
        mode: map.routeMode,
      );
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.forSettings(
      context.watch<SettingsProvider>().settings,
    );
    final theme = Theme.of(context);
    return BlurPanel(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      place.name,
                      style: theme.textTheme.titleLarge?.copyWith(
                        color: colors.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [
                        if (place.subtitle.isNotEmpty) place.subtitle,
                        place.categoryLabel,
                      ].where((s) => s.isNotEmpty).join(' · '),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.muted,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${place.latitude.toStringAsFixed(6)}, '
                      '${place.longitude.toStringAsFixed(6)}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colors.muted,
                        fontFamily: 'JetBrainsMono',
                        letterSpacing: 0.2,
                      ),
                    ),
                    if (place.distanceLabel.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        place.distanceLabel,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colors.accent,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.2,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              MonoCircleButton(
                icon: Icons.close_rounded,
                tooltip: 'Close',
                size: 40,
                onTap: () => Navigator.of(context).pop(),
                subtle: true,
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (place.avgRating != null && place.reviewCount > 0)
            Row(
              children: [
                const Icon(Icons.star_rounded, size: 18, color: Colors.amber),
                const SizedBox(width: 6),
                Text(
                  '${place.avgRating!.toStringAsFixed(1)} '
                  '(${place.reviewCount} review${place.reviewCount == 1 ? '' : 's'})',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.ink,
                  ),
                ),
              ],
            ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: FilledButton.tonal(
                  onPressed: () => _openDirections(context),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.directions_rounded, size: 18),
                      SizedBox(width: 8),
                      Text('Directions'),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton(
                  onPressed: () async {
                    Navigator.of(context).pop();
                    try {
                      await openOnGoogleMaps(place);
                    } catch (_) {
                      if (context.mounted) {
                        showAppToast(context, 'Could not open Google Maps');
                      }
                    }
                  },
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.open_in_new, size: 18),
                      SizedBox(width: 8),
                      Text('Google Maps'),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const Hairline(),
          const SizedBox(height: 10),
          Text(
            'These results come from OpenStreetMap, Photon, and Nominatim — '
            'all open, keyless data sources. Ratings come from the app\'s own '
            'place aggregates when available.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(color: colors.muted),
          ),
        ],
      ),
    );
  }
}
