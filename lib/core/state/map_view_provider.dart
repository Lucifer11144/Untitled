import 'package:flutter/foundation.dart';

import 'package:voyager/core/models/models.dart';
import 'package:voyager/core/models/route_mode.dart';
import 'package:voyager/core/models/search_place.dart';
import 'package:voyager/core/services/hybrid_search_service.dart';
import 'package:voyager/core/services/routing_service.dart';
import 'package:voyager/core/services/traffic_service.dart';

enum MapLayout {
  ink('Ink', 'Monochrome streets, quietly drawn'),
  blueprint('Blueprint', 'Cobalt lines on deep navy'),
  paper('Paper', 'Soft light streets, easy on the eye'),
  midnight('Midnight', 'Dark streets, low glare'),
  streets('Streets', 'Full colour, familiar'),
  auto('Auto', 'Follows your light or dark mode'),
  satellite('Satellite', 'Cloudless imagery'),
  terrain('Terrain', 'Contours and elevation'),
  transit('Transit', 'Stations and lines'),
  traffic('Traffic', 'Live flow and incidents');

  const MapLayout(this.label, this.description);

  final String label;
  final String description;

  /// Street bases shown under "Street styles" in the Layers sheet.
  static const List<MapLayout> streetStyles = [
    ink,
    blueprint,
    paper,
    midnight,
    streets,
    auto,
  ];

  /// Imagery bases shown under "Imagery".
  static const List<MapLayout> imagery = [satellite, terrain];

  /// Overlays that ride on the mode-matched street base.
  static const List<MapLayout> overlays = [transit, traffic];

  static MapLayout fromId(String id) {
    return MapLayout.values.firstWhere(
      (layout) => layout.name == id,
      orElse: () => MapLayout.auto,
    );
  }
}

/// Runtime map state: destination, preview route, and traffic results. Layout
/// itself lives in settings so it persists between launches.
class MapViewProvider extends ChangeNotifier {
  Place? _destination;
  RouteResult? _route;
  RouteMode _routeMode = RouteMode.defaultMode;
  Place? _routeOrigin;
  bool _routing = false;
  String? _routingError;

  bool _trafficLoading = false;
  bool _trafficConfigured = false;
  String? _trafficKey;
  List<TrafficIncident> _incidents = const [];
  String? _trafficError;

  // Camera + search-result pins (consumed by the map widget).
  // Defaults to Chennai, Tamil Nadu; GPS/theme changes do not overwrite it.
  double cameraCenterLat = 13.0827;
  double cameraCenterLng = 80.2707;
  DateTime? _lastCameraNotify;
  ({double lat, double lng, double zoom, int seq})? flyToRequest;
  ({double south, double west, double north, double east, int seq})?
  fitBoundsRequest;
  List<Place> _searchPins = const [];
  String? _selectedSearchPinKey;

  // Nearby places state
  List<Place> _nearbyPlaces = const [];
  bool _loadingNearby = false;
  String? _nearbyError;

  MapViewProvider(this._hybrid);

  final HybridSearchService _hybrid;

  Place? get destination => _destination;
  RouteResult? get route => _route;
  RouteMode get routeMode => _routeMode;
  Place? get routeOrigin => _routeOrigin;
  bool get routing => _routing;
  String? get routingError => _routingError;

  List<Place> get searchPins => _searchPins;
  String? get selectedSearchPinKey => _selectedSearchPinKey;

  /// Nearby places discovered around the user's location.
  List<Place> get nearbyPlaces => _nearbyPlaces;
  /// Whether a nearby-places search is in flight.
  bool get loadingNearby => _loadingNearby;
  /// Error message from the last nearby-places search, if any.
  String? get nearbyError => _nearbyError;

  /// Updates the map-centre fallback used to bias/tokenize search.
  /// Notifies listeners only when the move is significant (>~250 m) or
  /// enough time has passed, so the "Search this area" pill can react
  /// without churning on every pan tick.
  void setCameraCenter(double lat, double lng, {bool notify = false}) {
    if ((lat - cameraCenterLat).abs() < 0.00005 &&
        (lng - cameraCenterLng).abs() < 0.00005) {
      return;
    }
    final movedMeters = haversineMeters(
      cameraCenterLat,
      cameraCenterLng,
      lat,
      lng,
    );
    final now = DateTime.now();
    final shouldNotify =
        notify &&
        (movedMeters >= 250 ||
            _lastCameraNotify == null ||
            now.difference(_lastCameraNotify!) >= const Duration(seconds: 8));
    cameraCenterLat = lat;
    cameraCenterLng = lng;
    if (shouldNotify) {
      _lastCameraNotify = now;
      notifyListeners();
    }
  }

  void requestFlyTo(double lat, double lng, {double zoom = 15.5}) {
    final seq = (flyToRequest?.seq ?? 0) + 1;
    flyToRequest = (lat: lat, lng: lng, zoom: zoom, seq: seq);
    notifyListeners();
  }

  void requestFitBounds(double south, double west, double north, double east) {
    final seq = (fitBoundsRequest?.seq ?? 0) + 1;
    fitBoundsRequest = (
      south: south,
      west: west,
      north: north,
      east: east,
      seq: seq,
    );
    notifyListeners();
  }

  /// Drops pins for search results (without starting a route).
  void showSearchPins(List<Place> pins, {String? selectedKey}) {
    _searchPins = pins;
    _selectedSearchPinKey = selectedKey;
    _destination = null;
    _route = null;
    notifyListeners();
  }

  void selectSearchPin(String key) {
    _selectedSearchPinKey = key;
    notifyListeners();
  }

  void clearSearchPins() {
    if (_searchPins.isEmpty && _selectedSearchPinKey == null) return;
    _searchPins = const [];
    _selectedSearchPinKey = null;
    notifyListeners();
  }

  /// Searches for nearby places (shops, theatres, restaurants, etc.) around
  /// [lat]/[lon] within [radiusMeters]. Results are stored as [nearbyPlaces]
  /// and can be rendered as map markers.
  Future<void> searchNearby({
    required double lat,
    required double lon,
    double radiusMeters = 2000,
    List<NearbyCategory>? categories,
  }) async {
    _loadingNearby = true;
    _nearbyError = null;
    _nearbyPlaces = const [];
    notifyListeners();

    try {
      final results = await _hybrid.searchNearbyPlaces(
        lat: lat,
        lon: lon,
        radiusMeters: radiusMeters,
        categories: categories,
      );
      if (_loadingNearby) {
        _nearbyPlaces = results
            .map((s) => Place(
                  name: s.name,
                  subtitle: s.subtitle,
                  category: s.categoryLabel,
                  latitude: s.latitude,
                  longitude: s.longitude,
                  accessibility: const [],
                  distanceMeters: s.distanceMeters,
                ))
            .toList();
        _nearbyError = null;
      }
    } catch (e) {
      _nearbyError = e.toString();
    } finally {
      _loadingNearby = false;
      notifyListeners();
    }
  }

  /// Clears all nearby places from the map state.
  void clearNearbyPlaces() {
    if (_nearbyPlaces.isEmpty && _nearbyError == null) return;
    _nearbyPlaces = const [];
    _nearbyError = null;
    notifyListeners();
  }

  bool get trafficLoading => _trafficLoading;
  bool get trafficConfigured => _trafficConfigured;
  String? get trafficKey => _trafficKey;
  List<TrafficIncident> get incidents => _incidents;
  String? get trafficError => _trafficError;

  void setRouteMode(RouteMode mode) {
    if (_routeMode == mode) return;
    _routeMode = mode;
    // Re-run the last route under the new mode if we have an origin.
    if (_routeOrigin != null && _destination != null && _route != null) {
      // Re-routing is triggered by the UI layer via setRouteMode + reRoute.
    }
    notifyListeners();
  }

  void showDestination(
    Place place,
    RouteResult route, {
    Place? origin,
    RouteMode? mode,
  }) {
    _destination = place;
    _route = route;
    _routeOrigin = origin;
    if (mode != null) _routeMode = mode;
    _routingError = null;
    _searchPins = const [];
    _selectedSearchPinKey = null;
    notifyListeners();
  }

  /// Re-run the route for the current destination under the current mode.
  /// Called after the user picks a new mode/sub-mode.
  Future<void> reRoute(RoutingService routing, bool accessibleRouting,
      List<String> preferences) async {
    if (_routeOrigin == null || _destination == null) return;
    setRouting(true);
    try {
      final result = await routing.route(
        origin: _routeOrigin!,
        destination: _destination!,
        mode: _routeMode,
        accessibleRouting: accessibleRouting,
        preferences: preferences,
      );
      _route = result;
      _routingError = null;
    } on RoutingException catch (e) {
      _route = null;
      _routingError = e.message;
    } catch (_) {
      _route = null;
      _routingError = 'Could not calculate the route.';
    } finally {
      _routing = false;
      notifyListeners();
    }
  }

  void clearRoute() {
    _destination = null;
    _route = null;
    _routingError = null;
    notifyListeners();
  }

  void setRouting(bool value) {
    _routing = value;
    if (value) _routingError = null;
    notifyListeners();
  }

  void setRoutingError(String? message) {
    _routing = false;
    _routingError = message;
    notifyListeners();
  }

  Future<void> loadTraffic(TomTomTrafficService service) async {
    if (_trafficLoading) return;
    _trafficLoading = true;
    _trafficError = null;
    notifyListeners();

    final configured = await service.hasKey;
    _trafficConfigured = configured;
    if (!configured) {
      _trafficKey = null;
      _incidents = const [];
      _trafficError = 'Live traffic needs a provider — add a TomTom key in Settings → Map data to show live traffic.';
      _trafficLoading = false;
      notifyListeners();
      return;
    }

    _trafficKey = await service.apiKey();
    final incidents = await service.fetchIncidents();
    _incidents = incidents;
    if (incidents.isEmpty) {
      _trafficError = 'No incidents were reported in this area. Flow data is used on the map.';
    }
    _trafficLoading = false;
    notifyListeners();
  }

  void reportTrafficProblem(String message) {
    _trafficError = message;
    _trafficLoading = false;
    notifyListeners();
  }
}
