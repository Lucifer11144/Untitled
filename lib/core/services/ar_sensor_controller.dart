import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:sensors_plus/sensors_plus.dart';

import 'package:voyager/core/models/models.dart';

/// The most recent bearing fix produced by the sensor fusion pipeline.
class ARFix {
  const ARFix({
    required this.timestamp,
    required this.position,
    required this.deviceHeading, // raw compass heading in degrees [0, 360)
    required this.smoothedHeading, // EMA-smoothed heading in degrees [0, 360)
    required this.targetBearing, // degrees [0, 360) to the active waypoint
    required this.relativeAngle, // degrees (-180, 180]; 0 = straight ahead
    required this.distanceMeters, // haversine distance to the waypoint
    required this.hasRoute,
    required this.waypoint,
  });

  final DateTime timestamp;
  final Position position;
  final double deviceHeading;
  final double smoothedHeading;
  final double targetBearing;
  final double relativeAngle;
  final double distanceMeters;
  final bool hasRoute;
  final Place? waypoint;

  /// True when the user is within the waypoint arrival threshold.
  bool get arrived => distanceMeters <= 12.0;

  /// True when the turn is behind the user (|relativeAngle| > 60°).
  bool get isBehind => relativeAngle.abs() > 60.0;
}

/// Low-pass (exponential moving average) filter over sin/cos angles so the
/// compass heading never jumps through the 0°/360° seam.
class _AngleSmoother {
  _AngleSmoother(this.alpha);

  final double alpha;
  double _sinSum = 0.0;
  double _cosSum = 1.0;
  bool _seeded = false;

  double update(double degrees) {
    final radians = degrees * pi / 180.0;
    if (!_seeded) {
      _sinSum = sin(radians);
      _cosSum = cos(radians);
      _seeded = true;
      return degrees;
    }
    _sinSum = alpha * sin(radians) + (1 - alpha) * _sinSum;
    _cosSum = alpha * cos(radians) + (1 - alpha) * _cosSum;
    var heading = atan2(_sinSum, _cosSum) * 180.0 / pi;
    if (heading < 0) heading += 360.0;
    return heading;
  }

  void reset() {
    _seeded = false;
    _sinSum = 0.0;
    _cosSum = 1.0;
  }
}

/// Fuses GPS, compass, and accelerometer into a smoothed device bearing
/// and the relative angle to the active navigation waypoint.
class ARSensorController extends ChangeNotifier {
  ARSensorController();

  static const double _alpha = 0.35; // EMA smoothing factor (lower = smoother)

  final _smoother = _AngleSmoother(_alpha);

  Position? _position;
  double? _deviceHeading; // raw compass heading
  double? _smoothedHeading;
  Place? _waypoint;
  StreamSubscription<Position>? _positionSubscription;
  StreamSubscription<MagnetometerEvent>? _magnetometerSubscription;
  StreamSubscription<AccelerometerEvent>? _accelerometerSubscription;
  MagnetometerEvent? _lastMag;
  AccelerometerEvent? _lastAcc;

  bool _disposed = false;
  bool _listening = false;

  ARFix? get lastFix {
    if (_position == null || _smoothedHeading == null || _waypoint == null) {
      return null;
    }
    final target = bearing(
      _position!.latitude,
      _position!.longitude,
      _waypoint!.latitude,
      _waypoint!.longitude,
    );
    final relative = targetRelative(_smoothedHeading!, target);
    return ARFix(
      timestamp: DateTime.now(),
      position: _position!,
      deviceHeading: _deviceHeading ?? 0.0,
      smoothedHeading: _smoothedHeading!,
      targetBearing: target,
      relativeAngle: relative,
      distanceMeters: haversineMeters(
        _position!.latitude,
        _position!.longitude,
        _waypoint!.latitude,
        _waypoint!.longitude,
      ),
      hasRoute: true,
      waypoint: _waypoint,
    );
  }

  bool get isListening => _listening;

  /// Start fusing GPS + compass + accelerometer. Safe to call repeatedly.
  Future<void> start() async {
    if (_listening || _disposed) return;
    _listening = true;

    // High-accuracy continuous GPS, 1 m filter.
    _positionSubscription = Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 1,
      ),
    ).listen(
      (position) {
        if (_disposed) return;
        _position = position;
        _notify();
      },
      onError: (e) {
        // GPS errors are non-fatal; keep the last known position.
        debugPrint('ARSensorController GPS error: $e');
      },
      cancelOnError: false,
    );

    // Magnetometer + accelerometer for tilt-compensated heading.
    _magnetometerSubscription = magnetometerEventStream().listen((event) {
      if (_disposed) return;
      _lastMag = event;
      _updateHeading();
    }, cancelOnError: false);

    _accelerometerSubscription = accelerometerEventStream().listen((event) {
      if (_disposed) return;
      _lastAcc = event;
      _updateHeading();
    }, cancelOnError: false);

    notifyListeners();
  }

  void _updateHeading() {
    if (_disposed || _lastMag == null || _lastAcc == null) return;
    final heading = _tiltCompensatedHeading(_lastMag!, _lastAcc!);
    _deviceHeading = heading;
    _smoothedHeading = _smoother.update(heading);
    _notify();
  }

  void _notify() {
    if (_disposed) return;
    notifyListeners();
  }

  /// Set the active navigation waypoint. Recomputes the bearing on the next fix.
  void setWaypoint(Place? waypoint) {
    _waypoint = waypoint;
    _smoother.reset();
    notifyListeners();
  }

  /// Clear the active route / waypoint.
  void clearRoute() {
    _waypoint = null;
    notifyListeners();
  }

  /// Tilt-compensated compass heading using magnetometer + accelerometer.
  double _tiltCompensatedHeading(
    MagnetometerEvent mag,
    AccelerometerEvent acc,
  ) {
    final ax = acc.x;
    final ay = acc.y;
    final az = acc.z;
    final norm = sqrt(ax * ax + ay * ay + az * az);
    if (norm == 0) return _rawHeading(mag);

    final roll = atan2(ay, az);
    final pitch = atan2(-ax, sqrt(ay * ay + az * az));

    final mx = mag.x;
    final my = mag.y;
    final mz = mag.z;

    // Compensate magnetometer vector for device tilt.
    final xh = mx * cos(pitch) + mz * sin(pitch);
    final yh =
        mx * sin(roll) * sin(pitch) +
        my * cos(roll) -
        mz * sin(roll) * cos(pitch);

    var heading = atan2(-yh, xh) * 180.0 / pi;
    if (heading < 0) heading += 360.0;
    return heading;
  }

  double _rawHeading(MagnetometerEvent mag) {
    var heading = atan2(-mag.y, mag.x) * 180.0 / pi;
    if (heading < 0) heading += 360.0;
    return heading;
  }

  /// Initial forward azimuth (bearing) from (lat1, lng1) to (lat2, lng2).
  static double bearing(double lat1, double lng1, double lat2, double lng2) {
    final lat1Rad = lat1 * pi / 180;
    final lat2Rad = lat2 * pi / 180;
    final dLng = (lng2 - lng1) * pi / 180;
    final y = sin(dLng) * cos(lat2Rad);
    final x = cos(lat1Rad) * sin(lat2Rad) -
        sin(lat1Rad) * cos(lat2Rad) * cos(dLng);
    var bearing = atan2(y, x) * 180.0 / pi;
    if (bearing < 0) bearing += 360.0;
    return bearing;
  }

  /// Normalize (target - device + 540) % 360 - 180 into (-180, 180].
  static double targetRelative(double deviceHeading, double targetBearing) {
    var relative = targetBearing - deviceHeading;
    relative = ((relative + 540) % 360) - 180;
    return relative;
  }

  @override
  void dispose() {
    _disposed = true;
    _listening = false;
    _positionSubscription?.cancel();
    _magnetometerSubscription?.cancel();
    _accelerometerSubscription?.cancel();
    super.dispose();
  }
}

/// Haversine distance in metres between two coordinates.
double haversineMeters(double lat1, double lng1, double lat2, double lng2) {
  const earth = 6371000.0;
  final dLat = (lat2 - lat1) * pi / 180;
  final dLng = (lng2 - lng1) * pi / 180;
  final a = sin(dLat / 2) * sin(dLat / 2) +
      cos(lat1 * pi / 180) *
          cos(lat2 * pi / 180) *
          sin(dLng / 2) *
          sin(dLng / 2);
  return earth * 2 * atan2(sqrt(a), sqrt(1 - a));
}
