import 'package:material_ui/material_ui.dart';

/// A navigation mode + optional sub-mode, persisted as a single string id.
///
/// Each mode maps to an OpenRouteService profile (+ routing preference) or,
/// for Bike, to a TomTom `motorcycle` request. Bus has no road profile: it
/// resolves to offline schedules (Milestone 2) and never fabricates a polyline.
/// ORS has no shade or street-lighting attributes, so the Noon / Evening /
/// Safety walking sub-modes are approximated with ORS `green` (tree corridors
/// / parks) and `quiet` (isolated paths) weightings — see [orsOptions]. A
/// custom OSM `covered=yes` / `lit=yes` weighting can be plugged into that
/// method when real shade/lighting data is available.
class RouteMode {
  const RouteMode._({
    required this.id,
    required this.label,
    required this.description,
    required this.icon,
    required this.travelMode,
    this.subMode,
    this.orsProfile,
    this.orsPreference,
    this.orsWeightings,
    this.orsAvoid,
    this.tomTomTravelMode,
  });

  /// Persisted id, e.g. `walk_noon`, `bike`, `bicycle_rapid`.
  final String id;
  final String label;
  final String description;
  final IconData icon;

  /// Broad travel family used for the route card label and preview speeds.
  final TravelMode travelMode;

  /// Optional sub-mode shown underneath the mode (e.g. "Noon" under Walk).
  final String? subMode;

  /// OpenRouteService profile, when routed via ORS.
  final String? orsProfile;
  /// ORS `preference` parameter.
  final String? orsPreference;
  /// ORS per-feature weightings (green, quiet, ...), keys map to ORS
  /// `weightings` feature names.
  final Map<String, double>? orsWeightings;
  /// ORS `avoid_features` list.
  final List<String>? orsAvoid;
  /// TomTom `travelMode` parameter, when routed via TomTom.
  final String? tomTomTravelMode;

  /// All defined modes, ordered for display (walk group first).
  static const List<RouteMode> all = [
    // ---- Walk ----
    RouteMode._(
      id: 'walk_casual',
      label: 'Walk',
      subMode: 'Casual',
      description: 'Relaxed pace, scenic and pleasant paths',
      icon: Icons.directions_walk_rounded,
      travelMode: TravelMode.walk,
      orsProfile: 'foot-walking',
      orsPreference: 'recommended',
      orsWeightings: {'green': 0.6, 'quiet': 0.5},
      orsAvoid: ['highways'],
    ),
    RouteMode._(
      id: 'walk_office',
      label: 'Walk',
      subMode: 'Office',
      description: 'Direct, efficient walking route',
      icon: Icons.directions_walk_rounded,
      travelMode: TravelMode.walk,
      orsProfile: 'foot-walking',
      orsPreference: 'fastest',
    ),
    RouteMode._(
      id: 'walk_exercise',
      label: 'Walk',
      subMode: 'Exercise',
      description: 'Longer, park-lined route for a workout',
      icon: Icons.directions_walk_rounded,
      travelMode: TravelMode.walk,
      orsProfile: 'foot-walking',
      orsPreference: 'recommended',
      orsWeightings: {'green': 0.7, 'quiet': 0.4},
      orsAvoid: ['highways'],
    ),
    RouteMode._(
      id: 'walk_noon',
      label: 'Walk',
      subMode: 'Noon',
      description: 'Prioritise shaded or covered paths where available',
      icon: Icons.directions_walk_rounded,
      travelMode: TravelMode.walk,
      orsProfile: 'foot-walking',
      orsPreference: 'recommended',
      orsWeightings: {'green': 0.9, 'quiet': 0.3},
      orsAvoid: ['steps'],
      // NOTE: ORS has no shade data. High `green` weights tree-lined corridors
      // and parks as a proxy. Plug real OSM `covered=yes` weighting here.
    ),
    RouteMode._(
      id: 'walk_evening',
      label: 'Walk',
      subMode: 'Evening',
      description: 'Well-lit, active streets',
      icon: Icons.directions_walk_rounded,
      travelMode: TravelMode.walk,
      orsProfile: 'foot-walking',
      orsPreference: 'fastest',
      orsWeightings: {'quiet': 0.1, 'green': 0.2},
      // NOTE: ORS has no street-lighting data. Low `quiet` + modest `green`
      // keeps to busy, active streets as a proxy. Plug real OSM `lit=yes`
      // weighting here.
    ),
    RouteMode._(
      id: 'walk_safety',
      label: 'Walk',
      subMode: 'Safety',
      description: 'Well-lit, populated, safer main roads',
      icon: Icons.directions_walk_rounded,
      travelMode: TravelMode.walk,
      orsProfile: 'foot-walking',
      orsPreference: 'recommended',
      orsWeightings: {'quiet': 0.0, 'green': 0.1},
      orsAvoid: ['highways'],
      // NOTE: ORS has no safety/crime data. Avoids highways and deprioritises
      // isolated paths as a proxy. Plug real OSM lighting/crowd data here.
    ),
    // ---- Car / Driving ----
    RouteMode._(
      id: 'car_normal',
      label: 'Car',
      subMode: 'Normal',
      description: 'Standard driving route',
      icon: Icons.directions_car_rounded,
      travelMode: TravelMode.car,
      orsProfile: 'driving-car',
      orsPreference: 'fastest',
    ),
    RouteMode._(
      id: 'car_fast',
      label: 'Car',
      subMode: 'Fast',
      description:
          'Quickest driving route (traffic-aware ETA when a TomTom key is set)',
      icon: Icons.directions_car_rounded,
      travelMode: TravelMode.car,
      orsProfile: 'driving-car',
      orsPreference: 'fastest',
    ),
    RouteMode._(
      id: 'car_emergency',
      label: 'Car',
      subMode: 'Emergency',
      description: 'Fastest driving route — guidance only',
      icon: Icons.directions_car_rounded,
      travelMode: TravelMode.car,
      orsProfile: 'driving-car',
      orsPreference: 'fastest',
    ),
    // ---- Bike (motorcycle) ----
    RouteMode._(
      id: 'bike',
      label: 'Bike',
      description: 'Motorcycle / motorbike route',
      icon: Icons.motorcycle_rounded,
      travelMode: TravelMode.bike,
      tomTomTravelMode: 'motorcycle',
      // NOTE: ORS has no motorcycle profile. TomTom `travelMode=motorcycle`
      // is used when a TomTom key is configured; falls back to ORS
      // `driving-car` otherwise (shown as a "Car fallback" pill).
    ),
    // ---- Bicycle ----
    RouteMode._(
      id: 'bicycle_casual',
      label: 'Bicycle',
      subMode: 'Casual',
      description: 'Safer, relaxed, bike-friendly paths',
      icon: Icons.directions_bike_rounded,
      travelMode: TravelMode.bicycle,
      orsProfile: 'cycling-regular',
      orsPreference: 'recommended',
      orsWeightings: {'green': 0.7, 'quiet': 0.5},
      orsAvoid: ['steps'],
    ),
    RouteMode._(
      id: 'bicycle_competition',
      label: 'Bicycle',
      subMode: 'Competition',
      description: 'Fastest, most direct cycling route',
      icon: Icons.directions_bike_rounded,
      travelMode: TravelMode.bicycle,
      orsProfile: 'cycling-regular',
      orsPreference: 'fastest',
    ),
    // ---- Bus ----
    RouteMode._(
      id: 'bus',
      label: 'Bus',
      description:
          'Bus schedules to your destination (no road polyline yet)',
      icon: Icons.directions_bus_rounded,
      travelMode: TravelMode.bus,
    ),
    // ---- Transit (city GTFS) ----
    RouteMode._(
      id: 'transit',
      label: 'Transit',
      description:
          'City bus routes and stop departures from GTFS data',
      icon: Icons.directions_transit_rounded,
      travelMode: TravelMode.transit,
    ),
  ];

  /// Extension-backed mode shown in place of the default Bus mode when the
  /// Reclaim Buses extension is installed.
  static const reclaimBuses = RouteMode._(
    id: 'bus',
    label: 'Bus',
    description: 'Reclaim Buses routes, stops and departures (in-app extension)',
    icon: Icons.directions_bus_rounded,
    travelMode: TravelMode.bus,
  );

  /// Extension-backed mode shown when RailRadar is installed.
  static const train = RouteMode._(
    id: 'train',
    label: 'Train',
    description: 'RailRadar trains, stations and schedules (in-app extension)',
    icon: Icons.train_rounded,
    travelMode: TravelMode.train,
  );

  /// Look up a mode by its persisted id.
  static RouteMode fromId(String id) {
    if (id == train.id) return train;
    return all.firstWhere(
      (m) => m.id == id,
      orElse: () => all.first,
    );
  }

  /// The default mode (Walk · Casual).
  static RouteMode get defaultMode => all.firstWhere(
        (m) => m.id == 'walk_casual',
        orElse: () => all.first,
      );

  /// Whether this mode needs a TomTom key (Bike only today).
  bool get needsTomTom => tomTomTravelMode != null;

  /// Bus mode: no road polyline; schedules come from the offline bus store.
  bool get isBus => travelMode == TravelMode.bus;

  /// Train mode (extension-backed RailRadar screen).
  bool get isTrain => travelMode == TravelMode.train;

  /// Emergency driving: guidance only, never overrides traffic rules/signals.
  bool get isEmergency => subMode == 'Emergency';

  /// Display string: "Walk · Noon" or just "Car".
  String get displayLabel {
    if (subMode != null && subMode!.isNotEmpty) return '$label · $subMode';
    return label;
  }
}

/// Broad travel family, used for preview speeds and the route card label.
enum TravelMode { walk, bus, transit, train, car, bike, bicycle }
