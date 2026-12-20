import 'dart:convert';

import 'package:http/http.dart' as http;

import 'package:voyager/core/config/app_config.dart';
import 'package:voyager/core/models/models.dart';
import 'package:voyager/core/services/routing_service.dart';
import 'package:voyager/core/services/secret_store.dart';

/// TomTom traffic provider. The UI talks to this adapter only, so another
/// provider can be added later without changing the map layout.
class TomTomTrafficService {
  TomTomTrafficService(this._secrets);

  final SecretStore _secrets;

  String get providerName => 'TomTom';

  Future<String?> _key() async {
    final stored = await _secrets.read(SecretStore.tomtomKey);
    if (stored != null && stored.isNotEmpty) return stored;
    if (AppConfig.tomtomApiKey.isNotEmpty) return AppConfig.tomtomApiKey;
    return null;
  }

  Future<bool> get hasKey async {
    final key = await _key();
    return key != null && key.isNotEmpty;
  }

  Future<String?> apiKey() => _key();

  Future<ProviderTestResult> testConnection() async {
    final key = await _key();
    if (key == null) {
      return const ProviderTestResult(
        success: false,
        message: 'Add a TomTom API key first.',
      );
    }
    try {
      final uri = Uri.parse(
        '${AppConfig.tomtomBaseUrl}/traffic/services/4/flowSegmentData/absolute/10/json',
      ).replace(queryParameters: {
        'point': '51.5072,-0.1276',
        'unit': 'KMPH',
        'key': key,
      });
      final response =
          await http.get(uri).timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) {
        return const ProviderTestResult(
          success: true,
          message: 'TomTom connected. Live traffic is ready.',
        );
      }
      if (response.statusCode == 401 || response.statusCode == 403) {
        return const ProviderTestResult(
          success: false,
          message: 'TomTom rejected this key.',
        );
      }
      return ProviderTestResult(
        success: false,
        message: 'TomTom returned ${response.statusCode}.',
      );
    } catch (_) {
      return const ProviderTestResult(
        success: false,
        message: 'Could not reach TomTom. Check your connection and key.',
      );
    }
  }

  Future<List<TrafficIncident>> fetchIncidents({
    double south = 51.45,
    double west = -0.22,
    double north = 51.56,
    double east = -0.03,
  }) async {
    final key = await _key();
    if (key == null) return const [];
    try {
      final uri = Uri.parse(
        '${AppConfig.tomtomBaseUrl}/traffic/services/5/incidentDetails',
      ).replace(queryParameters: {
        'bbox': '$west,$south,$east,$north',
        'key': key,
        'language': 'en-GB',
      });
      final response =
          await http.get(uri).timeout(const Duration(seconds: 15));
      if (response.statusCode != 200) return const [];
      final payload = jsonDecode(response.body);
      final incidents = payload is Map ? payload['incidents'] : null;
      if (incidents is! List) return const [];
      final results = <TrafficIncident>[];
      for (final item in incidents) {
        if (item is! Map) continue;
        final properties = item['properties'];
        final geometry = item['geometry'];
        if (properties is! Map || geometry is! Map) continue;
        final coordinates = geometry['coordinates'];
        double? lat;
        double? lng;
        if (coordinates is List && coordinates.length >= 2) {
          if (coordinates.first is num) {
            lng = (coordinates[0] as num).toDouble();
            lat = (coordinates[1] as num).toDouble();
          } else if (coordinates.first is List) {
            final first = coordinates.first as List;
            if (first.length >= 2) {
              lng = (first[0] as num).toDouble();
              lat = (first[1] as num).toDouble();
            }
          }
        }
        if (lat == null || lng == null) continue;
        final events = properties['events'];
        String description = 'Traffic incident';
        if (events is List && events.isNotEmpty && events.first is Map) {
          description =
              (events.first as Map)['description']?.toString() ?? description;
        }
        results.add(TrafficIncident(
          title: properties['iconCategory']?.toString() ?? 'Incident',
          description: description,
          latitude: lat,
          longitude: lng,
          magnitude: (properties['magnitudeOfDelay'] as num?)?.toInt() ?? 0,
        ));
      }
      return results;
    } catch (_) {
      return const [];
    }
  }
}
