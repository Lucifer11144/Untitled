import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/models/models.dart';
import '../core/services/routing_service.dart';
import '../core/services/search_service.dart';
import '../core/state/map_view_provider.dart';
import '../core/state/settings_provider.dart';
import '../core/theme/app_theme.dart';
import '../core/widgets/common.dart';

class SearchSheet extends StatefulWidget {
  const SearchSheet({super.key});

  @override
  State<SearchSheet> createState() => _SearchSheetState();
}

class _SearchSheetState extends State<SearchSheet> {
  static const _origin = Place(
    name: 'Your location',
    subtitle: 'Central London',
    category: 'You',
    latitude: 51.5074,
    longitude: -0.1278,
  );

  final _controller = TextEditingController();
  List<Place> _results = const [];
  bool _searching = false;
  String? _routingPlace;
  String? _error;
  bool? _hasKey;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _runSearch('');
    _checkKey();
  }

  Future<void> _checkKey() async {
    final hasKey = await context.read<RoutingService>().hasKey;
    if (mounted) setState(() => _hasKey = hasKey);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _runSearch(String query) async {
    final request = ++_request;
    setState(() => _searching = true);
    final results = await context.read<SearchService>().search(query);
    if (!mounted || request != _request) return;
    setState(() {
      _results = results;
      _searching = false;
    });
  }

  Future<void> _choose(Place place) async {
    final map = context.read<MapViewProvider>();
    final settings = context.read<SettingsProvider>().settings;
    final routing = context.read<RoutingService>();

    setState(() {
      _routingPlace = place.name;
      _error = null;
    });
    map.setRouting(true);
    try {
      final route = await routing.route(
        origin: _origin,
        destination: place,
        profile: map.profile,
        accessibleRouting: settings.accessibleRouting,
        preferences: settings.routePreferences,
      );
      if (!mounted) return;
      map.showDestination(place, route);
      Navigator.of(context).pop();
    } on RoutingException catch (error) {
      if (!mounted) return;
      map.setRoutingError(error.message);
      setState(() {
        _error = error.message;
        _routingPlace = null;
      });
    } catch (_) {
      if (!mounted) return;
      const message = 'The route could not be calculated. Please try again.';
      map.setRoutingError(message);
      setState(() {
        _error = message;
        _routingPlace = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>().settings;
    final colors = AppColors.forSettings(settings);
    final theme = Theme.of(context);
    final map = context.watch<MapViewProvider>();
    final keyboard = MediaQuery.of(context).viewInsets.bottom;

    return Material(
      color: colors.surface,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: EdgeInsets.only(bottom: keyboard),
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 42,
              height: 4,
              decoration: BoxDecoration(
                color: colors.hairline,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 12, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Where to?',
                      style: theme.textTheme.headlineMedium,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close search',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
              child: TextField(
                controller: _controller,
                autofocus: true,
                textInputAction: TextInputAction.search,
                onChanged: _runSearch,
                decoration: InputDecoration(
                  hintText: 'Search a place, category, or street',
                  prefixIcon: const Icon(Icons.search_rounded, size: 20),
                  suffixIcon: _controller.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Clear',
                          onPressed: () {
                            _controller.clear();
                            _runSearch('');
                          },
                          icon: const Icon(Icons.close_rounded, size: 18),
                        ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final profile in TravelProfile.values)
                      _ProfileChip(
                        profile: profile,
                        selected: map.profile == profile,
                        onTap: () => map.setProfile(profile),
                      ),
                    if (_hasKey == false)
                      const MonoPill(
                        label: 'Preview routes · add ORS key',
                        icon: Icons.key_off_rounded,
                      ),
                  ],
                ),
              ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: colors.soft,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: colors.hairline),
                  ),
                  child: Text(
                    _error!,
                    style: theme.textTheme.bodySmall?.copyWith(color: colors.ink),
                  ),
                ),
              ),
            if (map.routing || _routingPlace != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                child: Row(
                  children: [
                    SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: colors.ink,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      'Calculating a route…',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            Expanded(
              child: _searching && _results.isEmpty
                  ? Center(
                      child: CircularProgressIndicator(color: colors.ink),
                    )
                  : ListView.separated(
                      physics: const BouncingScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
                      itemCount: _results.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        final place = _results[index];
                        return _PlaceTile(
                          place: place,
                          busy: _routingPlace == place.name,
                          onTap: () => _choose(place),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProfileChip extends StatelessWidget {
  const _ProfileChip({
    required this.profile,
    required this.selected,
    required this.onTap,
  });

  final TravelProfile profile;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>().settings;
    final colors = AppColors.forSettings(settings);
    final theme = Theme.of(context);
    final (label, icon) = switch (profile) {
      TravelProfile.walk => ('Walk', Icons.directions_walk_rounded),
      TravelProfile.wheelchair => ('Step-free', Icons.accessible_rounded),
      TravelProfile.cycle => ('Cycle', Icons.directions_bike_rounded),
      TravelProfile.drive => ('Drive', Icons.directions_car_rounded),
    };

    return Semantics(
      selected: selected,
      button: true,
      label: label,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: selected ? colors.ink : colors.soft,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: selected ? colors.ink : colors.hairline,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 15,
                color: selected ? colors.surface : colors.ink,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: selected ? colors.surface : colors.ink,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PlaceTile extends StatelessWidget {
  const _PlaceTile({
    required this.place,
    required this.busy,
    required this.onTap,
  });

  final Place place;
  final bool busy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>().settings;
    final colors = AppColors.forSettings(settings);
    final theme = Theme.of(context);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: busy ? null : onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          decoration: BoxDecoration(
            color: colors.background,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: colors.hairline),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: colors.surface,
                  shape: BoxShape.circle,
                  border: Border.all(color: colors.hairline),
                ),
                child: Icon(
                  _iconFor(place.category),
                  size: 18,
                  color: colors.ink,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(place.name, style: theme.textTheme.titleMedium),
                    const SizedBox(height: 2),
                    Text(place.subtitle, style: theme.textTheme.bodySmall),
                    if (place.accessibility.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        place.accessibility.take(2).join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colors.muted,
                          letterSpacing: 0.2,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (busy)
                SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: colors.ink,
                  ),
                )
              else
                Icon(Icons.north_east_rounded,
                    size: 18, color: colors.muted),
            ],
          ),
        ),
      ),
    );
  }

  IconData _iconFor(String category) {
    switch (category) {
      case 'Park':
        return Icons.park_outlined;
      case 'Transit':
        return Icons.directions_transit_rounded;
      case 'Food':
        return Icons.local_cafe_outlined;
      case 'Culture':
        return Icons.museum_outlined;
      default:
        return Icons.place_outlined;
    }
  }
}
