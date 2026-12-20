import 'package:flutter/foundation.dart';

import 'package:voyager/core/services/strava_service.dart';

/// Strava provider — exposes Strava OAuth2 state and activity upload to the UI.
///
/// Handles connect/disconnect, token refresh, and GPX upload for walk
/// recordings. Tokens are stored in secure storage via SecretStore.
class StravaProvider extends ChangeNotifier {
  StravaProvider(this._stravaService);

  final StravaService _stravaService;

  bool _isAuthenticated = false;
  bool get isAuthenticated => _isAuthenticated;

  String? _athleteName;
  String? get athleteName => _athleteName;

  bool _authenticating = false;
  bool get authenticating => _authenticating;

  /// Initialises auth state by checking for a stored token.
  Future<void> init() async {
    await _checkAuth();
  }

  Future<void> _checkAuth() async {
    final auth = await _stravaService.isAuthenticated;
    _isAuthenticated = auth;
    if (auth) {
      final name = await _stravaService.athleteName;
      _athleteName = name;
    }
    notifyListeners();
  }

  /// Connects to Strava via OAuth2 PKCE. Notifies listeners on completion.
  Future<void> connect() async {
    _authenticating = true;
    notifyListeners();
    try {
      await _stravaService.authorize();
      await _checkAuth();
    } finally {
      _authenticating = false;
      notifyListeners();
    }
  }

  /// Disconnects from Strava.
  Future<void> disconnect() async {
    await _stravaService.disconnect();
    _isAuthenticated = false;
    _athleteName = null;
    notifyListeners();
  }

  /// Uploads a GPX track as a Strava walk activity.
  Future<bool> uploadWalk(List<GpxTrackPoint> points,
      {String activityName = 'Voyager Walk'}) async {
    return await _stravaService.uploadGpx(
      points,
      activityName: activityName,
      activityType: 'walk',
    );
  }
}
