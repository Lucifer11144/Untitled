import 'dart:math' as math;
import 'dart:ui' as ui show Paint, Path, PaintingStyle;

import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:voyager/core/map/map_styles.dart';
import 'package:voyager/core/models/models.dart';
import 'package:voyager/core/services/location_service.dart';
import 'package:voyager/core/state/map_view_provider.dart';
import 'package:voyager/core/state/settings_provider.dart';
import 'package:voyager/core/theme/app_theme.dart';

/// A keyless map with selectable styles: Ink and Blueprint tint the tiles
/// through filters, while Paper, Midnight, Streets and the imagery bases keep
/// their provider colours.
///
/// Also renders the live GPS puck, drops search-result pins, and animates
/// fly-to / fit-bounds camera requests from [MapViewProvider].
class VoyagerMap extends StatefulWidget {
  const VoyagerMap({
    super.key,
    required this.layout,
    this.route,
    this.destination,
    this.incidents = const [],
    this.trafficKey,
    this.userLocation,
    this.searchPins = const [],
    this.selectedSearchPinKey,
    this.onSearchPinTap,
    this.nearbyPlaces = const [],
    this.onNearbyPlaceTap,
    this.flyToRequest,
    this.fitBoundsRequest,
    this.onUserPan,
    this.onCameraCenter,
  });

  final MapLayout layout;
  final RouteResult? route;
  final Place? destination;
  final List<TrafficIncident> incidents;
  final String? trafficKey;
  final LocationFix? userLocation;
  final List<Place> searchPins;
  final String? selectedSearchPinKey;
  final ValueChanged<Place>? onSearchPinTap;
  final List<Place> nearbyPlaces;
  final ValueChanged<Place>? onNearbyPlaceTap;
  final ({double lat, double lng, double zoom, int seq})? flyToRequest;
  final ({double south, double west, double north, double east, int seq})?
  fitBoundsRequest;

  /// Fired when the user drags the map (used to cancel GPS following).
  final VoidCallback? onUserPan;

  /// Reports the camera centre for location-biased search fallback.
  final void Function(double lat, double lng)? onCameraCenter;

  @override
  State<VoyagerMap> createState() => _VoyagerMapState();
}

class _VoyagerMapState extends State<VoyagerMap>
    with SingleTickerProviderStateMixin {
  final MapController _controller = MapController();

  /// Home view: Chennai, Tamil Nadu.
  static const _origin = LatLng(13.0827, 80.2707);

  /// One provider per tile layer. Building these inside `build()` created a
  /// fresh image cache on every rebuild, which re-downloaded tiles and caused
  /// visible stutter. `TileLayer` disposes the provider it is given, so the
  /// base and traffic layers must not share an instance.
  late final NetworkTileProvider _baseTileProvider = NetworkTileProvider();
  late final NetworkTileProvider _trafficTileProvider = NetworkTileProvider();

  late final AnimationController _glide = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 650),
  )..addListener(_onGlideTick);

  LatLng? _glideFrom;
  LatLng? _glideTo;
  double _glideFromZoom = 13.4;
  double _glideToZoom = 15.5;
  bool _glideActive = false;

  @override
  void dispose() {
    _glide.dispose();
    super.dispose();
  }

  void _onGlideTick() {
    if (!_glideActive || !mounted) return;
    final from = _glideFrom;
    final to = _glideTo;
    if (from == null || to == null) return;
    final t = Curves.easeInOut.transform(_glide.value);
    try {
      _controller.move(
        LatLng(
          from.latitude + (to.latitude - from.latitude) * t,
          from.longitude + (to.longitude - from.longitude) * t,
        ),
        _glideFromZoom + (_glideToZoom - _glideFromZoom) * t,
      );
    } catch (_) {
      // Controller not attached yet.
    }
    if (_glide.isCompleted) _glideActive = false;
  }

  void _animateTo(double lat, double lng, double zoom) {
    LatLng current;
    double currentZoom;
    try {
      current = _controller.camera.center;
      currentZoom = _controller.camera.zoom;
    } catch (_) {
      current = _origin;
      currentZoom = zoom;
    }
    // Never glide past the active style's cap (16.5 on paper/midnight/
    // blueprint/transit/traffic) or the requested focus zoom.
    final style = MapTileStyle.forLayout(
      widget.layout,
      Theme.of(context).brightness,
    );
    final targetZoom = zoom.clamp(3.0, style.maxZoom);
    _glideFrom = current;
    _glideTo = LatLng(lat, lng);
    _glideFromZoom = currentZoom;
    _glideToZoom = targetZoom;
    _glideActive = true;
    _glide.forward(from: 0);
  }

  @override
  void didUpdateWidget(covariant VoyagerMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.flyToRequest != null &&
        oldWidget.flyToRequest?.seq != widget.flyToRequest!.seq) {
      final req = widget.flyToRequest!;
      _animateTo(req.lat, req.lng, req.zoom);
    }
    if (widget.fitBoundsRequest != null &&
        oldWidget.fitBoundsRequest?.seq != widget.fitBoundsRequest!.seq) {
      final req = widget.fitBoundsRequest!;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        try {
          _controller.fitCamera(
            CameraFit.bounds(
              bounds: LatLngBounds(
                LatLng(req.south, req.west),
                LatLng(req.north, req.east),
              ),
              padding: const EdgeInsets.fromLTRB(48, 120, 48, 160),
            ),
          );
        } catch (_) {
          _animateTo(
            (req.south + req.north) / 2,
            (req.west + req.east) / 2,
            14.5,
          );
        }
      });
    }
    if (widget.destination != oldWidget.destination &&
        widget.destination != null) {
      _moveTo(
        widget.destination!.latitude,
        widget.destination!.longitude,
        15.2,
      );
    }
    if (widget.destination == null && oldWidget.destination != null) {
      _moveTo(_origin.latitude, _origin.longitude, 13.4);
    }
    // Clamp zoom when switching styles so the user can't be left zoomed past
    // the new style's max zoom (which would request missing tiles and show
    // "Map data not yet available").
    if (widget.layout != oldWidget.layout) {
      final newStyle = MapTileStyle.forLayout(
        widget.layout,
        Theme.of(context).brightness,
      );
      try {
        final currentZoom = _controller.camera.zoom;
        if (currentZoom > newStyle.maxZoom) {
          _controller.move(
            _controller.camera.center,
            newStyle.maxZoom,
          );
        }
      } catch (_) {
        // Map controller not attached yet; zoom will apply on first build.
      }
    }
  }

  void _moveTo(double lat, double lng, double zoom) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      try {
        _controller.move(LatLng(lat, lng), zoom);
      } catch (_) {
        // The map may not be attached yet; the initial camera still applies.
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>().settings;
    final colors = AppColors.forSettings(settings);
    final style = MapTileStyle.forLayout(
      widget.layout,
      Theme.of(context).brightness,
    );
    final routePoints =
        widget.route?.geometry
            .map((point) => LatLng(point.$1, point.$2))
            .toList() ??
        const <LatLng>[];

    return Stack(
      fit: StackFit.expand,
      children: [
        FlutterMap(
          mapController: _controller,
          options: MapOptions(
            initialCenter: _origin,
            initialZoom: 13.4,
            minZoom: 3,
            maxZoom: style.maxZoom,
            backgroundColor: colors.background,
            onPositionChanged: (camera, hasGesture) {
              widget.onCameraCenter?.call(
                camera.center.latitude,
                camera.center.longitude,
              );
              if (hasGesture) widget.onUserPan?.call();
              // Hard-stop: never let the camera exceed the style's maxZoom.
              // This is a belt-and-suspenders clamp on top of MapOptions.maxZoom.
              if (camera.zoom > style.maxZoom) {
                _controller.move(camera.center, style.maxZoom);
              }
            },
            interactionOptions: const InteractionOptions(
              flags:
                  InteractiveFlag.all &
                  ~InteractiveFlag.rotate &
                  ~InteractiveFlag.flingAnimation,
            ),
          ),
          children: [
            TileLayer(
              urlTemplate: style.url,
              maxZoom: style.maxZoom,
              maxNativeZoom: style.maxNativeZoom?.toInt() ?? style.maxZoom.toInt(),
              userAgentPackageName: 'com.jigyasa.app',
              tileProvider: _baseTileProvider,
              tileBuilder: style.filter == null
                  ? null
                  : (context, tileWidget, tile) => ColorFiltered(
                      colorFilter: style.filter!,
                      child: tileWidget,
                    ),
            ),
            if (widget.layout == MapLayout.traffic && widget.trafficKey != null)
              Opacity(
                opacity: 0.55,
                child: TileLayer(
                  urlTemplate:
                      'https://api.tomtom.com/traffic/map/4/tile/flow/relative0/{z}/{x}/{y}.png?key=${widget.trafficKey}',
                  maxZoom: style.maxZoom,
                  maxNativeZoom: style.maxNativeZoom?.toInt() ?? style.maxZoom.toInt(),
                  userAgentPackageName: 'com.jigyasa.app',
                  tileProvider: _trafficTileProvider,
                ),
              ),
            if (widget.route != null)
              PolylineLayer(
                polylines: [
                  Polyline(
                    points: routePoints,
                    strokeWidth: 5,
                    color: colors.ink,
                    borderStrokeWidth: 2,
                    borderColor: colors.surface,
                  ),
                ],
              ),
            if (widget.searchPins.isNotEmpty)
              MarkerLayer(markers: _searchPinMarkers(colors)),
            if (widget.userLocation != null)
              MarkerLayer(
                markers: [
                  Marker(
                    point: LatLng(
                      widget.userLocation!.latitude,
                      widget.userLocation!.longitude,
                    ),
                    width: 140,
                    height: 140,
                    alignment: Alignment.center,
                    child: _UserPuck(fix: widget.userLocation!),
                  ),
                ],
              )
            else
              MarkerLayer(
                markers: [
                  Marker(
                    point: _origin,
                    width: 22,
                    height: 22,
                    child: _OriginDot(colors: colors),
                  ),
                ],
              ),
            if (widget.layout == MapLayout.transit)
              MarkerLayer(markers: _transitMarkers(colors)),
            if (widget.destination != null)
              MarkerLayer(
                markers: [
                  Marker(
                    point: LatLng(
                      widget.destination!.latitude,
                      widget.destination!.longitude,
                    ),
                    width: 150,
                    height: 74,
                    alignment: Alignment.topCenter,
                    child: _DestinationMarker(
                      place: widget.destination!,
                      colors: colors,
                    ),
                  ),
                ],
              ),
            if (widget.incidents.isNotEmpty)
              MarkerLayer(
                markers: [
                  for (final incident in widget.incidents)
                    Marker(
                      point: LatLng(incident.latitude, incident.longitude),
                      width: 34,
                      height: 34,
                      child: _IncidentMarker(
                        incident: incident,
                        colors: colors,
                      ),
                    ),
                ],
              ),
            if (widget.nearbyPlaces.isNotEmpty)
              MarkerLayer(markers: _nearbyPlaceMarkers(colors)),
          ],
        ),
        if (!style.isDark &&
            settings.themeMode == 'dark' &&
            !settings.highContrast)
          Positioned.fill(
            child: IgnorePointer(
              child: ColoredBox(color: Colors.black.withValues(alpha: 0.34)),
            ),
          ),
        Positioned(
          left: 14,
          bottom: 132,
          right: 90,
          child: IgnorePointer(
            child: Text(
              style.attribution,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: colors.ink.withValues(alpha: 0.6),
                fontSize: 10,
                letterSpacing: 0.2,
              ),
            ),
          ),
        ),
      ],
    );
  }

  List<Marker>? _pinMarkersCache;
  List<Place>? _pinMarkersFor;
  String? _pinMarkersSelected;
  Color? _pinMarkersInk;
  Color? _pinMarkersAccent;

  /// Memoized: the map rebuilds on every camera tick, but the pin widgets
  /// only change when the pin list, selection, or palette changes.
  List<Marker> _searchPinMarkers(AppColors colors) {
    final cached = _pinMarkersCache;
    if (cached != null &&
        identical(widget.searchPins, _pinMarkersFor) &&
        widget.selectedSearchPinKey == _pinMarkersSelected &&
        colors.ink == _pinMarkersInk &&
        colors.accent == _pinMarkersAccent) {
      return cached;
    }
    final markers = [
      for (final place in widget.searchPins)
        Marker(
          point: LatLng(place.latitude, place.longitude),
          width: 150,
          height: 76,
          alignment: Alignment.topCenter,
          child: _SearchPin(
            key: ValueKey(_pinKey(place)),
            place: place,
            colors: colors,
            selected: _pinKey(place) == widget.selectedSearchPinKey,
            onTap: widget.onSearchPinTap == null
                ? null
                : () => widget.onSearchPinTap!(place),
          ),
        ),
    ];
    _pinMarkersCache = markers;
    _pinMarkersFor = widget.searchPins;
    _pinMarkersSelected = widget.selectedSearchPinKey;
    _pinMarkersInk = colors.ink;
    _pinMarkersAccent = colors.accent;
    return markers;
  }

  /// Memoized markers for nearby places (shops, theatres, etc.).
  List<Marker> _nearbyPlaceMarkers(AppColors colors) {
    return [
      for (final place in widget.nearbyPlaces)
        Marker(
          point: LatLng(place.latitude, place.longitude),
          width: 150,
          height: 76,
          alignment: Alignment.topCenter,
          child: _NearbyPlaceMarker(
            key: ValueKey('${place.latitude.toStringAsFixed(5)},${place.longitude.toStringAsFixed(5)}|${place.name}'),
            place: place,
            colors: colors,
            onTap: widget.onNearbyPlaceTap == null
                ? null
                : () => widget.onNearbyPlaceTap!(place),
          ),
        ),
    ];
  }

  static String _pinKey(Place place) =>
      '${place.latitude.toStringAsFixed(5)},${place.longitude.toStringAsFixed(5)}|${place.name}';

  List<Marker> _transitMarkers(AppColors colors) {
    const stations = <({String name, double lat, double lng})>[
      (name: 'Chennai Central', lat: 13.0827, lng: 80.2755),
      (name: 'Chennai Egmore', lat: 13.0784, lng: 80.2612),
      (name: 'Chennai Beach', lat: 13.0924, lng: 80.2856),
      (name: 'Guindy', lat: 13.0067, lng: 80.2206),
      (name: 'Tambaram', lat: 12.9249, lng: 80.1000),
      (name: 'Chennai Airport', lat: 12.9941, lng: 80.1709),
    ];
    return [
      for (final station in stations)
        Marker(
          point: LatLng(station.lat, station.lng),
          width: 120,
          height: 44,
          alignment: Alignment.topCenter,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  color: colors.surface,
                  shape: BoxShape.circle,
                  border: Border.all(color: colors.ink, width: 2.5),
                ),
              ),
              const SizedBox(height: 3),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                color: colors.surface.withValues(alpha: 0.8),
                child: Text(
                  station.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    fontSize: 9,
                    letterSpacing: 0,
                    color: colors.ink,
                  ),
                ),
              ),
            ],
          ),
        ),
    ];
  }
}

class _OriginDot extends StatelessWidget {
  const _OriginDot({required this.colors});

  final AppColors colors;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: colors.accent,
        shape: BoxShape.circle,
        border: Border.all(color: colors.surface, width: 3),
        boxShadow: [
          BoxShadow(
            color: colors.ink.withValues(alpha: 0.22),
            blurRadius: 8,
            spreadRadius: 4,
          ),
        ],
      ),
    );
  }
}

class _DestinationMarker extends StatelessWidget {
  const _DestinationMarker({required this.place, required this.colors});

  final Place place;
  final AppColors colors;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: colors.ink,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            place.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelSmall?.copyWith(
              color: colors.surface,
              letterSpacing: 0.2,
            ),
          ),
        ),
        const SizedBox(height: 4),
        Container(
          width: 18,
          height: 18,
          decoration: BoxDecoration(
            color: colors.surface,
            shape: BoxShape.circle,
            border: Border.all(color: colors.ink, width: 4),
          ),
        ),
        Container(width: 2, height: 12, color: colors.ink),
      ],
    );
  }
}

class _IncidentMarker extends StatelessWidget {
  const _IncidentMarker({required this.incident, required this.colors});

  final TrafficIncident incident;
  final AppColors colors;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: incident.description,
      child: Container(
        decoration: BoxDecoration(
          color: colors.surface,
          shape: BoxShape.circle,
          border: Border.all(color: colors.ink, width: 2),
          boxShadow: [
            BoxShadow(color: colors.ink.withValues(alpha: 0.18), blurRadius: 6),
          ],
        ),
        child: Center(
          child: Icon(
            incident.magnitude > 2
                ? Icons.priority_high_rounded
                : Icons.error_outline_rounded,
            size: 16,
            color: colors.ink,
          ),
        ),
      ),
    );
  }
}

/// Search-result pin: category-coloured teardrop with optional label.
class _SearchPin extends StatelessWidget {
  const _SearchPin({
    super.key,
    required this.place,
    required this.colors,
    required this.selected,
    this.onTap,
  });

  final Place place;
  final AppColors colors;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: TweenAnimationBuilder<double>(
        key: ValueKey('${place.name}-${place.latitude}-$selected'),
        tween: Tween<double>(begin: selected ? 0.8 : 1, end: 1),
        duration: const Duration(milliseconds: 400),
        curve: Curves.elasticOut,
        builder: (context, scale, child) =>
            Transform.scale(scale: scale * (selected ? 1.18 : 1), child: child),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              constraints: const BoxConstraints(maxWidth: 146),
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
              decoration: BoxDecoration(
                // Appearance-synced ink label (not a fixed dark pill).
                color: colors.ink,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: colors.surface, width: 1.2),
              ),
              child: Text(
                place.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colors.surface,
                  fontSize: 10,
                  letterSpacing: 0.2,
                ),
              ),
            ),
            const SizedBox(height: 4),
            Container(
              width: selected ? 36 : 30,
              height: selected ? 36 : 30,
              decoration: BoxDecoration(
                color: colors.accent,
                shape: BoxShape.circle,
                border: Border.all(
                  color: colors.surface,
                  width: selected ? 3 : 2.5,
                ),
                boxShadow: colors.dropShadows
                    ? [
                        BoxShadow(
                          color: colors.ink.withValues(alpha: 0.3),
                          blurRadius: 8,
                          offset: const Offset(0, 3),
                        ),
                      ]
                    : null,
              ),
              child: Icon(
                Icons.place_rounded,
                size: selected ? 18 : 15,
                color: colors.onAccent,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Nearby place marker: category-coloured teardrop with distance badge.
class _NearbyPlaceMarker extends StatelessWidget {
  const _NearbyPlaceMarker({
    super.key,
    required this.place,
    required this.colors,
    this.onTap,
  });

  final Place place;
  final AppColors colors;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final distance = place.subtitle.isNotEmpty ? place.subtitle : '';
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            constraints: const BoxConstraints(maxWidth: 146),
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
            decoration: BoxDecoration(
              color: colors.ink,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: colors.surface, width: 1.2),
            ),
            child: Text(
              place.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                color: colors.surface,
                fontSize: 10,
                letterSpacing: 0.2,
              ),
            ),
          ),
          if (distance.isNotEmpty) ...[
            const SizedBox(height: 3),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: colors.accent.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: colors.accent, width: 1),
              ),
              child: Text(
                distance,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colors.accent,
                  fontSize: 9,
                  letterSpacing: 0.1,
                ),
              ),
            ),
          ],
          const SizedBox(height: 4),
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: colors.accent,
              shape: BoxShape.circle,
              border: Border.all(color: colors.surface, width: 2.5),
              boxShadow: [
                BoxShadow(
                  color: colors.ink.withValues(alpha: 0.3),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Icon(
              Icons.place_rounded,
              size: 15,
              color: colors.onAccent,
            ),
          ),
        ],
      ),
    );
  }
}

/// Live GPS puck: pulsing halo, accuracy disc, optional heading cone,
/// glowing accent dot (appearance-synced) with a surface ring.
class _UserPuck extends StatefulWidget {
  const _UserPuck({required this.fix});

  final LocationFix fix;

  @override
  State<_UserPuck> createState() => _UserPuckState();
}

class _UserPuckState extends State<_UserPuck>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  )..repeat();

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Appearance-synced puck: accent dot/halo/pulse + surface ring, so it
    // follows Hive/Bloom/Glass/Graphite in both modes (watches settings).
    final colors = AppColors.forSettings(
      context.watch<SettingsProvider>().settings,
    );
    final accent = colors.accent;
    final accuracy = (widget.fix.accuracyMeters ?? 30).clamp(20, 90);
    return AnimatedBuilder(
      animation: _pulse,
      builder: (context, _) {
        final t = _pulse.value;
        return Stack(
          alignment: Alignment.center,
          children: [
            if (widget.fix.heading != null)
              Transform.rotate(
                angle: widget.fix.heading! * math.pi / 180,
                child: CustomPaint(
                  size: const Size(120, 120),
                  painter: _ConePainter(accent.withValues(alpha: 0.20)),
                ),
              ),
            Container(
              width: accuracy * 1.6,
              height: accuracy * 1.6,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.14),
                shape: BoxShape.circle,
              ),
            ),
            Container(
              width: 30 + t * 80,
              height: 30 + t * 80,
              decoration: BoxDecoration(
                color: Colors.transparent,
                shape: BoxShape.circle,
                border: Border.all(
                  color: accent.withValues(alpha: (1 - t) * 0.65),
                  width: 2,
                ),
              ),
            ),
            Container(
              width: 20,
              height: 20,
              decoration: BoxDecoration(
                color: accent,
                shape: BoxShape.circle,
                border: Border.all(color: colors.surface, width: 3),
                boxShadow: [
                  BoxShadow(
                    color: accent.withValues(alpha: 0.8),
                    blurRadius: 14,
                    spreadRadius: 3,
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _ConePainter extends CustomPainter {
  const _ConePainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final paint = ui.Paint()
      ..style = ui.PaintingStyle.fill
      ..color = color;
    final path = ui.Path()
      ..moveTo(center.dx, center.dy - size.height / 2)
      ..lineTo(center.dx - size.width * 0.22, center.dy)
      ..lineTo(center.dx + size.width * 0.22, center.dy)
      ..close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _ConePainter oldDelegate) =>
      oldDelegate.color != color;
}


