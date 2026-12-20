enum TravelProfile { walk, wheelchair, cycle, drive }

class Place {
  const Place({
    required this.name,
    required this.subtitle,
    required this.category,
    required this.latitude,
    required this.longitude,
    this.accessibility = const [],
    this.distanceMeters,
  });

  final String name;
  final String subtitle;
  final String category;
  final double latitude;
  final double longitude;
  final List<String> accessibility;
  final double? distanceMeters;

  String? get distanceLabel {
    final meters = distanceMeters;
    if (meters == null) return null;
    if (meters < 1000) return '${meters.round()} m';
    return '${(meters / 1000).toStringAsFixed(1)} km';
  }
}

/// A single turn-by-turn maneuver along a route.
class RouteManeuver {
  const RouteManeuver({
    required this.type,
    required this.instruction,
    required this.distanceMeters,
    required this.latitude,
    required this.longitude,
    this.bearing,
  });

  /// Maneuver type: 'depart', 'turn_left', 'turn_right', 'slight_left',
  /// 'slight_right', 'uturn', 'continue', 'arrive', 'roundabout'.
  final String type;

  /// Human-readable instruction (e.g. "Turn right in 200 m").
  final String instruction;

  /// Distance from the previous maneuver to this one, in meters.
  final double distanceMeters;

  /// Location of the maneuver.
  final double latitude;
  final double longitude;

  /// Optional bearing in degrees (0-360) for the turn direction.
  final double? bearing;

  String get distanceLabel {
    if (distanceMeters < 1000) return '${distanceMeters.round()} m';
    return '${(distanceMeters / 1000).toStringAsFixed(1)} km';
  }
}

class RouteResult {
  const RouteResult({
    required this.distanceMeters,
    required this.durationSeconds,
    required this.geometry,
    required this.summary,
    this.isPreview = false,
    this.maneuvers = const [],
  });

  final double distanceMeters;
  final double durationSeconds;
  final List<(double lat, double lng)> geometry;
  final String summary;
  final bool isPreview;

  /// Turn-by-turn maneuvers along the route. Empty when no step data is
  /// available (e.g. preview mode or bus schedules).
  final List<RouteManeuver> maneuvers;

  String get distanceLabel {
    if (distanceMeters < 1000) return '${distanceMeters.round()} m';
    return '${(distanceMeters / 1000).toStringAsFixed(1)} km';
  }

  String get durationLabel {
    final minutes = (durationSeconds / 60).round();
    if (minutes < 60) return '$minutes min';
    return '${minutes ~/ 60} h ${minutes % 60} min';
  }

  /// Whether this route has step-by-step navigation data.
  bool get hasManeuvers => maneuvers.isNotEmpty;

  /// The first maneuver, if any.
  RouteManeuver? get firstManeuver => maneuvers.isNotEmpty ? maneuvers.first : null;
}

class TrafficIncident {
  const TrafficIncident({
    required this.title,
    required this.description,
    required this.latitude,
    required this.longitude,
    required this.magnitude,
  });

  final String title;
  final String description;
  final double latitude;
  final double longitude;
  final int magnitude;
}
