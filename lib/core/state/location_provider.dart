import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:voyager/core/services/location_service.dart';

enum LocationUiState { idle, locating, following, denied }

/// Current-location state: one-shot fix on launch, locate-me on demand,
/// and a continuous position watch while following. The watch
/// subscription is cancelled in [dispose] (no leaks).
class LocationProvider extends ChangeNotifier {
  LocationFix? _fix;
  LocationUiState _state = LocationUiState.idle;
  bool _following = false;
  String? _notice;
  StreamSubscription<LocationFix>? _watch;
  void Function(LocationFix fix)? onFixApplied;

  LocationFix? get fix => _fix;
  LocationUiState get state => _state;
  bool get following => _following;
  String? get notice => _notice;
  bool get isLocating => _state == LocationUiState.locating;

  /// One-shot locate used on app launch.
  Future<void> initialLocate() async {
    _state = LocationUiState.locating;
    notifyListeners();
    try {
      final fix = await LocationService.currentPosition();
      _apply(fix);
      _startWatch();
      _following = true;
      _state = LocationUiState.following;
      _notice = null;
    } on LocationUnavailableException catch (e) {
      _state = LocationUiState.denied;
      _notice = e.message;
    } catch (_) {
      _state = LocationUiState.denied;
      _notice = 'Location permission off — pan map to explore';
    }
    notifyListeners();
  }

  /// Locate-me button: high-accuracy fix + continuous watch.
  Future<void> locateMe() async {
    _state = LocationUiState.locating;
    _notice = null;
    notifyListeners();
    try {
      final fix = await LocationService.currentPosition();
      _apply(fix);
      _startWatch();
      _following = true;
      _state = LocationUiState.following;
    } on LocationUnavailableException catch (e) {
      _state = LocationUiState.denied;
      _notice = e.message;
      _following = false;
    } catch (_) {
      _state = LocationUiState.denied;
      _notice = 'Could not get your location. Check GPS and permission.';
      _following = false;
    }
    notifyListeners();
  }

  void _apply(LocationFix fix) {
    _fix = fix;
    onFixApplied?.call(fix);
  }

  void _startWatch() {
    _watch?.cancel();
    _watch = LocationService.watchPosition().listen(
      (fix) {
        _apply(fix);
        notifyListeners();
      },
      onError: (_) {
        // Non-fatal: keep the last known fix.
      },
    );
  }

  void stopFollowing() {
    _following = false;
    if (_state == LocationUiState.following) {
      _state = LocationUiState.idle;
    }
    notifyListeners();
  }

  /// User grabbed the map: following is cancelled (icon returns to idle).
  void userPanned() {
    if (!_following) return;
    _following = false;
    if (_state == LocationUiState.following) {
      _state = LocationUiState.idle;
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _watch?.cancel();
    super.dispose();
  }
}
