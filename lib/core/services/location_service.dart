import 'dart:async';

import 'package:geolocator/geolocator.dart';

class LocationFix {
  const LocationFix({
    required this.latitude,
    required this.longitude,
    this.accuracyMeters,
    this.heading,
    this.speedMps,
  });

  final double latitude;
  final double longitude;
  final double? accuracyMeters;
  final double? heading;
  final double? speedMps; // metres per second, from geolocator Position.speed

  static LocationFix fromPosition(Position position) => LocationFix(
        latitude: position.latitude,
        longitude: position.longitude,
        accuracyMeters: position.accuracy > 0 ? position.accuracy : null,
        heading: position.heading.isFinite ? position.heading : null,
        speedMps: position.speed.isFinite ? position.speed : null,
      );
}

class LocationUnavailableException implements Exception {
  const LocationUnavailableException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Real GPS via platform Geolocation (Android/iOS runtime permissions,
/// `navigator.geolocation` on web through geolocator_web).
abstract final class LocationService {
  static Future<bool> ensurePermission() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw const LocationUnavailableException(
        'Location services are off. Enable them to use Locate-me.',
      );
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      throw const LocationUnavailableException(
        'Location permission off — pan map to explore',
      );
    }
    return true;
  }

  static Future<LocationFix> currentPosition() async {
    await ensurePermission();
    final position = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: Duration(seconds: 20),
      ),
    );
    return LocationFix.fromPosition(position);
  }

  /// Continuous stream; subscription must be cancelled on dispose.
  static Stream<LocationFix> watchPosition() {
    return Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 5,
      ),
    ).map(LocationFix.fromPosition);
  }
}
