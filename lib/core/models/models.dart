enum TravelProfile { walk, wheelchair, cycle, drive }

class Place {
  const Place({
    required this.name,
    required this.subtitle,
    required this.category,
    required this.latitude,
    required this.longitude,
    this.accessibility = const [],
  });

  final String name;
  final String subtitle;
  final String category;
  final double latitude;
  final double longitude;
  final List<String> accessibility;
}

class RouteResult {
  const RouteResult({
    required this.distanceMeters,
    required this.durationSeconds,
    required this.geometry,
    required this.summary,
    this.isPreview = false,
  });

  final double distanceMeters;
  final double durationSeconds;
  final List<(double lat, double lng)> geometry;
  final String summary;
  final bool isPreview;

  String get distanceLabel {
    if (distanceMeters < 1000) return '${distanceMeters.round()} m';
    return '${(distanceMeters / 1000).toStringAsFixed(1)} km';
  }

  String get durationLabel {
    final minutes = (durationSeconds / 60).round();
    if (minutes < 60) return '$minutes min';
    return '${minutes ~/ 60} h ${minutes % 60} min';
  }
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
