import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/state/settings_provider.dart';
import '../core/theme/app_theme.dart';
import '../core/widgets/common.dart';
import '../core/models/search_place.dart';

/// Closest-first search results list (Google Maps-style): count header,
/// category badge, distance, and Firebase rating badge on each row.
class SearchResultsSheet extends StatelessWidget {
  const SearchResultsSheet({
    super.key,
    required this.query,
    required this.results,
    required this.onChoose,
  });

  final String query;
  final List<SearchPlace> results;
  final void Function(SearchPlace place) onChoose;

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
                      'Results for “$query”',
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: colors.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${results.length} ${results.length == 1 ? 'place' : 'places'}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.muted,
                      ),
                    ),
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
          const SizedBox(height: 10),
          if (results.isEmpty)
            const EmptyState(
              icon: Icons.place_rounded,
              title: 'No matches',
              message: 'Try a street, shop, or category like “coffee”.',
            )
          else
            SizedBox(
              height: 300,
              child: ListView.separated(
                itemCount: results.length,
                separatorBuilder: (_, _) => const Hairline(indent: 56),
                itemBuilder: (context, index) {
                  final place = results[index];
                  return _ResultRow(
                    key: ValueKey(
                      '${place.name}@${place.latitude.toStringAsFixed(4)},'
                      '${place.longitude.toStringAsFixed(4)}',
                    ),
                    place: place,
                    onTap: onChoose,
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _ResultRow extends StatelessWidget {
  const _ResultRow({super.key, required this.place, required this.onTap});

  final SearchPlace place;
  final void Function(SearchPlace place) onTap;

  IconData _iconFor(String category) {
    final c = category.toLowerCase();
    if (c.contains('cafe') || c.contains('coffee')) {
      return Icons.local_cafe_rounded;
    }
    if (c.contains('food') ||
        c.contains('restaurant') ||
        c.contains('bakery')) {
      return Icons.restaurant_rounded;
    }
    if (c.contains('clothing') || c.contains('clothes')) {
      return Icons.checkroom_rounded;
    }
    if (c.contains('pharmacy') ||
        c.contains('hospital') ||
        c.contains('clinic') ||
        c.contains('healthcare')) {
      return Icons.local_pharmacy_rounded;
    }
    if (c.contains('grocery') ||
        c.contains('supermarket') ||
        c.contains('convenience') ||
        c.contains('mart')) {
      return Icons.shopping_bag_rounded;
    }
    if (c.contains('atm') || c.contains('bank')) {
      return Icons.local_atm_rounded;
    }
    if (c.contains('park') || c.contains('garden') || c.contains('leisure')) {
      return Icons.park_rounded;
    }
    if (c.contains('fuel') || c.contains('gas') || c.contains('petrol')) {
      return Icons.local_gas_station_rounded;
    }
    if (c.contains('museum') ||
        c.contains('gallery') ||
        c.contains('culture')) {
      return Icons.museum_rounded;
    }
    return Icons.place_rounded;
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.forSettings(
      context.watch<SettingsProvider>().settings,
    );
    final theme = Theme.of(context);
    return InkWell(
      onTap: () => onTap(place),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: colors.accentSoft,
                borderRadius: BorderRadius.circular(
                  colors.pillRadius >= 100 ? 999 : colors.buttonRadius,
                ),
                border: Border.all(color: colors.hairline),
              ),
              child: Icon(
                _iconFor(place.categoryLabel),
                size: 18,
                color: colors.ink,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    place.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium,
                  ),
                  Text(
                    [
                      if (place.subtitle.isNotEmpty) place.subtitle,
                      place.categoryLabel,
                    ].where((s) => s.isNotEmpty).join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.muted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (place.distanceLabel.isNotEmpty)
                  MonoPill(label: place.distanceLabel, filled: true),
                if (place.avgRating != null && place.reviewCount > 0) ...[
                  const SizedBox(height: 6),
                  MonoPill(
                    label:
                        '${place.avgRating!.toStringAsFixed(1)} · ${place.reviewCount}',
                    icon: Icons.star_rounded,
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Opens Google Maps for the place (external browser/app).
Future<void> openOnGoogleMaps(SearchPlace place) async {
  final query = Uri.encodeComponent(
    '${place.name} ${place.latitude},${place.longitude}',
  );
  final url = 'https://www.google.com/maps/search/?api=1&query=$query';
  final ok = await launchUrl(
    Uri.parse(url),
    mode: LaunchMode.externalApplication,
  );
  if (!ok) throw Exception('Could not open $url');
}
