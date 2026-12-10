import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/config/app_config.dart';
import '../core/models/models.dart';
import '../core/state/map_view_provider.dart';
import '../core/state/settings_provider.dart';
import '../core/theme/app_theme.dart';

/// A keyless, monochrome map. Tiles are rendered through a grayscale filter so
/// the map never competes with the app's typography.
class UntitledMap extends StatefulWidget {
  const UntitledMap({
    super.key,
    required this.layout,
    this.route,
    this.destination,
    this.incidents = const [],
    this.trafficKey,
  });

  final MapLayout layout;
  final RouteResult? route;
  final Place? destination;
  final List<TrafficIncident> incidents;
  final String? trafficKey;

  @override
  State<UntitledMap> createState() => _UntitledMapState();
}

class _UntitledMapState extends State<UntitledMap> {
  final MapController _controller = MapController();
  static const _origin = LatLng(51.5074, -0.1278);

  @override
  void didUpdateWidget(covariant UntitledMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.destination != oldWidget.destination &&
        widget.destination != null) {
      _moveTo(widget.destination!.latitude, widget.destination!.longitude, 15.2);
    }
    if (widget.destination == null && oldWidget.destination != null) {
      _moveTo(_origin.latitude, _origin.longitude, 13.4);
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

  _TileSource get _tileSource {
    switch (widget.layout) {
      case MapLayout.satellite:
        return const _TileSource(
          url: AppConfig.sentinelTiles,
          attribution: AppConfig.sentinelAttribution,
          maxZoom: 16,
        );
      case MapLayout.terrain:
        return const _TileSource(
          url: AppConfig.openTopoTiles,
          attribution: '© OpenTopoMap (CC-BY-SA) · © OpenStreetMap contributors',
          maxZoom: 17,
        );
      case MapLayout.transit:
      case MapLayout.traffic:
      case MapLayout.ink:
        return const _TileSource(
          url: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
          attribution: '© OpenStreetMap contributors',
          maxZoom: 19,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>().settings;
    final colors = AppColors.forSettings(settings);
    final source = _tileSource;
    final routePoints = widget.route?.geometry
            .map((point) => LatLng(point.$1, point.$2))
            .toList() ??
        const <LatLng>[];

    return Stack(
      fit: StackFit.expand,
      children: [
        ColorFiltered(
          colorFilter: const ColorFilter.matrix(<double>[
            0.2126, 0.7152, 0.0722, 0, 0,
            0.2126, 0.7152, 0.0722, 0, 0,
            0.2126, 0.7152, 0.0722, 0, 0,
            0, 0, 0, 1, 0,
          ]),
          child: FlutterMap(
            mapController: _controller,
            options: MapOptions(
              initialCenter: _origin,
              initialZoom: 13.4,
              minZoom: 3,
              maxZoom: source.maxZoom,
              backgroundColor: colors.background,
              interactionOptions: const InteractionOptions(
                flags: InteractiveFlag.all &
                    ~InteractiveFlag.rotate &
                    ~InteractiveFlag.flingAnimation,
              ),
            ),
            children: [
              TileLayer(
                urlTemplate: source.url,
                maxZoom: source.maxZoom,
                userAgentPackageName: 'com.jigyasa.app',
                tileProvider: NetworkTileProvider(),
              ),
              if (widget.layout == MapLayout.traffic &&
                  widget.trafficKey != null)
                Opacity(
                  opacity: 0.55,
                  child: TileLayer(
                    urlTemplate:
                        'https://api.tomtom.com/traffic/map/4/tile/flow/relative0/{z}/{x}/{y}.png?key=${widget.trafficKey}',
                    maxZoom: 18,
                    userAgentPackageName: 'com.jigyasa.app',
                    tileProvider: NetworkTileProvider(),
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
            ],
          ),
        ),
        if (settings.themeMode == 'dark' && !settings.highContrast)
          Positioned.fill(
            child: IgnorePointer(
              child: ColoredBox(
                color: Colors.black.withValues(alpha: 0.34),
              ),
            ),
          ),
        Positioned(
          left: 14,
          bottom: 132,
          right: 90,
          child: IgnorePointer(
            child: Text(
              source.attribution,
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

  List<Marker> _transitMarkers(AppColors colors) {
    const stations = <({String name, double lat, double lng})>[
      (name: 'King’s Cross', lat: 51.5308, lng: -0.1238),
      (name: 'Euston', lat: 51.5282, lng: -0.1337),
      (name: 'Oxford Circus', lat: 51.5152, lng: -0.1419),
      (name: 'Bank', lat: 51.5133, lng: -0.0886),
      (name: 'Waterloo', lat: 51.5031, lng: -0.1132),
      (name: 'Liverpool St', lat: 51.5178, lng: -0.0823),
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
                padding:
                    const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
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

class _TileSource {
  const _TileSource({
    required this.url,
    required this.attribution,
    required this.maxZoom,
  });

  final String url;
  final String attribution;
  final double maxZoom;
}

class _OriginDot extends StatelessWidget {
  const _OriginDot({required this.colors});

  final AppColors colors;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: colors.ink,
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
            BoxShadow(
              color: colors.ink.withValues(alpha: 0.18),
              blurRadius: 6,
            ),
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
