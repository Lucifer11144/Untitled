/// GTFS (General Transit Feed Specification) data models.
///
/// These models represent a minimal subset of GTFS needed for city transit
/// display: routes, stops, trips, stop times, and shapes. The data is loaded
/// from a bundled JSON asset (built by `scripts/build_gtfs.py`) and used to
/// render transit route shapes, show nearby stops, and announce upcoming
/// departures during navigation.
///
/// GTFS reference: https://gtfs.org/reference/
library;

import 'package:material_ui/material_ui.dart';

/// A transit route (e.g. "MTC Route 21C", "Chennai Metro Blue Line").
class GtfsRoute {
  const GtfsRoute({
    required this.routeId,
    required this.routeShortName,
    required this.routeLongName,
    required this.routeType,
    required this.routeColor,
    required this.routeTextColor,
    required this.agencyId,
  });

  final String routeId;
  final String routeShortName;   // e.g. "21C"
  final String routeLongName;    // e.g. "T. Nagar to Tambaram"
  final int routeType;           // 0=tram, 1=metro, 2=rail, 3=bus, ...
  final String routeColor;       // hex, e.g. "00E5FF"
  final String routeTextColor;   // hex
  final String agencyId;

  Color get color => _parseColor(routeColor);
  Color get textColor => _parseColor(routeTextColor);

  String get typeLabel => switch (routeType) {
        0 => 'Tram',
        1 => 'Metro / Rail',
        2 => 'Rail',
        3 => 'Bus',
        4 => 'Ferry',
        5 => 'Cable Car',
        6 => 'Gondola',
        7 => 'Funicular',
        _ => 'Transit',
      };
}

/// A transit stop (e.g. "T. Nagar Bus Stand", "Chennai Central").
class GtfsStop {
  const GtfsStop({
    required this.stopId,
    required this.stopName,
    required this.stopLat,
    required this.stopLon,
    required this.stopUrl,
    this.locationType = 0,
    this.parentStation,
  });

  final String stopId;
  final String stopName;
  final double stopLat;
  final double stopLon;
  final String stopUrl;
  final int locationType; // 0=stop, 1=station
  final String? parentStation;

  Color get markerColor => Colors.blueAccent;
}

/// A scheduled stop time for a trip.
class GtfsStopTime {
  const GtfsStopTime({
    required this.tripId,
    required this.stopId,
    required this.stopSequence,
    required this.arrivalTime,  // HH:MM:SS
    required this.departureTime, // HH:MM:SS
  });

  final String tripId;
  final String stopId;
  final int stopSequence;
  final String arrivalTime;
  final String departureTime;

  int get arrivalMinutesSinceMidnight => _hhmmToMinutes(arrivalTime);
  int get departureMinutesSinceMidnight => _hhmmToMinutes(departureTime);
}

/// A transit trip (one occurrence of a route running).
class GtfsTrip {
  const GtfsTrip({
    required this.routeId,
    required this.tripId,
    required this.tripHeadsign,
    required this.directionId,
    required this.serviceId,
    required this.shapeId,
  });

  final String routeId;
  final String tripId;
  final String tripHeadsign;
  final int directionId;
  final String serviceId;
  final String shapeId;
}

/// A shape point (polyline vertex) for rendering a route on the map.
class GtfsShapePoint {
  const GtfsShapePoint({
    required this.shapeId,
    required this.shapePtLat,
    required this.shapePtLon,
    required this.shapePtSequence,
    this.shapeDistTraveled,
  });

  final String shapeId;
  final double shapePtLat;
  final double shapePtLon;
  final int shapePtSequence;
  final double? shapeDistTraveled;
}

/// Next departure at a stop.
class GtfsDeparture {
  const GtfsDeparture({
    required this.tripId,
    required this.routeId,
    required this.routeShortName,
    required this.routeLongName,
    required this.stopId,
    required this.departureTime,
    required this.headsign,
  });

  final String tripId;
  final String routeId;
  final String routeShortName;
  final String routeLongName;
  final String stopId;
  final String departureTime; // HH:MM
  final String headsign;

  int get departureMinutesSinceMidnight => _hhmmToMinutes(departureTime);
}

/// Parses HH:MM:SS or HH:MM into minutes since midnight.
int _hhmmToMinutes(String time) {
  final parts = time.split(':');
  if (parts.length < 2) return 0;
  final h = int.tryParse(parts[0]) ?? 0;
  final m = int.tryParse(parts[1]) ?? 0;
  return h * 60 + m;
}

Color _parseColor(String? hex) {
  if (hex == null || hex.isEmpty) return Colors.blueAccent;
  final clean = hex.replaceFirst('#', '');
  if (clean.length == 6) {
    return Color(int.parse('FF$clean', radix: 16));
  }
  return Colors.blueAccent;
}
