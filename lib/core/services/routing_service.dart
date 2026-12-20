import 'dart:convert';
import 'dart:math' as math;

import 'package:http/http.dart' as http;

import 'package:voyager/core/config/app_config.dart';
import 'package:voyager/core/models/models.dart';
import 'package:voyager/core/models/route_mode.dart';
import 'package:voyager/core/services/secret_store.dart';

class ProviderTestResult {
  const ProviderTestResult({required this.success, required this.message});

  final bool success;
  final String message;
}

class RoutingException implements Exception {
  const RoutingException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Backend abstraction so ORS (walk/car/bicycle) and TomTom (motorcycle) can
/// be swapped or extended without changing the UI.
abstract class RouteBackend {
  /// Whether this backend can serve the given mode.
  bool supports(RouteMode mode);

  /// Calculate a route. Returns null when the backend cannot serve this mode.
  Future<RouteResult?> route({
    required Place origin,
    required Place destination,
    required RouteMode mode,
    required bool accessibleRouting,
    required List<String> preferences,
  });
}

class RoutingService {
  RoutingService(this._secrets);

  final SecretStore _secrets;

  Future<String?> _key(String storeKey) async {
    final stored = await _secrets.read(storeKey);
    if (stored != null && stored.isNotEmpty) return stored;
    return null;
  }

  Future<String?> _orsKey() async {
    final stored = await _key(SecretStore.orsKey);
    if (stored != null && stored.isNotEmpty) return stored;
    if (AppConfig.orsApiKey.isNotEmpty) return AppConfig.orsApiKey;
    return null;
  }

  Future<bool> get hasOrsKey async {
    final key = await _orsKey();
    return key != null && key.isNotEmpty;
  }

  Future<bool> get hasTomTomKey async {
    final stored = await _key(SecretStore.tomtomKey);
    if (stored != null && stored.isNotEmpty) return true;
    if (AppConfig.tomtomApiKey.isNotEmpty) return true;
    return false;
  }

  /// The backends in preference order. OSRM (free, no key) handles walk /
  /// car / bicycle with road-following geometry. ORS handles walk / car /
  /// bicycle when a key is present. TomTom handles motorcycle (Bike).
  List<RouteBackend> _backends() => [
        OsrmBackend(),
        OrsBackend(this),
        TomTomBackend(this),
      ];

  /// Route between origin and destination using the selected mode.
  ///
  /// Falls back to ORS `driving-car` when Bike is chosen but no TomTom key is
  /// available (the route card labels this "Car fallback"). Falls back to a
  /// clearly-marked preview when no provider key is present at all.
  ///
  /// Bus has no road profile: it returns a schedule-only result (no fabricated
  /// polyline). Offline bus schedules are resolved by the bus schedule store
  /// (Milestone 2).
  Future<RouteResult> route({
    required Place origin,
    required Place destination,
    required RouteMode mode,
    required bool accessibleRouting,
    required List<String> preferences,
  }) async {
    if (mode.isBus) {
      return const RouteResult(
        distanceMeters: 0,
        durationSeconds: 0,
        geometry: [],
        summary: 'Bus schedules · offline schedules to your destination',
        isPreview: true,
      );
    }
    if (mode.isTrain) {
      // Extension-backed mode: RailRadar opens its native in-app screen and
      // has no road-routing profile of its own.
      return const RouteResult(
        distanceMeters: 0,
        durationSeconds: 0,
        geometry: [],
        summary: 'Train mode opens the RailRadar website in-app.',
        isPreview: true,
      );
    }

    // OSRM is tried first — it needs no API key and returns road-following
    // geometry. ORS/TomTom keys are only needed as fallbacks.
    for (final backend in _backends()) {
      if (!backend.supports(mode)) continue;
      try {
        final result = await backend.route(
          origin: origin,
          destination: destination,
          mode: mode,
          accessibleRouting: accessibleRouting,
          preferences: preferences,
        );
        if (result != null) return result;
      } on RoutingException {
        rethrow;
      } catch (_) {
        // Try the next backend.
      }
    }
    return _previewRoute(origin, destination, mode);
  }

  /// Build the ORS JSON options block from a route mode + preferences.
  static Map<String, dynamic>? orsOptions(
    RouteMode mode,
    bool accessibleRouting,
    List<String> preferences,
  ) {
    final avoid = <String>[];
    if (mode.orsAvoid != null) avoid.addAll(mode.orsAvoid!);
    if (accessibleRouting && mode.travelMode == TravelMode.walk) {
      if (preferences.contains('avoid_stairs')) avoid.add('steps');
      if (preferences.contains('avoid_hills')) avoid.add('steps');
    }
    final options = <String, dynamic>{};
    if (mode.orsWeightings != null && mode.orsWeightings!.isNotEmpty) {
      options['weightings'] = mode.orsWeightings!;
    }
    if (avoid.isNotEmpty) {
      options['avoid_features'] = avoid;
    }
    return options.isEmpty ? null : options;
  }

  Future<bool> get hasKey async => await hasOrsKey;

  Future<ProviderTestResult> testConnection() async {
    final key = await _orsKey();
    if (key == null) {
      return const ProviderTestResult(
        success: false,
        message: 'Add an ORS API key first.',
      );
    }
    try {
      final response = await http
          .post(
            Uri.parse(
                '${AppConfig.orsBaseUrl}/directions/foot-walking/geojson'),
            headers: {
              'Authorization': key,
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'coordinates': [
                [-0.1276, 51.5072],
                [-0.1240, 51.5117],
              ],
            }),
          )
          .timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) {
        return const ProviderTestResult(
          success: true,
          message: 'ORS connected. Accessible routing is ready.',
        );
      }
      return ProviderTestResult(
        success: false,
        message: _orsError(response),
      );
    } catch (_) {
      return const ProviderTestResult(
        success: false,
        message: 'Could not reach ORS. Check your connection and key.',
      );
    }
  }

  RouteResult _previewRoute(Place origin, Place destination, RouteMode mode) {
    final distance = _haversine(
      origin.latitude,
      origin.longitude,
      destination.latitude,
      destination.longitude,
    );
    // Mode-typical speeds for a rough ETA on the preview.
    double speedMps;
    switch (mode.travelMode) {
      case TravelMode.walk:
        speedMps = 1.35;
      case TravelMode.bus:
        // Bus has no road speed; nominal placeholder only (bus returns early
        // above, so this case is unreachable but required for exhaustiveness).
        speedMps = 4.2;
      case TravelMode.transit:
        // Transit (GTFS) has schedule-based timing; nominal placeholder.
        speedMps = 8.0;
      case TravelMode.train:
        // Train mode is extension-backed and opens in-app; nominal placeholder.
        speedMps = 15.0;
      case TravelMode.bicycle:
        speedMps = 4.2;
      case TravelMode.bike:
        speedMps = 11.0;
      case TravelMode.car:
        speedMps = 8.3;
    }
    return RouteResult(
      distanceMeters: distance,
      durationSeconds: distance / speedMps,
      geometry: [
        (origin.latitude, origin.longitude),
        (
          (origin.latitude + destination.latitude) / 2 + 0.0012,
          (origin.longitude + destination.longitude) / 2 - 0.0010,
        ),
        (destination.latitude, destination.longitude),
      ],
      summary: '${mode.displayLabel} preview · add a routing key for live directions',
      isPreview: true,
    );
  }

  double _haversine(double lat1, double lon1, double lat2, double lon2) {
    const earth = 6371000.0;
    final dLat = _rad(lat2 - lat1);
    final dLon = _rad(lon2 - lon1);
    final a = math.pow(math.sin(dLat / 2), 2) +
        math.cos(_rad(lat1)) *
            math.cos(_rad(lat2)) *
            math.pow(math.sin(dLon / 2), 2);
    return earth * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
  }

  double _rad(double degrees) => degrees * math.pi / 180;

  String _orsError(http.Response response) {
    try {
      final payload = jsonDecode(response.body);
      if (payload is Map && payload['error'] != null) {
        final error = payload['error'];
        if (error is Map && error['message'] != null) {
          return error['message'].toString();
        }
        return error.toString();
      }
    } catch (_) {
      // Use the generic message below.
    }
    if (response.statusCode == 401 || response.statusCode == 403) {
      return 'The ORS key was rejected. Check it in Settings.';
    }
    if (response.statusCode == 429) {
      return 'The ORS key has reached its rate limit.';
    }
    return 'ORS returned ${response.statusCode}. Please try again.';
  }
}

/// OpenRouteService backend: walk (all sub-modes), car, bicycle, wheelchair.
class OrsBackend implements RouteBackend {
  OrsBackend(this._service);

  final RoutingService _service;

  @override
  bool supports(RouteMode mode) =>
      mode.orsProfile != null && mode.tomTomTravelMode == null;

  @override
  Future<RouteResult?> route({
    required Place origin,
    required Place destination,
    required RouteMode mode,
    required bool accessibleRouting,
    required List<String> preferences,
  }) async {
    final key = await _service._orsKey();
    if (key == null) return null;

    final body = <String, dynamic>{
      'coordinates': [
        [origin.longitude, origin.latitude],
        [destination.longitude, destination.latitude],
      ],
      'instructions': true,
      'language': 'en',
    };

    final options = RoutingService.orsOptions(
      mode,
      accessibleRouting,
      preferences,
    );
    if (options != null) {
      body['options'] = options;
    }

    final response = await http
        .post(
          Uri.parse(
              '${AppConfig.orsBaseUrl}/directions/${mode.orsProfile}/geojson'),
          headers: {
            'Authorization': key,
            'Content-Type': 'application/json',
            'Accept': 'application/json, application/geo+json',
          },
          body: jsonEncode(body),
        )
        .timeout(const Duration(seconds: 18));

    if (response.statusCode != 200) {
      throw RoutingException(_service._orsError(response));
    }

    final payload = jsonDecode(response.body) as Map<String, dynamic>;
    final features = payload['features'] as List?;
    if (features == null || features.isEmpty) {
      throw const RoutingException('No route was returned for these points.');
    }
    final feature = features.first as Map<String, dynamic>;
    final geometry = feature['geometry'] as Map<String, dynamic>?;
    final coordinates = geometry?['coordinates'] as List?;
    final summary = (feature['properties'] as Map?)?['summary'] as Map?;

    final points = <(double, double)>[];
    if (coordinates != null) {
      for (final pair in coordinates) {
        if (pair is List && pair.length >= 2) {
          points.add(((pair[1] as num).toDouble(), (pair[0] as num).toDouble()));
        }
      }
    }

    // Parse step-by-step maneuvers from ORS instructions.
    final maneuvers = <RouteManeuver>[];
    final properties = feature['properties'] as Map?;
    final segments = properties?['segments'] as List?;
    if (segments != null && segments.isNotEmpty) {
      final firstSegment = segments.first as Map?;
      final steps = firstSegment?['steps'] as List?;
      if (steps != null) {
        for (final step in steps) {
          if (step is! Map) continue;
          final wp = step['way_points'] as List?;
          final wpEnd = (wp?[1] as num?)?.toInt() ?? points.length - 1;
          final maneuverType = _orsStepType(
            step['type'] as String?,
            bearing: (step['heading'] as num?)?.toDouble(),
          );
          maneuvers.add(RouteManeuver(
            type: maneuverType,
            instruction: step['instruction'] as String? ?? '',
            distanceMeters: (step['distance'] as num?)?.toDouble() ?? 0,
            latitude: points.length > wpEnd ? points[wpEnd].$1 : 0,
            longitude: points.length > wpEnd ? points[wpEnd].$2 : 0,
            bearing: (step['heading'] as num?)?.toDouble(),
          ));
        }
      }
    }

    return RouteResult(
      distanceMeters: (summary?['distance'] as num?)?.toDouble() ?? 0,
      durationSeconds: (summary?['duration'] as num?)?.toDouble() ?? 0,
      geometry: points,
      summary: 'Route via ORS',
      maneuvers: maneuvers,
    );
  }
}

/// TomTom backend: motorcycle (Bike) routing.
///
/// TomTom Routing API:
///   POST /routing/1/calculateRoute/{lat},{lon}:{lat},{lon}/json
///   ?key=...&travelMode=motorcycle&routeType=fastest&traffic=true
///
/// Response:
///   routes[0].summary.lengthInMeters, travelTimeInSeconds,
///   legs[0].points[].{latitude, longitude}
class TomTomBackend implements RouteBackend {
  TomTomBackend(this._service);

  final RoutingService _service;

  Future<String?> _key() async {
    final stored = await _service._key(SecretStore.tomtomKey);
    if (stored != null && stored.isNotEmpty) return stored;
    if (AppConfig.tomtomApiKey.isNotEmpty) return AppConfig.tomtomApiKey;
    return null;
  }

  @override
  bool supports(RouteMode mode) => mode.tomTomTravelMode != null;

  @override
  Future<RouteResult?> route({
    required Place origin,
    required Place destination,
    required RouteMode mode,
    required bool accessibleRouting,
    required List<String> preferences,
  }) async {
    final key = await _key();
    if (key == null) return null;

    final uri = Uri.parse(
        '${AppConfig.tomtomBaseUrl}/routing/1/calculateRoute/'
        '${origin.latitude},${origin.longitude}:'
        '${destination.latitude},${destination.longitude}/json')
        .replace(queryParameters: {
      'key': key,
      'travelMode': mode.tomTomTravelMode!,
      'routeType': 'fastest',
      'traffic': 'true',
      'language': 'en-GB',
    });

    final response = await http
        .get(uri)
        .timeout(const Duration(seconds: 18));

    if (response.statusCode != 200) {
      throw RoutingException(_tomTomError(response));
    }

    final payload = jsonDecode(response.body) as Map<String, dynamic>;
    final routes = payload['routes'] as List?;
    if (routes == null || routes.isEmpty) {
      throw const RoutingException('No route was returned for these points.');
    }
    final route = routes.first as Map<String, dynamic>;
    final summary = route['summary'] as Map?;
    final legs = route['legs'] as List?;
    final points = <(double, double)>[];
    if (legs != null) {
      for (final leg in legs) {
        final legPoints = leg['points'] as List?;
        if (legPoints != null) {
          for (final pt in legPoints) {
            if (pt is Map) {
              points.add(
                ((pt['latitude'] as num).toDouble(),
                (pt['longitude'] as num).toDouble()),
              );
            }
          }
        }
      }
    }

    return RouteResult(
      distanceMeters: (summary?['lengthInMeters'] as num?)?.toDouble() ?? 0,
      durationSeconds: (summary?['travelTimeInSeconds'] as num?)?.toDouble() ?? 0,
      geometry: points,
      summary: 'Motorcycle route via TomTom',
    );
  }

  String _tomTomError(http.Response response) {
    try {
      final payload = jsonDecode(response.body);
      if (payload is Map) {
        final formatted = payload['formattedResponse'] as Map?;
        if (formatted != null && formatted['error'] != null) {
          return formatted['error'].toString();
        }
      }
    } catch (_) {
      // Use generic below.
    }
    if (response.statusCode == 401 || response.statusCode == 403) {
      return 'The TomTom key was rejected. Check it in Settings.';
    }
    return 'TomTom returned ${response.statusCode}. Please try again.';
  }
}

/// Maps ORS step types to our maneuver types.
///
/// ORS `type` values include: `depart`, `arrive`, `turn`, `roundabout`,
/// `continue`, `slight_left`, `slight_right`, `uturn`, `merge`, `fork`.
/// The generic `turn` type carries no direction; infer from `heading`
/// when available, otherwise default to `continue`.
String _orsStepType(String? type, {double? bearing}) {
  switch (type) {
    case 'depart':
      return 'depart';
    case 'arrive':
      return 'arrive';
    case 'roundabout':
      return 'roundabout';
    case 'continue':
      return 'continue';
    case 'slight_left':
      return 'slight_left';
    case 'slight_right':
      return 'slight_right';
    case 'uturn':
      return 'uturn';
    case 'merge':
      return 'continue';
    case 'fork':
      return 'continue';
    case 'turn':
      // Generic turn: infer direction from bearing when available.
      if (bearing != null) {
        var b = bearing % 360;
        if (b < 0) b += 360;
        if (b > 330 || b < 30) return 'continue';
        if (b > 30 && b < 90) return 'slight_right';
        if (b >= 90 && b <= 150) return 'turn_right';
        if (b > 150 && b < 210) return 'uturn';
        if (b >= 210 && b <= 270) return 'turn_left';
        if (b > 270 && b < 330) return 'slight_left';
      }
      return 'continue';
    default:
      return 'continue';
  }
}

/// Open Source Routing Machine (OSRM) backend: free, no API key required.
/// Returns road-following geometry for car, foot, bicycle, and bike profiles.
///
/// Public demo server: https://router.project-osrm.org
/// Rate limit: reasonable usage only (not for production at scale).
class OsrmBackend implements RouteBackend {
  static const _baseUrl = 'https://router.project-osrm.org';

  /// Maps our [RouteMode] to an OSRM profile. Returns null when the mode
  /// isn't supported by OSRM (e.g. bus, transit, train).
  static String? _osrmProfile(RouteMode mode) {
    switch (mode.travelMode) {
      case TravelMode.car:
        return 'driving';
      case TravelMode.walk:
        return 'walking';
      case TravelMode.bicycle:
        return 'cycling';
      case TravelMode.bus:
      case TravelMode.transit:
      case TravelMode.train:
      case TravelMode.bike: // motorcycle — OSRM has no motorcycle profile; falls to TomTom
        return null;
    }
  }

  @override
  bool supports(RouteMode mode) => _osrmProfile(mode) != null;

  @override
  Future<RouteResult?> route({
    required Place origin,
    required Place destination,
    required RouteMode mode,
    required bool accessibleRouting,
    required List<String> preferences,
  }) async {
    final profile = _osrmProfile(mode);
    if (profile == null) return null;

    final uri = Uri.parse(
      '$_baseUrl/route/v1/$profile/'
      '${origin.longitude},${origin.latitude};'
      '${destination.longitude},${destination.latitude}',
    ).replace(queryParameters: {
      'overview': 'full',
      'geometries': 'geojson',
      'steps': 'true',
      'annotations': 'false',
    });

    final response = await http
        .get(uri)
        .timeout(const Duration(seconds: 18));

    if (response.statusCode != 200) {
      throw RoutingException('OSRM returned ${response.statusCode}.');
    }

    final payload = jsonDecode(response.body) as Map<String, dynamic>;
    final routes = payload['routes'] as List?;
    if (routes == null || routes.isEmpty) {
      throw const RoutingException('No route was returned for these points.');
    }
    final route = routes.first as Map<String, dynamic>;
    final geometry = route['geometry'] as Map<String, dynamic>?;
    final coordinates = geometry?['coordinates'] as List?;

    final points = <(double, double)>[];
    if (coordinates != null) {
      for (final pair in coordinates) {
        if (pair is List && pair.length >= 2) {
          points.add(((pair[1] as num).toDouble(), (pair[0] as num).toDouble()));
        }
      }
    }

    // Parse step-by-step maneuvers from OSRM legs.
    final maneuvers = <RouteManeuver>[];
    final legs = route['legs'] as List?;
    if (legs != null && legs.isNotEmpty) {
      final firstLeg = legs.first as Map?;
      final steps = firstLeg?['steps'] as List?;
      if (steps != null) {
        for (final step in steps) {
          if (step is! Map) continue;
          final maneuver = step['maneuver'] as Map?;
          if (maneuver == null) continue;
          final type = maneuver['type'] as String?;
          final modifier = maneuver['modifier'] as String?;
          final instruction = maneuver['instruction'] as String? ?? '';
          final bearing = (maneuver['bearing_after'] as num?)?.toDouble();
          maneuvers.add(RouteManeuver(
            type: _osrmStepType(type, modifier: modifier, bearing: bearing),
            instruction: instruction,
            distanceMeters: (step['distance'] as num?)?.toDouble() ?? 0,
            latitude: points.isNotEmpty ? points.first.$1 : 0,
            longitude: points.isNotEmpty ? points.first.$2 : 0,
            bearing: bearing,
          ));
        }
      }
    }

    return RouteResult(
      distanceMeters: (route['distance'] as num?)?.toDouble() ?? 0,
      durationSeconds: (route['duration'] as num?)?.toDouble() ?? 0,
      geometry: points,
      summary: 'Road route via OSRM',
      maneuvers: maneuvers,
    );
  }

  String _osrmStepType(String? type, {String? modifier, double? bearing}) {
    switch (type) {
      case 'depart':
        return 'depart';
      case 'arrive':
        return 'arrive';
      case 'roundabout':
        return 'roundabout';
      case 'continue':
        return 'continue';
      case 'turn':
        // Infer direction from modifier or bearing.
        switch (modifier) {
          case 'left':
            return 'turn_left';
          case 'right':
            return 'turn_right';
          case 'slight left':
            return 'slight_left';
          case 'slight right':
            return 'slight_right';
          case 'uturn':
            return 'uturn';
          case 'straight':
          case null:
            break;
        }
        if (bearing != null) {
          var b = bearing % 360;
          if (b < 0) b += 360;
          if (b > 330 || b < 30) return 'continue';
          if (b > 30 && b < 90) return 'slight_right';
          if (b >= 90 && b <= 150) return 'turn_right';
          if (b > 150 && b < 210) return 'uturn';
          if (b >= 210 && b <= 270) return 'turn_left';
          if (b > 270 && b < 330) return 'slight_left';
        }
        return 'continue';
      case 'merge':
      case 'fork':
      case 'name':
      case 'notification':
        return 'continue';
      default:
        return 'continue';
    }
  }
}
