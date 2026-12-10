import 'package:flutter/foundation.dart';

import '../models/models.dart';
import '../services/traffic_service.dart';

enum MapLayout {
  ink('Ink', 'Streets, drawn quietly'),
  satellite('Satellite', 'Cloudless imagery'),
  terrain('Terrain', 'Contours and elevation'),
  transit('Transit', 'Stations and lines'),
  traffic('Traffic', 'Live flow and incidents');

  const MapLayout(this.label, this.description);

  final String label;
  final String description;

  static MapLayout fromId(String id) {
    return MapLayout.values.firstWhere(
      (layout) => layout.name == id,
      orElse: () => MapLayout.ink,
    );
  }
}

/// Runtime map state: destination, preview route, and traffic results. Layout
/// itself lives in settings so it persists between launches.
class MapViewProvider extends ChangeNotifier {
  Place? _destination;
  RouteResult? _route;
  TravelProfile _profile = TravelProfile.walk;
  bool _routing = false;
  String? _routingError;

  bool _trafficLoading = false;
  bool _trafficConfigured = false;
  String? _trafficKey;
  List<TrafficIncident> _incidents = const [];
  String? _trafficError;

  Place? get destination => _destination;
  RouteResult? get route => _route;
  TravelProfile get profile => _profile;
  bool get routing => _routing;
  String? get routingError => _routingError;

  bool get trafficLoading => _trafficLoading;
  bool get trafficConfigured => _trafficConfigured;
  String? get trafficKey => _trafficKey;
  List<TrafficIncident> get incidents => _incidents;
  String? get trafficError => _trafficError;

  void setProfile(TravelProfile profile) {
    if (_profile == profile) return;
    _profile = profile;
    notifyListeners();
  }

  void showDestination(Place place, RouteResult route) {
    _destination = place;
    _route = route;
    _routingError = null;
    notifyListeners();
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
      _trafficError =
          'Live traffic needs a provider — add a TomTom key in Settings → Map data to show live traffic.';
      _trafficLoading = false;
      notifyListeners();
      return;
    }

    _trafficKey = await service.apiKey();
    final incidents = await service.fetchIncidents();
    _incidents = incidents;
    if (incidents.isEmpty) {
      _trafficError =
          'No incidents were reported in this area. Flow data is used on the map.';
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
