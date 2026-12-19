import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';

import 'package:voyager/core/services/ar_sensor_controller.dart';

void main() {
  group('ARSensorController bearing math', () {
    test('bearing computes initial forward azimuth', () {
      // London -> Paris is roughly 148 degrees.
      final b = ARSensorController.bearing(51.5074, -0.1278, 48.8566, 2.3522);
      expect(b, greaterThan(140));
      expect(b, lessThan(155));
    });

    test('targetRelative normalizes into (-180, 180]', () {
      // Straight ahead: device heading == target bearing.
      expect(ARSensorController.targetRelative(90, 90), 0);

      // Target 90 degrees to the right.
      expect(ARSensorController.targetRelative(0, 90), 90);

      // Target 90 degrees to the left.
      expect(ARSensorController.targetRelative(90, 0), -90);

      // Wrap through 0/360 seam: device 350, target 10 -> +20.
      expect(ARSensorController.targetRelative(350, 10), 20);

      // Wrap through 0/360 seam: device 10, target 350 -> -20.
      expect(ARSensorController.targetRelative(10, 350), -20);

      // Directly behind (returns -180, equivalent to 180).
      expect(ARSensorController.targetRelative(0, 180), -180);
    });
  });

  group('haversineMeters', () {
    test('returns 0 for identical points', () {
      expect(haversineMeters(51.5074, -0.1278, 51.5074, -0.1278), 0);
    });

    test('returns positive distance for distinct points', () {
      final d = haversineMeters(51.5074, -0.1278, 48.8566, 2.3522);
      expect(d, greaterThan(300000)); // ~344 km London->Paris
      expect(d, lessThan(400000));
    });
  });

  Position pos() => Position(
        latitude: 51.5074,
        longitude: -0.1278,
        timestamp: DateTime.now(),
        accuracy: 5,
        altitude: 0,
        heading: 0,
        speed: 0,
        speedAccuracy: 0,
        altitudeAccuracy: 0,
        headingAccuracy: 0,
      );

  group('ARFix derived properties', () {
    final fix = ARFix(
      timestamp: DateTime.now(),
      position: pos(),
      deviceHeading: 0,
      smoothedHeading: 0,
      targetBearing: 0,
      relativeAngle: 0,
      distanceMeters: 5,
      hasRoute: true,
      waypoint: null,
    );

    test('arrived is true within 12 m', () {
      expect(fix.arrived, isTrue);
    });

    test('arrived is false beyond 12 m', () {
      final far = ARFix(
        timestamp: fix.timestamp,
        position: fix.position,
        deviceHeading: fix.deviceHeading,
        smoothedHeading: fix.smoothedHeading,
        targetBearing: fix.targetBearing,
        relativeAngle: fix.relativeAngle,
        distanceMeters: 50,
        hasRoute: fix.hasRoute,
        waypoint: fix.waypoint,
      );
      expect(far.arrived, isFalse);
    });

    test('isBehind is true when |relativeAngle| > 60', () {
      final behind = ARFix(
        timestamp: fix.timestamp,
        position: fix.position,
        deviceHeading: fix.deviceHeading,
        smoothedHeading: fix.smoothedHeading,
        targetBearing: fix.targetBearing,
        relativeAngle: 100,
        distanceMeters: fix.distanceMeters,
        hasRoute: fix.hasRoute,
        waypoint: fix.waypoint,
      );
      expect(behind.isBehind, isTrue);

      final ahead = ARFix(
        timestamp: fix.timestamp,
        position: fix.position,
        deviceHeading: fix.deviceHeading,
        smoothedHeading: fix.smoothedHeading,
        targetBearing: fix.targetBearing,
        relativeAngle: 30,
        distanceMeters: fix.distanceMeters,
        hasRoute: fix.hasRoute,
        waypoint: fix.waypoint,
      );
      expect(ahead.isBehind, isFalse);
    });
  });
}

