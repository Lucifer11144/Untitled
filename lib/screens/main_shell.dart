import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:voyager/core/data/notifications.dart';
import 'package:voyager/core/map/map_styles.dart';
import 'package:voyager/core/models/models.dart';
import 'package:voyager/core/models/route_mode.dart';
import 'package:voyager/core/models/search_place.dart';
import 'package:voyager/core/services/fuzzy_search.dart';
import 'package:voyager/core/services/routing_service.dart';
import 'package:voyager/core/services/traffic_service.dart';
import 'package:voyager/core/state/location_provider.dart';
import 'package:voyager/core/state/map_view_provider.dart';
import 'package:voyager/core/state/navigation_provider.dart' hide haversineMeters;
import 'package:voyager/core/state/search_provider.dart';
import 'package:voyager/core/state/settings_provider.dart';
import 'package:voyager/core/theme/app_theme.dart';
import 'package:voyager/core/widgets/animations.dart';
import 'package:voyager/core/widgets/common.dart';
import 'package:voyager/extensions/extension_bridge.dart';
import 'package:voyager/extensions/extension_models.dart';
import 'package:voyager/extensions/extension_route_modes.dart';
import 'package:voyager/widgets/voyager_map.dart';
import 'package:voyager/screens/assistant_sheet.dart';
import 'package:voyager/screens/extension_launcher.dart';
import 'package:voyager/screens/extensions_screen.dart';
import 'package:voyager/screens/data_sources_screen.dart';
import 'package:voyager/screens/notifications_screen.dart';
import 'package:voyager/screens/place_details_sheet.dart';
import 'package:voyager/screens/profile_screen.dart';
import 'package:voyager/screens/route_mode_sheet.dart';
import 'package:voyager/screens/search_results_sheet.dart';
import 'package:voyager/screens/settings_screen.dart';

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  final _searchController = TextEditingController();
  Timer? _debounce;
  LocationProvider? _location;
  String? _lastNotice;
  ExtensionRouteModes _extensionModes = const ExtensionRouteModes();
  StreamSubscription<ExtensionState>? _extensionSubscription;

  @override
  void initState() {
    super.initState();
    _searchController.addListener(() {
      if (mounted) setState(() {});
    });
    _extensionSubscription = ExtensionBridge.states.listen(
      (state) => _syncExtensionModes(ExtensionRouteModes.fromState(state)),
      onError: (_) {},
    );
    unawaited(_loadExtensionModes());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final layout = MapLayout.fromId(
        context.read<SettingsProvider>().settings.mapLayout,
      );
      if (layout == MapLayout.traffic) {
        context.read<MapViewProvider>().loadTraffic(
          context.read<TomTomTrafficService>(),
        );
      }
      final map = context.read<MapViewProvider>();
      final location = context.read<LocationProvider>();
      _location = location;
      location.onFixApplied = (fix) {
        if (location.following || location.state == LocationUiState.locating) {
          map.requestFlyTo(fix.latitude, fix.longitude, zoom: 15.5);
        }
      };
      location.addListener(_onLocationChanged);
      // One-shot GPS locate on launch: centre + puck when granted,
      // non-intrusive notice (with retry) when denied.
      location.initialLocate();
    });
  }

  void _onLocationChanged() {
    final notice = _location?.notice;
    if (notice != null && notice != _lastNotice && mounted) {
      _lastNotice = notice;
      ScaffoldMessenger.maybeOf(context)
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(notice),
            action: SnackBarAction(
              label: 'Retry',
              onPressed: () => _location?.locateMe(),
            ),
          ),
        );
    }
  }

  @override
  void dispose() {
    _extensionSubscription?.cancel();
    _debounce?.cancel();
    _location?.removeListener(_onLocationChanged);
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadExtensionModes() async {
    _syncExtensionModes(await ExtensionRouteModes.load());
  }

  /// Keeps the map's active route mode consistent with installed extensions:
  /// Train disappears with RailRadar, and Bus falls back to the built-in
  /// offline mode when Reclaim Buses is removed.
  void _syncExtensionModes(ExtensionRouteModes modes) {
    if (!mounted) return;
    final map = context.read<MapViewProvider>();
    final current = map.routeMode;
    final available = modes.modes.any((mode) => mode.id == current.id);
    if (!available ||
        (current == RouteMode.reclaimBuses && !modes.hasReclaimBuses)) {
      final fallback = modes.fallbackFor(current);
      if (fallback != current) map.setRouteMode(fallback);
    }
    if (modes.railRadar != _extensionModes.railRadar ||
        modes.reclaimBuses != _extensionModes.reclaimBuses) {
      setState(() => _extensionModes = modes);
    }
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();
    if (value.trim().isEmpty) {
      context.read<SearchProvider>().clear();
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 220), () {
      if (!mounted) return;
      context.read<SearchProvider>().onQueryChanged(value);
    });
  }

  Place _toLegacy(SearchPlace place) => Place(
    name: place.name,
    subtitle: place.subtitle,
    category: place.categoryLabel,
    latitude: place.latitude,
    longitude: place.longitude,
    accessibility: [
      if (place.cuisine.isNotEmpty) place.cuisine,
      if (place.brand.isNotEmpty) place.brand,
    ],
  );

  String _pinKey(Place place) =>
      '${place.latitude.toStringAsFixed(5)},${place.longitude.toStringAsFixed(5)}|${place.name}';

  void _chooseSearchPlace(SearchPlace place) {
    final map = context.read<MapViewProvider>();
    final legacy = _toLegacy(place);
    // Dismiss the keyboard and collapse the suggestions immediately so the
    // map is unobstructed while the camera glides.
    FocusScope.of(context).unfocus();
    context.read<SearchProvider>().clear();
    map.showSearchPins([legacy], selectedKey: _pinKey(legacy));
    // 15.5 focus zoom; _animateTo clamps it to the active style's maxZoom.
    map.requestFlyTo(place.latitude, place.longitude, zoom: 15.5);
    context.read<SearchProvider>().recordSeen(place);
    _searchController.clear();
    if (context.mounted) {
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (_) => PlaceDetailsSheet(place: place),
      );
    }
  }

  void _chooseIntentResults(List<SearchPlace> places) {
    if (places.isEmpty) return;
    final map = context.read<MapViewProvider>();
    final search = context.read<SearchProvider>();
    final query = search.lastQuery;
    final pins = places.take(15).map(_toLegacy).toList();
    map.showSearchPins(pins);
    for (final p in places.take(15)) {
      search.recordSeen(p);
    }
    if (places.length == 1) {
      _chooseSearchPlace(places.first);
      return;
    }
    final bounds = boundsFor(places.take(15).toList());
    map.requestFitBounds(bounds.south, bounds.west, bounds.north, bounds.east);
    _searchController.clear();
    FocusScope.of(context).unfocus();
    search.clear();
    if (context.mounted) {
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (_) => SearchResultsSheet(
          query: query,
          results: places.take(15).toList(),
          onChoose: _chooseSearchPlace,
        ),
      );
    }
  }

  void _submitSearch() {
    final search = context.read<SearchProvider>();
    if (search.intent != null && search.results.length > 1) {
      _chooseIntentResults(search.results);
    } else if (search.results.isNotEmpty) {
      _chooseSearchPlace(search.results.first);
    }
  }

  /// Re-runs the last query at the current camera centre ("Search this area").
  void _searchThisArea() {
    final search = context.read<SearchProvider>();
    final center = search.lastCenter;
    if (center == null) return;
    FocusScope.of(context).unfocus();
    context.read<SearchProvider>().searchHere(center.lat, center.lon);
  }

  /// Searches for nearby places (shops, theatres, restaurants, etc.) around
  /// the user's current GPS fix, or the map centre if GPS is unavailable.
  Future<void> _findNearbyPlaces() async {
    final map = context.read<MapViewProvider>();
    final location = context.read<LocationProvider>();
    final fix = location.fix;
    if (fix == null) {
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Location unavailable — pan the map, then try again.'),
          ),
        );
      return;
    }
    await map.searchNearby(
      lat: fix.latitude,
      lon: fix.longitude,
      radiusMeters: 2000,
    );
    if (!mounted) return;
    if (map.nearbyPlaces.isNotEmpty) {
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (_) => _NearbyPlacesSheet(
          places: map.nearbyPlaces,
          onChoose: (place) {
            map.showSearchPins([place]);
            Navigator.of(context).pop();
            _chooseSearchPlace(
              SearchPlace(
                name: place.name,
                subtitle: place.subtitle,
                categoryLabel: place.category,
                latitude: place.latitude,
                longitude: place.longitude,
              ),
            );
          },
        ),
      );
    } else {
      ScaffoldMessenger.maybeOf(context)
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('No nearby places found. Try a larger area.'),
          ),
        );
    }
  }

  bool _showAreaPill(SearchProvider search, MapViewProvider map) {
    if (search.lastQuery.isEmpty || search.lastCenter == null) return false;
    if (search.hasQuery) return false; // dropdown is active instead
    return haversineMeters(
          search.lastCenter!.lat,
          search.lastCenter!.lon,
          map.cameraCenterLat,
          map.cameraCenterLng,
        ) >
        250;
  }

  void _selectLayout(MapLayout layout) {
    final settings = context.read<SettingsProvider>();
    settings.setMapLayout(layout.name);
    Navigator.of(context).pop();
    if (layout == MapLayout.traffic) {
      context.read<MapViewProvider>().loadTraffic(
        context.read<TomTomTrafficService>(),
      );
    }
  }

  void _openLayers() {
    final settings = context.read<SettingsProvider>();
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) {
        final current = MapLayout.fromId(settings.settings.mapLayout);
        return SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Map style',
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const SizedBox(height: 6),
                Text(
                  'Auto follows your light or dark mode. Everything stays '
                  'keyless except live traffic.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 16),
                const _LayerSectionLabel('Street styles'),
                for (final layout in MapLayout.streetStyles) ...[
                  _LayoutOption(
                    layout: layout,
                    selected: layout == current,
                    onTap: () => _selectLayout(layout),
                  ),
                  const SizedBox(height: 8),
                ],
                const SizedBox(height: 8),
                const _LayerSectionLabel('Imagery'),
                for (final layout in MapLayout.imagery) ...[
                  _LayoutOption(
                    layout: layout,
                    selected: layout == current,
                    onTap: () => _selectLayout(layout),
                  ),
                  const SizedBox(height: 8),
                ],
                const SizedBox(height: 8),
                const _LayerSectionLabel('Overlays'),
                for (final layout in MapLayout.overlays) ...[
                  _LayoutOption(
                    layout: layout,
                    selected: layout == current,
                    onTap: () => _selectLayout(layout),
                  ),
                  const SizedBox(height: 8),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  void _openAssistant() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: false,
      builder: (_) => const FractionallySizedBox(
        heightFactor: 0.9,
        child: AssistantSheet(),
      ),
    );
  }


  /// Opens the route mode selector; on choice, re-runs the active route with
  /// the new mode / sub-mode.
  Future<void> _openRouteModeSelector() async {
    final map = context.read<MapViewProvider>();
    final routing = context.read<RoutingService>();
    final settings = context.read<SettingsProvider>().settings;
    final chosen = await showModalBottomRouteModeSheet(
      context: context,
      current: map.routeMode,
    );
    if (chosen == null || !mounted) return;
    final modes = await ExtensionRouteModes.load();
    if (!mounted) return;
    _extensionModes = modes;
    final extension = modes.extensionFor(chosen);
    if (extension != null) {
      // Extension-backed modes (Train / Bus via Reclaim Buses) open their
      // official website inside the in-app WebView.
      openExtensionWebsite(context, extension);
      return;
    }
    if (chosen.id == 'train') {
      // RailRadar was removed or is not loaded: hide Train and fall back.
      final fallback = modes.fallbackFor(chosen);
      if (fallback != map.routeMode) map.setRouteMode(fallback);
      return;
    }
    if (chosen.id == map.routeMode.id) {
      map.setRouteMode(chosen);
      return;
    }
    map.setRouteMode(chosen);
    if (map.routeOrigin != null && map.destination != null) {
      await map.reRoute(routing, settings.accessibleRouting,
          settings.routePreferences);
    }
  }

  Future<RouteMode?> showModalBottomRouteModeSheet({
    required BuildContext context,
    required RouteMode current,
  }) async {
    return showModalBottomSheet<RouteMode>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => RouteModeSheet(current: current),
    );
  }

  void _push(Widget page) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
  }

  @override
  Widget build(BuildContext context) {
    final settingsProvider = context.watch<SettingsProvider>();
    final settings = settingsProvider.settings;

    final colors = AppColors.forSettings(settings);
    final theme = Theme.of(context);
    final map = context.watch<MapViewProvider>();
    final location = context.watch<LocationProvider>();
    final search = context.watch<SearchProvider>();
    final navigation = context.watch<NavigationProvider>();
    final layout = MapLayout.fromId(settings.mapLayout);
    final unread = appNotifications
        .where((item) => !settings.readNotificationIds.contains(item.id))
        .length;
    final bottomInset = MediaQuery.of(context).padding.bottom;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        children: [
          Positioned.fill(
            child: VoyagerMap(
                    layout: layout,
                    route: map.route,
                    destination: map.destination,
                    incidents: layout == MapLayout.traffic
                        ? map.incidents
                        : const [],
                    trafficKey:
                        layout == MapLayout.traffic ? map.trafficKey : null,
                    userLocation: location.fix,
                    searchPins: map.searchPins,
                    selectedSearchPinKey: map.selectedSearchPinKey,
                    onSearchPinTap: (place) {
                      map.selectSearchPin(_pinKey(place));
                      map.requestFlyTo(
                        place.latitude,
                        place.longitude,
                        zoom: 15.5,
                      );
                    },
                    nearbyPlaces: map.nearbyPlaces,
                    onNearbyPlaceTap: (place) {
                      map.selectSearchPin(_pinKey(place));
                      map.requestFlyTo(
                        place.latitude,
                        place.longitude,
                        zoom: 15.5,
                      );
                    },
                    flyToRequest: map.flyToRequest,
                    fitBoundsRequest: map.fitBoundsRequest,
                    onUserPan: location.userPanned,
                    onCameraCenter: (lat, lng) =>
                        map.setCameraCenter(lat, lng),
                  ),
          ),
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      colors.background.withValues(alpha: 0.72),
                      colors.background.withValues(alpha: 0.0),
                      colors.background.withValues(alpha: 0.0),
                      colors.background.withValues(alpha: 0.5),
                    ],
                    stops: const [0, 0.18, 0.8, 1],
                  ),
                ),
              ),
            ),
          ),
          SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 10, 18, 0),
              child: Column(
                children: [
                  Row(
                    children: [
                      MonoCircleButton(
                        icon: Icons.tune_rounded,
                        tooltip: 'Settings',
                        filled: true,
                        onTap: () => _push(const SettingsScreen()),
                      ),
                      const SizedBox(width: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: colors.surface.withValues(alpha: 0.86),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: colors.hairline),
                        ),
                        child: Text(
                          layout.label,
                          style: theme.textTheme.labelSmall,
                        ),
                      ),
                      const Spacer(),
                      MonoCircleButton(
                        icon: Icons.notifications_none_rounded,
                        tooltip: unread == 0
                            ? 'Notifications'
                            : '$unread unread notifications',
                        badge: unread,
                        onTap: () => _push(const NotificationsScreen()),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Semantics(
                    label: 'Search places and routes',
                    textField: true,
                    child: Container(
                      height: 56,
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      decoration: BoxDecoration(
                        // Appearance-synced: translucent nav/surface token
                        // (frosted in Glass, cream in Hive Light, obsidian
                        // in Graphite Dark, …) instead of a fixed dark fill.
                        color: colors.nav,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: colors.hairline),
                        boxShadow: colors.dropShadows
                            ? [
                                BoxShadow(
                                  color: colors.ink.withValues(alpha: 0.18),
                                  blurRadius: 24,
                                  offset: const Offset(0, 8),
                                ),
                              ]
                            : null,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.search_rounded,
                            size: 21,
                            color: colors.muted,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: TextField(
                              controller: _searchController,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: colors.ink,
                              ),
                              cursorColor: colors.accent,
                              textInputAction: TextInputAction.search,
                              onChanged: _onSearchChanged,
                              onSubmitted: (_) => _submitSearch(),
                              decoration: InputDecoration(
                                isDense: true,
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                filled: false,
                                hintText: 'Search places, shops, neighborhoods',
                                hintStyle: theme.textTheme.bodyMedium?.copyWith(
                                  color: colors.muted,
                                ),
                              ),
                            ),
                          ),
                          if (_searchController.text.isNotEmpty)
                            IconButton(
                              tooltip: 'Clear search',
                              visualDensity: VisualDensity.compact,
                              onPressed: () {
                                _searchController.clear();
                                context.read<SearchProvider>().clear();
                              },
                              icon: Icon(
                                Icons.close_rounded,
                                size: 18,
                                color: colors.muted,
                              ),
                            )
                          else
                            Icon(
                              Icons.arrow_forward_rounded,
                              size: 16,
                              color: colors.muted,
                            ),
                        ],
                      ),
                    ),
                  ),
                  if (navigation.isNavigating ||
                      navigation.isArrived ||
                      navigation.isOffRoute) ...[
                    const SizedBox(height: 12),
                    _NavigationHud(
                      cue: navigation.currentCue,
                      onStop: () =>
                          context.read<NavigationProvider>().stop(),
                    ),
                  ],
                  if (_showAreaPill(search, map))
                    _AreaSearchPill(
                      query: search.lastQuery,
                      onTap: _searchThisArea,
                    ),
                  if (search.hasQuery)
                    _SearchDropdown(
                      search: search,
                      onChoose: _chooseSearchPlace,
                      onChooseIntent: _chooseIntentResults,
                    ),
                ],
              ),
            ),
          ),
          if (layout == MapLayout.traffic)
            Positioned(
              left: 18,
              right: 92,
              bottom: 132 + bottomInset,
              child: _TrafficBanner(
                loading: map.trafficLoading,
                message: map.trafficError,
                configured: map.trafficConfigured,
                onTap: () => _push(const DataSourcesScreen()),
              ),
            ),
          if (map.destination != null && map.route != null)
            Positioned(
              left: 18,
              right: 18,
              bottom: (layout == MapLayout.traffic ? 190 : 132) + bottomInset,
              child: _RouteCard(
                destination: map.destination!,
                distance: map.route!.distanceLabel,
                duration: map.route!.durationLabel,
                preview: map.route!.isPreview,
                profile: map.routeMode.displayLabel,
                onClear: map.clearRoute,
              ),
            ),
          Positioned(
            right: 18,
            bottom: 132 + bottomInset,
            child: Column(
              children: [
                _LocateButton(
                  state: location.state,
                  following: location.following,
                  onTap: location.locateMe,
                ),
                const SizedBox(height: 10),
                MonoCircleButton(
                  icon: Icons.layers_outlined,
                  tooltip: 'Map style: ${layout.label}',
                  onTap: _openLayers,
                ),
                const SizedBox(height: 10),
                MonoCircleButton(
                  icon: Icons.alt_route_rounded,
                  tooltip: 'Route mode: ${map.routeMode.displayLabel}',
                  onTap: _openRouteModeSelector,
                ),
                const SizedBox(height: 10),
                MonoCircleButton(
                  icon: Icons.place_rounded,
                  tooltip: map.loadingNearby
                      ? 'Finding nearby places…'
                      : 'Nearby places',
                  onTap: map.loadingNearby ? null : _findNearbyPlaces,
                  filled: map.nearbyPlaces.isNotEmpty,
                ),
              ],
            ),
          ),
          Positioned(
            left: 14,
            right: 14,
            bottom: 12 + bottomInset,
            child: BlurPanel(
              radius: 30,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  if (settings.aiEnabled)
                    _NavItem(
                      icon: Icons.auto_awesome_rounded,
                      label: 'AI',
                      onTap: _openAssistant,
                    ),
                  _NavItem(
                    icon: Icons.extension_rounded,
                    label: 'Extensions',
                    onTap: () => _push(const ExtensionsScreen()),
                  ),
                  _NavItem(
                    icon: Icons.person_outline_rounded,
                    label: 'Profile',
                    onTap: () => _push(const ProfileScreen()),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 44×44 current-location button: idle crosshair, spinning while
/// locating, cyan-highlighted while following the user's GPS.
class _LocateButton extends StatelessWidget {
  const _LocateButton({
    required this.state,
    required this.following,
    required this.onTap,
  });

  final LocationUiState state;
  final bool following;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>().settings;
    final colors = AppColors.forSettings(settings);
    final locating = state == LocationUiState.locating;
    final centered = following && state == LocationUiState.following;
    return Semantics(
      button: true,
      label: locating
          ? 'Locating'
          : centered
          ? 'Centered on your location'
          : 'Current location',
      child: Tooltip(
        message: 'Current location',
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(999),
            child: Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                // Appearance-synced surface (translucent in Glass/Hive,
                // flat in Graphite) instead of a fixed dark fill.
                color: centered ? colors.accent : colors.nav,
                shape: colors.pillRadius >= 100
                    ? BoxShape.circle
                    : BoxShape.rectangle,
                borderRadius: colors.pillRadius >= 100
                    ? null
                    : BorderRadius.circular(colors.buttonRadius),
                border: Border.all(color: colors.hairline),
                boxShadow: colors.dropShadows
                    ? [
                        BoxShadow(
                          color: colors.ink.withValues(alpha: 0.25),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ]
                    : null,
              ),
              child: Center(
                child: locating
                    ? SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: colors.accent,
                        ),
                      )
                    : Icon(
                        centered
                            ? Icons.my_location_rounded
                            : Icons.gps_not_fixed_rounded,
                        size: 21,
                        color: centered ? colors.onAccent : colors.ink,
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Floating hybrid-search suggestions: corrected-spelling hint pill,
/// category-intent shortcut, then ranked nearby-first results.
class _SearchDropdown extends StatelessWidget {
  const _SearchDropdown({
    required this.search,
    required this.onChoose,
    required this.onChooseIntent,
  });

  final SearchProvider search;
  final ValueChanged<SearchPlace> onChoose;
  final ValueChanged<List<SearchPlace>> onChooseIntent;

  IconData _iconFor(String category) {
    final c = category.toLowerCase();
    if (c.contains('coffee') || c.contains('cafe')) {
      return Icons.local_cafe_rounded;
    }
    if (c.contains('fuel') || c.contains('charging')) {
      return Icons.local_gas_station_rounded;
    }
    if (c.contains('pharmacy') || c.contains('hospital')) {
      return Icons.local_pharmacy_rounded;
    }
    if (c.contains('park') || c.contains('garden')) {
      return Icons.park_rounded;
    }
    if (c.contains('food') ||
        c.contains('restaurant') ||
        c.contains('bakery')) {
      return Icons.restaurant_rounded;
    }
    if (c.contains('shop') ||
        c.contains('supermarket') ||
        c.contains('convenience')) {
      return Icons.shopping_bag_rounded;
    }
    if (c.contains('atm') || c.contains('bank')) {
      return Icons.local_atm_rounded;
    }
    if (c.contains('museum') ||
        c.contains('gallery') ||
        c.contains('culture')) {
      return Icons.museum_rounded;
    }
    return Icons.place_rounded;
  }

  IconData _intentIcon(SearchIntent intent) => switch (intent) {
    SearchIntent.coffee => Icons.local_cafe_rounded,
    SearchIntent.food => Icons.restaurant_rounded,
    SearchIntent.pharmacy => Icons.local_pharmacy_rounded,
    SearchIntent.grocery => Icons.shopping_cart_rounded,
    SearchIntent.fuel => Icons.local_gas_station_rounded,
    SearchIntent.atm => Icons.local_atm_rounded,
    SearchIntent.parks => Icons.park_rounded,
    SearchIntent.gym => Icons.fitness_center_rounded,
    SearchIntent.salon => Icons.content_cut_rounded,
  };

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>().settings;
    final colors = AppColors.forSettings(settings);
    final theme = Theme.of(context);
    final intent = search.intent;

    return Container(
      margin: const EdgeInsets.only(top: 8),
      constraints: const BoxConstraints(maxHeight: 340),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(colors.cardRadius),
        border: Border.all(color: colors.hairline),
        boxShadow: [
          BoxShadow(
            color: colors.ink.withValues(alpha: 0.22),
            blurRadius: 24,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (search.correctedHint != null)
            Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 2),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: colors.accentSoft,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: colors.hairline),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.spellcheck_rounded,
                        size: 14,
                        color: colors.ink,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        search.correctedHint!,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colors.ink,
                          letterSpacing: 0.2,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          if (intent != null)
            InkWell(
              onTap: () => onChooseIntent(search.results),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                child: Row(
                  children: [
                    Icon(_intentIcon(intent), size: 19, color: colors.accent),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'All nearby ${intent.label} places',
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: colors.accent,
                        ),
                      ),
                    ),
                    Icon(
                      Icons.arrow_forward_rounded,
                      size: 17,
                      color: colors.muted,
                    ),
                  ],
                ),
              ),
            ),
          if (intent != null) const Hairline(indent: 14),
          Flexible(
            child: search.loading && search.results.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(18),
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
                          'Searching nearby…',
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  )
                : search.results.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(18),
                    child: Text(
                      'No matches yet — try a street, shop, or category like “coffee”.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.muted,
                      ),
                    ),
                  )
                : ListView.separated(
                    shrinkWrap: true,
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    itemCount: search.results.length,
                    separatorBuilder: (_, _) => const Hairline(indent: 56),
                    itemBuilder: (context, index) {
                      final place = search.results[index];
                      return InkWell(
                        key: ValueKey(
                          '${place.name}@${place.latitude.toStringAsFixed(4)},'
                          '${place.longitude.toStringAsFixed(4)}',
                        ),
                        onTap: () => onChoose(place),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 36,
                                height: 36,
                                decoration: BoxDecoration(
                                  color: colors.accentSoft,
                                  borderRadius: BorderRadius.circular(
                                    colors.pillRadius >= 100
                                        ? 999
                                        : colors.buttonRadius,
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
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            place.name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: theme.textTheme.titleMedium,
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        MonoPill(label: place.categoryLabel),
                                      ],
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      place.subtitle.isNotEmpty
                                          ? place.subtitle
                                          : place.categoryLabel,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  if (place.distanceLabel.isNotEmpty)
                                    Text(
                                      place.distanceLabel,
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(
                                            color: colors.ink,
                                            letterSpacing: 0.2,
                                          ),
                                    ),
                                  if (place.avgRating != null &&
                                      place.reviewCount > 0)
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.star_rounded,
                                          size: 13,
                                          color: colors.accent,
                                        ),
                                        const SizedBox(width: 2),
                                        Text(
                                          '${place.avgRating!.toStringAsFixed(1)} (${place.reviewCount})',
                                          style: theme.textTheme.bodySmall,
                                        ),
                                      ],
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>().settings;
    final colors = AppColors.forSettings(settings);
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      label: label,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(colors.cardRadius),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: colors.surface,
                  shape: BoxShape.circle,
                  border: Border.all(color: colors.hairline),
                ),
                child: Icon(icon, size: 21, color: colors.ink),
              ),
              const SizedBox(height: 5),
              Text(
                label,
                style: theme.textTheme.labelSmall?.copyWith(
                  letterSpacing: colors.labelTracking,
                  fontSize: 10,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Floating pill: re-runs the last query at the current camera centre.
class _AreaSearchPill extends StatelessWidget {
  const _AreaSearchPill({required this.query, required this.onTap});

  final String query;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.forSettings(
      context.watch<SettingsProvider>().settings,
    );
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: colors.accentSoft,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: colors.hairline),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.refresh_rounded, size: 16, color: colors.ink),
            const SizedBox(width: 6),
            Text(
              'Search this area',
              style: Theme.of(context).textTheme.labelSmall
                  ?.copyWith(color: colors.ink, fontWeight: FontWeight.w600),
            ),
            const SizedBox(width: 4),
            Text(
              '“$query”',
              style: Theme.of(context).textTheme.labelSmall
                  ?.copyWith(color: colors.muted),
            ),
          ],
        ),
      ),
    );
  }
}

class _LayoutOption extends StatelessWidget {
  const _LayoutOption({
    required this.layout,
    required this.selected,
    required this.onTap,
  });

  final MapLayout layout;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>().settings;
    final colors = AppColors.forSettings(settings);
    final theme = Theme.of(context);
    final style = MapTileStyle.forLayout(layout, theme.brightness);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: selected ? colors.accent : colors.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected ? colors.accent : colors.hairline,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: [
            _StyleSwatch(
              tones: style.swatch,
              selected: selected,
              colors: colors,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    layout.label,
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: selected ? colors.onAccent : colors.ink,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    layout.description,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: selected ? colors.onAccent : colors.muted,
                    ),
                  ),
                ],
              ),
            ),
            if (selected)
              Icon(Icons.check_rounded, size: 20, color: colors.onAccent),
          ],
        ),
      ),
    );
  }
}

/// Small colour chip previewing a tile style, so layouts are recognisable
/// before the user taps one.
class _StyleSwatch extends StatelessWidget {
  const _StyleSwatch({
    required this.tones,
    required this.selected,
    required this.colors,
  });

  final List<Color> tones;
  final bool selected;
  final AppColors colors;

  @override
  Widget build(BuildContext context) {
    final gradient = tones.length >= 2 ? tones : [tones.first, tones.first];
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: gradient,
        ),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: selected
              ? colors.onAccent.withValues(alpha: 0.55)
              : colors.hairline,
        ),
      ),
    );
  }
}

class _LayerSectionLabel extends StatelessWidget {
  const _LayerSectionLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>().settings;
    final colors = AppColors.forSettings(settings);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        label.toUpperCase(),
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: colors.muted,
          letterSpacing: colors.labelTracking,
        ),
      ),
    );
  }
}

class _TrafficBanner extends StatelessWidget {
  const _TrafficBanner({
    required this.loading,
    required this.message,
    required this.configured,
    required this.onTap,
  });

  final bool loading;
  final String? message;
  final bool configured;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    if (!loading && message == null) return const SizedBox.shrink();
    final settings = context.watch<SettingsProvider>().settings;
    final colors = AppColors.forSettings(settings);
    final theme = Theme.of(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: colors.surface.withValues(alpha: 0.96),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: colors.hairline),
          ),
          child: Row(
            children: [
              if (loading)
                SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: colors.ink,
                  ),
                )
              else
                Icon(
                  configured ? Icons.traffic_rounded : Icons.key_off_rounded,
                  size: 18,
                  color: colors.ink,
                ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  loading
                      ? 'Loading live traffic…'
                      : (message ?? 'Live traffic is ready.'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(color: colors.ink),
                ),
              ),
              const SizedBox(width: 6),
              Icon(Icons.chevron_right_rounded, size: 18, color: colors.muted),
            ],
          ),
        ),
      ),
    );
  }
}

class _RouteCard extends StatefulWidget {
  const _RouteCard({
    required this.destination,
    required this.distance,
    required this.duration,
    required this.preview,
    required this.profile,
    required this.onClear,
  });

  final Place destination;
  final String distance;
  final String duration;
  final bool preview;
  final String profile;
  final VoidCallback onClear;

  @override
  State<_RouteCard> createState() => _RouteCardState();
}

class _RouteCardState extends State<_RouteCard> {
  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>().settings;
    final colors = AppColors.forSettings(settings);
    final theme = Theme.of(context);
    final navigation = context.watch<NavigationProvider>();

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 10, 14),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(colors.cardRadius),
        border: Border.all(color: colors.hairline),
        boxShadow: [
          BoxShadow(
            color: colors.ink.withValues(alpha: 0.1),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        widget.destination.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                    if (widget.preview) ...[
                      const SizedBox(width: 8),
                      const MonoPill(label: 'Preview'),
                    ],
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '${widget.distance} · ${widget.duration} · ${widget.profile}',
                  style: theme.textTheme.bodySmall,
                ),
                if (navigation.isNavigating) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      if (navigation.nextManeuver != null)
                        TurnArrow(
                          type: navigation.nextManeuver!.type,
                          size: 20,
                          color: colors.accent,
                        )
                      else
                        const TurnArrow(
                          type: 'depart',
                          size: 20,
                        ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              navigation.nextManeuver?.instruction ??
                                  'Navigating',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: colors.accent,
                                fontWeight: FontWeight.w600,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              '${navigation.currentCue.distanceLabel} · ${navigation.currentCue.etaLabel}',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: colors.muted,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!navigation.isNavigating)
                AnimatedPulseButton(
                  onTap: () {
                    context.read<NavigationProvider>().start();
                  },
                  backgroundColor: colors.accent,
                  foregroundColor: colors.onAccent,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.play_arrow_rounded,
                        size: 16,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Start',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colors.onAccent,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                )
              else
                AnimatedPulseButton(
                  onTap: () {
                    context.read<NavigationProvider>().stop();
                  },
                  backgroundColor: colors.ink,
                  foregroundColor: colors.onAccent,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.stop_rounded,
                        size: 16,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Stop',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colors.onAccent,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 6),
              IconButton(
                tooltip: 'Clear route',
                onPressed: () {
                  context.read<NavigationProvider>().stop();
                  widget.onClear();
                },
                icon: const Icon(Icons.close_rounded, size: 20),
              ),
            ],
          ),
        ],
      ),
    );
  }
}


/// Bottom sheet listing nearby places discovered around the user's location.
class _NearbyPlacesSheet extends StatelessWidget {
  const _NearbyPlacesSheet({
    required this.places,
    required this.onChoose,
  });

  final List<Place> places;
  final ValueChanged<Place> onChoose;

  IconData _iconFor(String category) {
    final c = category.toLowerCase();
    if (c.contains('shop') ||
        c.contains('supermarket') ||
        c.contains('convenience') ||
        c.contains('grocery')) {
      return Icons.shopping_bag_rounded;
    }
    if (c.contains('coffee') || c.contains('cafe')) {
      return Icons.local_cafe_rounded;
    }
    if (c.contains('food') || c.contains('restaurant')) {
      return Icons.restaurant_rounded;
    }
    if (c.contains('pharmacy') || c.contains('hospital')) {
      return Icons.local_pharmacy_rounded;
    }
    if (c.contains('park') || c.contains('garden')) {
      return Icons.park_rounded;
    }
    if (c.contains('theatre') || c.contains('cinema')) {
      return Icons.movie_rounded;
    }
    if (c.contains('fuel') || c.contains('charging')) {
      return Icons.local_gas_station_rounded;
    }
    if (c.contains('atm') || c.contains('bank')) {
      return Icons.account_balance_rounded;
    }
    if (c.contains('salon') || c.contains('barber')) {
      return Icons.style_rounded;
    }
    if (c.contains('gym') || c.contains('fitness')) {
      return Icons.fitness_center_rounded;
    }
    return Icons.place_rounded;
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>().settings;
    final colors = AppColors.forSettings(settings);
    final theme = Theme.of(context);

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.5,
      maxChildSize: 0.85,
      minChildSize: 0.35,
      builder: (_, controller) => Container(
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          boxShadow: [
            BoxShadow(
              color: colors.ink.withValues(alpha: 0.2),
              blurRadius: 24,
              offset: const Offset(0, -10),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              margin: const EdgeInsets.only(top: 12, bottom: 8),
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: colors.hairline,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: colors.accentSoft,
                      shape: BoxShape.circle,
                      border: Border.all(color: colors.hairline),
                    ),
                    child: Icon(
                      Icons.place_rounded,
                      size: 20,
                      color: colors.accent,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Nearby Places',
                          style: theme.textTheme.titleLarge?.copyWith(
                            color: colors.ink,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          '${places.length} place${places.length == 1 ? '' : 's'} found',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => Navigator.of(context).pop(),
                    icon: Icon(
                      Icons.close_rounded,
                      size: 20,
                      color: colors.muted,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: places.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.place_rounded,
                            size: 48,
                            color: colors.muted.withValues(alpha: 0.5),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'No nearby places found',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: colors.ink,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Try moving the map to a different area.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.muted,
                            ),
                          ),
                        ],
                      ),
                    )
                  : ListView.separated(
                      controller: controller,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      itemCount: places.length,
                      separatorBuilder: (_, _) =>
                          const Hairline(indent: 16),
                      itemBuilder: (context, index) {
                        final place = places[index];
                        return InkWell(
                          key: ValueKey(
                            '${place.name}@${place.latitude.toStringAsFixed(4)},'
                            '${place.longitude.toStringAsFixed(4)}',
                          ),
                          onTap: () {
                            onChoose(place);
                            Navigator.of(context).pop();
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 12,
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  width: 36,
                                  height: 36,
                                  decoration: BoxDecoration(
                                    color: colors.accentSoft,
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
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        place.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.titleMedium,
                                      ),
                                      if (place.subtitle.isNotEmpty) ...[
                                        const SizedBox(height: 2),
                                        Text(
                                          place.subtitle,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(color: colors.muted),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                if (place.distanceLabel != null)
                                  Text(
                                    place.distanceLabel!,
                                    style: theme.textTheme.labelSmall
                                        ?.copyWith(
                                      color: colors.accent,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                              ],
                            ),
                          ),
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


/// Large, legible turn-by-turn HUD shown while navigating.
///
/// Direction arrow, distance to the next turn, instruction, speed and ETA
/// are all sized to stay readable on a phone and on desktop.
class _NavigationHud extends StatelessWidget {
  const _NavigationHud({required this.cue, required this.onStop});

  final NavigationCue cue;
  final VoidCallback onStop;

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>().settings;
    final colors = AppColors.forSettings(settings);
    final theme = Theme.of(context);

    final maneuver = cue.maneuver;
    final arrived = cue.state == NavigationState.arrived;
    final offRoute = cue.state == NavigationState.offRoute;
    final arrowType = arrived ? 'arrive' : (maneuver?.type ?? 'continue');
    final distance =
        arrived ? 'Arrived' : (maneuver != null ? cue.distanceLabel : '--');
    final instruction = arrived
        ? 'You have reached your destination'
        : offRoute
            ? 'Off route - head back to the line'
            : ((maneuver?.instruction.isNotEmpty ?? false)
                ? maneuver!.instruction
                : 'Following route');
    final speed =
        cue.speedKph >= 1 ? '${cue.speedKph.round()} km/h' : '-- km/h';

    return Semantics(
      liveRegion: true,
      label: '$instruction, $distance, speed $speed',
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 16, 8, 16),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(colors.cardRadius),
          border: Border.all(
            color: offRoute ? colors.ink : colors.hairline,
            width: offRoute ? 1.6 : 1,
          ),
          boxShadow: [
            BoxShadow(
              color: colors.ink.withValues(alpha: 0.16),
              blurRadius: 28,
              offset: const Offset(0, 12),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 92,
              height: 92,
              decoration: BoxDecoration(
                color: arrived ? colors.ink : colors.accent,
                shape: colors.pillRadius >= 100
                    ? BoxShape.circle
                    : BoxShape.rectangle,
                borderRadius: colors.pillRadius >= 100
                    ? null
                    : BorderRadius.circular(colors.buttonRadius),
              ),
              child: Center(
                child: TurnArrow(
                  type: arrowType,
                  size: 62,
                  color: colors.onAccent,
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    distance,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.displayMedium?.copyWith(
                      color: colors.ink,
                      fontWeight: FontWeight.w700,
                      height: 1.0,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    instruction,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.ink,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      _HudStat(icon: Icons.speed_rounded, label: speed),
                      _HudStat(
                        icon: Icons.schedule_rounded,
                        label: cue.etaLabel,
                      ),
                    ],
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Stop navigation',
              onPressed: onStop,
              icon: const Icon(Icons.close_rounded, size: 22),
            ),
          ],
        ),
      ),
    );
  }
}

/// Small labelled stat pill used inside the navigation HUD.
class _HudStat extends StatelessWidget {
  const _HudStat({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.forSettings(
      context.watch<SettingsProvider>().settings,
    );
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: colors.accentSoft,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: colors.hairline),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: colors.ink),
          const SizedBox(width: 6),
          Text(
            label,
            style: theme.textTheme.labelMedium?.copyWith(
              color: colors.ink,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
