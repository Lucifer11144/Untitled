import 'package:flutter/foundation.dart';

import 'package:voyager/core/services/transit_service.dart';

/// Transit (GTFS) provider — exposes transit data to the UI.
///
/// Loads bundled GTFS data and provides route shapes, nearby stops, and
/// next departures. Used by the map widget for transit layer rendering and
/// by the navigation UI for stop announcements.
class TransitProvider extends ChangeNotifier {
  TransitProvider(this._transitService);

  final TransitService _transitService;

  bool get ready => _transitService.ready;
  bool get loading => _transitService.loading;
  int get routeCount => _transitService.routeCount;
  int get stopCount => _transitService.stopCount;
  Object? get error => _transitService.error;

  /// Loads the GTFS asset.
  Future<void> load() async {
    await _transitService.load();
    notifyListeners();
  }

  /// Shape points (lat, lng) for rendering a route on the map.
  List<(double, double)> getRouteShape(String routeId) {
    return _transitService.getRouteShape(routeId);
  }

  /// Stops near a location within [radiusMeters].
  List<dynamic> stopsNear(double lat, double lon,
      {double radiusMeters = 1000, int limit = 20}) {
    return _transitService.stopsNear(lat, lon,
        radiusMeters: radiusMeters, limit: limit);
  }

  /// Next departures at [stopId] after [afterMinutes] (minutes since midnight).
  List<dynamic> nextDepartures(String stopId, int afterMinutes,
      {int limit = 10}) {
    return _transitService.nextDepartures(stopId, afterMinutes, limit: limit);
  }

  /// Search stops by name.
  List<dynamic> searchStops(String query, {int limit = 20}) {
    return _transitService.searchStops(query, limit: limit);
  }
}
