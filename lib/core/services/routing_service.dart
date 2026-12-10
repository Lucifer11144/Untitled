import 'dart:convert';
import 'dart:math' as math;

import 'package:http/http.dart' as http;

import '../config/app_config.dart';
import '../models/models.dart';
import 'secret_store.dart';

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

class RoutingService {
  RoutingService(this._secrets);

  final SecretStore _secrets;

  Future<String?> _key() async {
    final stored = await _secrets.read(SecretStore.orsKey);
    if (stored != null && stored.isNotEmpty) return stored;
    if (AppConfig.orsApiKey.isNotEmpty) return AppConfig.orsApiKey;
    return null;
  }

  Future<bool> get hasKey async {
    final key = await _key();
    return key != null && key.isNotEmpty;
  }

  Future<RouteResult> route({
    required Place origin,
    required Place destination,
    required TravelProfile profile,
    required bool accessibleRouting,
    required List<String> preferences,
  }) async {
    final key = await _key();
    if (key == null) {
      return _previewRoute(origin, destination);
    }

    final orsProfile = switch (profile) {
      TravelProfile.wheelchair => 'wheelchair',
      TravelProfile.walk => 'foot-walking',
      TravelProfile.cycle => 'cycling-regular',
      TravelProfile.drive => 'driving-car',
    };

    final body = <String, dynamic>{
      'coordinates': [
        [origin.longitude, origin.latitude],
        [destination.longitude, destination.latitude],
      ],
      'instructions': false,
      'language': 'en',
    };

    if (profile == TravelProfile.walk || profile == TravelProfile.wheelchair) {
      final avoid = <String>[];
      if (preferences.contains('avoid_stairs')) avoid.add('steps');
      if (preferences.contains('avoid_hills')) {
        // ORS exposes slope limits through the wheelchair profile. The
        // foot-walking profile does not expose a direct "avoid hills" switch.
      }
      if (avoid.isNotEmpty) {
        body['options'] = {
          'avoid_features': avoid,
        };
      }
    }

    final response = await http
        .post(
          Uri.parse(
              '${AppConfig.orsBaseUrl}/directions/$orsProfile/geojson'),
          headers: {
            'Authorization': key,
            'Content-Type': 'application/json',
            'Accept': 'application/json, application/geo+json',
          },
          body: jsonEncode(body),
        )
        .timeout(const Duration(seconds: 18));

    if (response.statusCode != 200) {
      throw RoutingException(_orsError(response));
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

    return RouteResult(
      distanceMeters: (summary?['distance'] as num?)?.toDouble() ?? 0,
      durationSeconds: (summary?['duration'] as num?)?.toDouble() ?? 0,
      geometry: points,
      summary: accessibleRouting && profile == TravelProfile.wheelchair
          ? 'Step-free route via ORS wheelchair profile'
          : 'Route via ORS',
    );
  }

  RouteResult _previewRoute(Place origin, Place destination) {
    final distance = _haversine(
      origin.latitude,
      origin.longitude,
      destination.latitude,
      destination.longitude,
    );
    return RouteResult(
      distanceMeters: distance,
      durationSeconds: distance / 1.35,
      geometry: [
        (origin.latitude, origin.longitude),
        (
          (origin.latitude + destination.latitude) / 2 + 0.0012,
          (origin.longitude + destination.longitude) / 2 - 0.0010,
        ),
        (destination.latitude, destination.longitude),
      ],
      summary: 'Preview route · add an ORS key for accessible directions',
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

  Future<ProviderTestResult> testConnection() async {
    final key = await _key();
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
}


