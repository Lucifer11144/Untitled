/// Transit (GTFS) service for city-level public transport.
///
/// Loads a bundled GTFS JSON asset (built by `scripts/build_gtfs.py`) and
/// provides:
///   - Route shapes for rendering on the map
///   - Nearby stop discovery
///   - Next departures at a stop
///   - Transit route options between two points
///
/// This is inter-city schedule data (GTFS), distinct from the Kaggle
/// intercity bus dataset (Milestone 2). GTFS has stop-level coordinates,
/// route shapes, and scheduled times - suitable for city transit navigation.
///
/// All data is bundled offline; no network calls are made.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show AssetBundle, rootBundle;

import 'package:voyager/core/models/transit_route.dart';

/// GTFS data container loaded from the bundled asset.
class GtfsData {
  const GtfsData({
    required this.routes,
    required this.stops,
    required this.stopTimes,
    required this.trips,
    required this.shapes,
  });

  static const GtfsData empty = GtfsData(
    routes: {},
    stops: {},
    stopTimes: {},
    trips: {},
    shapes: {},
  );

  final Map<String, GtfsRoute> routes;
  final Map<String, GtfsStop> stops;
  final Map<String, List<GtfsStopTime>> stopTimes; // stopId -> times
  final Map<String, GtfsTrip> trips;
  final Map<String, List<GtfsShapePoint>> shapes; // shapeId -> points

  bool get isEmpty => routes.isEmpty && stops.isEmpty;
}

/// Parses the bundled GTFS JSON asset. Top-level so it can run inside
/// [compute] on a background isolate.
GtfsData parseGtfs(String raw) {
  final Object? decoded;
  try {
    decoded = jsonDecode(raw);
  } catch (_) {
    return GtfsData.empty;
  }
  if (decoded is! Map) return GtfsData.empty;

  final routes = <String, GtfsRoute>{};
  final stops = <String, GtfsStop>{};
  final stopTimes = <String, List<GtfsStopTime>>{};
  final trips = <String, GtfsTrip>{};
  final shapes = <String, List<GtfsShapePoint>>{};

  // Routes
  final routesRaw = decoded['routes'];
  if (routesRaw is List) {
    for (final r in routesRaw) {
      if (r is! Map) continue;
      final routeId = r['route_id']?.toString() ?? '';
      if (routeId.isEmpty) continue;
      routes[routeId] = GtfsRoute(
        routeId: routeId,
        routeShortName: r['route_short_name']?.toString() ?? '',
        routeLongName: r['route_long_name']?.toString() ?? '',
        routeType: (r['route_type'] as num?)?.toInt() ?? 3,
        routeColor: r['route_color']?.toString() ?? '00E5FF',
        routeTextColor: r['route_text_color']?.toString() ?? 'FFFFFF',
        agencyId: r['agency_id']?.toString() ?? '',
      );
    }
  }

  // Stops
  final stopsRaw = decoded['stops'];
  if (stopsRaw is List) {
    for (final s in stopsRaw) {
      if (s is! Map) continue;
      final stopId = s['stop_id']?.toString() ?? '';
      if (stopId.isEmpty) continue;
      stops[stopId] = GtfsStop(
        stopId: stopId,
        stopName: s['stop_name']?.toString() ?? 'Stop',
        stopLat: (s['stop_lat'] as num?)?.toDouble() ?? 0.0,
        stopLon: (s['stop_lon'] as num?)?.toDouble() ?? 0.0,
        stopUrl: s['stop_url']?.toString() ?? '',
        locationType: (s['location_type'] as num?)?.toInt() ?? 0,
        parentStation: s['parent_station']?.toString(),
      );
    }
  }

  // Trips
  final tripsRaw = decoded['trips'];
  if (tripsRaw is List) {
    for (final t in tripsRaw) {
      if (t is! Map) continue;
      final tripId = t['trip_id']?.toString() ?? '';
      if (tripId.isEmpty) continue;
      trips[tripId] = GtfsTrip(
        routeId: t['route_id']?.toString() ?? '',
        tripId: tripId,
        tripHeadsign: t['trip_headsign']?.toString() ?? '',
        directionId: (t['direction_id'] as num?)?.toInt() ?? 0,
        serviceId: t['service_id']?.toString() ?? '',
        shapeId: t['shape_id']?.toString() ?? '',
      );
    }
  }

  // Stop times
  final stopTimesRaw = decoded['stop_times'];
  if (stopTimesRaw is List) {
    for (final st in stopTimesRaw) {
      if (st is! Map) continue;
      final stopId = st['stop_id']?.toString() ?? '';
      if (stopId.isEmpty) continue;
      stopTimes.putIfAbsent(stopId, () => []).add(GtfsStopTime(
        tripId: st['trip_id']?.toString() ?? '',
        stopId: stopId,
        stopSequence: (st['stop_sequence'] as num?)?.toInt() ?? 0,
        arrivalTime: st['arrival_time']?.toString() ?? '',
        departureTime: st['departure_time']?.toString() ?? '',
      ));
    }
  }

  // Shapes
  final shapesRaw = decoded['shapes'];
  if (shapesRaw is List) {
    for (final sh in shapesRaw) {
      if (sh is! Map) continue;
      final shapeId = sh['shape_id']?.toString() ?? '';
      if (shapeId.isEmpty) continue;
      shapes.putIfAbsent(shapeId, () => []).add(GtfsShapePoint(
        shapeId: shapeId,
        shapePtLat: (sh['shape_pt_lat'] as num?)?.toDouble() ?? 0.0,
        shapePtLon: (sh['shape_pt_lon'] as num?)?.toDouble() ?? 0.0,
        shapePtSequence: (sh['shape_pt_sequence'] as num?)?.toInt() ?? 0,
        shapeDistTraveled: (sh['shape_dist_traveled'] as num?)?.toDouble(),
      ));
    }
    // Sort each shape's points by sequence.
    for (final entry in shapes.entries) {
      entry.value.sort((a, b) => a.shapePtSequence.compareTo(b.shapePtSequence));
    }
  }

  return GtfsData(
    routes: routes,
    stops: stops,
    stopTimes: stopTimes,
    trips: trips,
    shapes: shapes,
  );
}

/// Offline-first GTFS transit service.
///
/// Loaded once from the bundled asset, off the UI thread. Provides route
/// shapes for map rendering, nearby stops, and next departures.
class TransitService extends ChangeNotifier {
  TransitService({this._bundle, this._assetPath = defaultAssetPath});

  static const String defaultAssetPath = 'assets/data/gtfs_chennai.json';

  final AssetBundle? _bundle;
  final String _assetPath;

  GtfsData _data = GtfsData.empty;
  bool _ready = false;
  bool _loading = false;
  Object? _error;

  bool get ready => _ready;
  bool get loading => _loading;
  int get routeCount => _data.routes.length;
  int get stopCount => _data.stops.length;
  Object? get error => _error;

  /// Loads and parses the GTFS asset. Safe to call more than once.
  Future<void> load() async {
    if (_ready || _loading) return;
    _loading = true;
    notifyListeners();
    try {
      final raw = await (_bundle ?? rootBundle).loadString(_assetPath);
      _data = await compute(parseGtfs, raw);
      _error = null;
    } catch (error) {
      _error = error;
      _data = GtfsData.empty;
    } finally {
      _ready = true;
      _loading = false;
      notifyListeners();
    }
  }

  /// All routes, sorted by short name.
  List<GtfsRoute> get allRoutes {
    final list = _data.routes.values.toList();
    list.sort((a, b) => a.routeShortName.compareTo(b.routeShortName));
    return list;
  }

  /// All stops, sorted by name.
  List<GtfsStop> get allStops {
    final list = _data.stops.values.toList();
    list.sort((a, b) => a.stopName.compareTo(b.stopName));
    return list;
  }

  /// Shape points for a route (concatenates all trips' shapes for that route).
  List<(double lat, double lng)> getRouteShape(String routeId) {
    final points = <(double, double)>{};
    for (final trip in _data.trips.values) {
      if (trip.routeId != routeId) continue;
      final shapePoints = _data.shapes[trip.shapeId];
      if (shapePoints != null) {
        for (final p in shapePoints) {
          points.add((p.shapePtLat, p.shapePtLon));
        }
      }
    }
    return points.toList();
  }

  /// Stops near a location (haversine within [radiusMeters]).
  List<GtfsStop> stopsNear(double lat, double lon,
      {double radiusMeters = 1000, int limit = 20}) {
    final hits = <GtfsStop>[];
    for (final stop in _data.stops.values) {
      final d = haversineMeters(lat, lon, stop.stopLat, stop.stopLon);
      if (d <= radiusMeters) {
        hits.add(stop);
      }
    }
    hits.sort((a, b) {
      final da = haversineMeters(lat, lon, a.stopLat, a.stopLon);
      final db = haversineMeters(lat, lon, b.stopLat, b.stopLon);
      return da.compareTo(db);
    });
    return hits.take(limit).toList();
  }

  /// Next departures at [stopId] after [afterMinutes] (minutes since midnight).
  List<GtfsDeparture> nextDepartures(String stopId, int afterMinutes,
      {int limit = 10}) {
    final times = _data.stopTimes[stopId];
    if (times == null) return const [];

    final departures = <GtfsDeparture>[];
    for (final st in times) {
      final depMin = st.departureMinutesSinceMidnight;
      if (depMin < afterMinutes) continue;
      final trip = _data.trips[st.tripId];
      if (trip == null) continue;
      final route = _data.routes[trip.routeId];
      if (route == null) continue;
      departures.add(GtfsDeparture(
        tripId: st.tripId,
        routeId: route.routeId,
        routeShortName: route.routeShortName,
        routeLongName: route.routeLongName,
        stopId: stopId,
        departureTime: st.departureTime,
        headsign: trip.tripHeadsign,
      ));
    }
    departures.sort((a, b) =>
        a.departureMinutesSinceMidnight.compareTo(b.departureMinutesSinceMidnight));
    return departures.take(limit).toList();
  }

  /// Search stops by name (fuzzy prefix match).
  List<GtfsStop> searchStops(String query, {int limit = 20}) {
    final q = query.toLowerCase();
    final hits = <GtfsStop>[];
    for (final stop in _data.stops.values) {
      if (stop.stopName.toLowerCase().contains(q)) {
        hits.add(stop);
      }
    }
    hits.sort((a, b) => a.stopName.compareTo(b.stopName));
    return hits.take(limit).toList();
  }
}

/// Haversine distance in meters between two lat/lng points.
double haversineMeters(double lat1, double lng1, double lat2, double lng2) {
  const earthRadius = 6371000.0;
  final dLat = (lat2 - lat1) * math.pi / 180;
  final dLng = (lng2 - lng1) * math.pi / 180;
  final a =
      math.sin(dLat / 2) * math.sin(dLat / 2) +
      math.cos(lat1 * math.pi / 180) *
          math.cos(lat2 * math.pi / 180) *
          math.sin(dLng / 2) *
          math.sin(dLng / 2);
  return earthRadius * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
}
