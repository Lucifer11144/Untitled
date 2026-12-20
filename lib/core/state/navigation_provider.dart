import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'package:voyager/core/models/models.dart';
import 'package:voyager/core/services/location_service.dart';
import 'package:voyager/core/services/routing_service.dart';
import 'package:voyager/core/state/location_provider.dart';
import 'package:voyager/core/state/map_view_provider.dart';
import 'package:voyager/core/state/settings_provider.dart';

/// The current phase of a navigation session.
enum NavigationState {
  idle,        // No active navigation
  navigating,  // Actively following a route
  arrived,     // Reached the destination
  offRoute,    // User has deviated from the route
}

/// A snapshot of the current navigation guidance.
class NavigationCue {
  const NavigationCue({
    required this.maneuver,
    required this.distanceMeters,
    required this.etaSeconds,
    required this.speedKph,
    required this.state,
  });

  final RouteManeuver? maneuver;
  final double distanceMeters;   // Distance to next maneuver
  final double etaSeconds;       // Estimated time to destination
  final double speedKph;         // Current speed from GPS
  final NavigationState state;

  String get distanceLabel {
    if (distanceMeters < 1000) return '${distanceMeters.round()} m';
    return '${(distanceMeters / 1000).toStringAsFixed(1)} km';
  }

  String get etaLabel {
    final minutes = (etaSeconds / 60).round();
    if (minutes < 60) return '$minutes min';
    return '${minutes ~/ 60} h ${minutes % 60} min';
  }

  bool get shouldAnnounce => distanceMeters <= 200 && maneuver != null;
}

/// Provides real-time turn-by-turn navigation: watches GPS, snaps to the
/// active route, detects upcoming maneuvers, and emits voice-ready cues.
class NavigationProvider extends ChangeNotifier {
  NavigationProvider({
    required this.location,
    required this.mapView,
    required this.routing,
    required this.settings,
  }) {
    _listener = () {
      final fix = location.fix;
      if (fix != null) _onLocationChanged(fix);
    };
    location.addListener(_listener!);
    // Reset maneuver progress when the route changes (e.g. mode switch).
    mapView.addListener(_onRouteChanged);
  }

  void _onRouteChanged() {
    _maneuverIndex = 0;
    // Only notify if we're actively navigating; the route geometry
    // will be picked up on the next location update.
    if (_state == NavigationState.navigating) {
      notifyListeners();
    }
  }

  final LocationProvider location;
  final MapViewProvider mapView;
  final RoutingService routing;
  final SettingsProvider settings;

  VoidCallback? _listener;
  Timer? _etaTimer;

  NavigationState _state = NavigationState.idle;
  RouteManeuver? _nextManeuver;
  int _maneuverIndex = 0;
  double _distanceToNextManeuver = 0;

  NavigationState get state => _state;
  RouteManeuver? get nextManeuver => _nextManeuver;
  double get distanceToNextManeuver => _distanceToNextManeuver;
  bool get isNavigating => _state == NavigationState.navigating;
  bool get isArrived => _state == NavigationState.arrived;
  bool get isOffRoute => _state == NavigationState.offRoute;

  /// Current guidance cue consumed by the UI and voice service.
  NavigationCue get currentCue {
    final route = mapView.route;
    final fix = location.fix;
    return NavigationCue(
      maneuver: _nextManeuver,
      distanceMeters: _distanceToNextManeuver,
      etaSeconds: route != null ? route.durationSeconds : 0,
      speedKph: (fix?.speedMps ?? 0) * 3.6,
      state: _state,
    );
  }

  void _onLocationChanged(LocationFix fix) {
    final route = mapView.route;
    if (route == null || route.geometry.isEmpty) {
      _state = NavigationState.idle;
      return;
    }

    // Check arrival: within 15 m of destination.
    final dest = mapView.destination;
    if (dest != null) {
      final distToDest = haversineMeters(
        fix.latitude,
        fix.longitude,
        dest.latitude,
        dest.longitude,
      );
      if (distToDest <= 15) {
        if (_state != NavigationState.arrived) {
          _state = NavigationState.arrived;
          _nextManeuver = null;
          _distanceToNextManeuver = 0;
          notifyListeners();
        }
        return;
      }
    }

    // Find the nearest point on the route geometry to the current fix.
    double nearestDist = double.infinity;
    for (final pt in route.geometry) {
      final d = haversineMeters(fix.latitude, fix.longitude, pt.$1, pt.$2);
      if (d < nearestDist) {
        nearestDist = d;
      }
    }

    // Off-route threshold: 50 m.
    if (nearestDist > 50) {
      if (_state != NavigationState.offRoute) {
        _state = NavigationState.offRoute;
        notifyListeners();
      }
      return;
    }

    if (_state == NavigationState.offRoute) {
      // Back on route: re-compute and resume.
      _state = NavigationState.navigating;
      _maneuverIndex = 0;
      notifyListeners();
    }

    _state = NavigationState.navigating;

    // Advance maneuver index based on progress along geometry.
    final maneuvers = route.maneuvers;
    if (maneuvers.isNotEmpty) {
      while (_maneuverIndex < maneuvers.length - 1) {
        final next = maneuvers[_maneuverIndex + 1];
        final d = haversineMeters(
          fix.latitude,
          fix.longitude,
          next.latitude,
          next.longitude,
        );
        if (d > 60) break; // Haven't reached the next maneuver yet
        _maneuverIndex++;
      }

      _nextManeuver = maneuvers[_maneuverIndex];
      _distanceToNextManeuver = haversineMeters(
        fix.latitude,
        fix.longitude,
        _nextManeuver!.latitude,
        _nextManeuver!.longitude,
      );
    } else {
      _nextManeuver = null;
      _distanceToNextManeuver = 0;
    }
  }

  /// Start navigation to the current destination. Returns false if there's
  /// no route to follow.
  Future<bool> start() async {
    if (mapView.destination == null || mapView.route == null) return false;

    // Reset from any terminal state (arrived / offRoute) so navigation
    // can be restarted after reaching the destination.
    _maneuverIndex = 0;
    _state = NavigationState.navigating;
    _startEtaTimer();
    notifyListeners();
    return true;
  }

  /// Stop navigation and reset state.
  void stop() {
    _state = NavigationState.idle;
    _nextManeuver = null;
    _maneuverIndex = 0;
    _distanceToNextManeuver = 0;
    _etaTimer?.cancel();
    _etaTimer = null;
    notifyListeners();
  }

  void _startEtaTimer() {
    _etaTimer?.cancel();
    _etaTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_state != NavigationState.navigating) return;
      notifyListeners();
    });
  }

  @override
  void dispose() {
    if (_listener != null) {
      location.removeListener(_listener!);
      _listener = null;
    }
    mapView.removeListener(_onRouteChanged);
    _etaTimer?.cancel();
    super.dispose();
  }
}

/// Haversine distance in meters between two lat/lng points.
double haversineMeters(double lat1, double lng1, double lat2, double lng2) {
  const earthRadius = 6371000.0;
  final dLat = (lat2 - lat1) * math.pi / 180;
  final dLng = (lng2 - lng1) * math.pi / 180;
  final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
      math.cos(lat1 * math.pi / 180) *
          math.cos(lat2 * math.pi / 180) *
          math.sin(dLng / 2) *
          math.sin(dLng / 2);
  return earthRadius * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
}
