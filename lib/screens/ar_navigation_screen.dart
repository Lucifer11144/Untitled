import 'dart:async';
import 'dart:math';

import 'package:camera/camera.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:provider/provider.dart';

import 'package:voyager/core/state/map_view_provider.dart';
import 'package:voyager/core/state/settings_provider.dart';
import 'package:voyager/core/services/ar_sensor_controller.dart';
import 'package:voyager/core/theme/app_theme.dart';
import 'package:voyager/core/widgets/ar_overlay_painter.dart';
import 'package:voyager/core/widgets/common.dart';
import 'package:voyager/core/models/models.dart';

/// Live camera-based AR walking / turn-by-turn navigation.
///
/// Overlays a directional path ribbon and heading arrow on the rear camera
/// preview, fusing GPS + magnetometer + accelerometer for a smoothed device
/// bearing. Connects to the active route in [MapViewProvider] and advances
/// waypoints automatically on arrival.
class ARNavigationScreen extends StatefulWidget {
  const ARNavigationScreen({super.key});

  @override
  State<ARNavigationScreen> createState() => _ARNavigationScreenState();
}

class _ARNavigationScreenState extends State<ARNavigationScreen> {
  CameraController? _camera;
  ARSensorController? _sensor;
  StreamSubscription<Position>? _locationSub;
  String? _permissionError;
  bool _permissionsGranted = false;
  int _waypointIndex = 0;
  List<(double lat, double lng)> _geometry = [];
  Place? _destination;
  bool _exiting = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _requestPermissionsAndStart();
    });
  }

  @override
  void dispose() {
    _exiting = true;
    _locationSub?.cancel();
    _sensor?.dispose();
    _camera?.dispose();
    // Restore full orientation when leaving AR.
    SystemChrome.setPreferredOrientations(
      DeviceOrientation.values,
    );
    super.dispose();
  }

  Future<void> _requestPermissionsAndStart() async {
    // Lock portrait for AR view.
    await SystemChrome.setPreferredOrientations(
      [DeviceOrientation.portraitUp, DeviceOrientation.portraitDown],
    );

    setState(() {
      _permissionError = null;
      _permissionsGranted = false;
    });

    try {
      // Location permission first (fine location needed for bearing).
      final locStatus = await Geolocator.checkPermission();
      if (locStatus == LocationPermission.denied) {
        final requested = await Geolocator.requestPermission();
        if (requested != LocationPermission.whileInUse &&
            requested != LocationPermission.always) {
          setState(() {
            _permissionError =
                'Location permission is required for AR navigation.';
            _permissionsGranted = false;
          });
          return;
        }
      } else if (locStatus == LocationPermission.deniedForever) {
        setState(() {
          _permissionError =
              'Location permission was permanently denied. Enable it in app settings.';
          _permissionsGranted = false;
        });
        return;
      }

      // Camera: attempt to initialise a controller. On platforms where the
      // camera permission hasn't been granted this throws a PlatformException.
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        setState(() {
          _permissionError = 'No camera found on this device.';
          _permissionsGranted = false;
        });
        return;
      }
      final rear = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );
      _camera = CameraController(rear, ResolutionPreset.medium);
      await _camera!.initialize();
      await _camera!.startImageStream((_) {}); // keep the preview warm

      setState(() {
        _permissionsGranted = true;
      });

      // Start sensor fusion.
      _sensor = ARSensorController();
      await _sensor!.start();
      _sensor!.addListener(_onSensorFix);

      // Bind to the live route.
      if (!mounted) return;
      final map = context.read<MapViewProvider>();
      _bindRoute(map);
      map.addListener(() => _bindRoute(map));

      // Watch location updates independently for the "no fix" fallback.
      _locationSub = Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 5,
        ),
      ).listen((_) {}, onError: (_) {}, cancelOnError: false);
    } on Exception catch (e) {
      if (!mounted) return;
      setState(() {
        _permissionError =
            'Camera unavailable for AR: ${e.toString().split('\n').first}';
        _permissionsGranted = false;
      });
    }
  }

  void _bindRoute(MapViewProvider map) {
    final route = map.route;
    final dest = map.destination;
    if (route == null) {
      _geometry = const [];
      _destination = null;
      _waypointIndex = 0;
      _sensor?.setWaypoint(null);
      return;
    }
    _geometry = route.geometry;
    _destination = dest;
    if (_geometry.isNotEmpty) {
      // The next waypoint is the next point along the route ahead of the user.
      _waypointIndex = 0;
      _sensor?.setWaypoint(_placeForWaypoint(_geometry[_waypointIndex]));
    } else {
      _sensor?.setWaypoint(dest);
    }
  }

  Place _placeForWaypoint((double lat, double lng) p) => Place(
        name: 'Next waypoint',
        subtitle: '',
        category: 'Navigation',
        latitude: p.$1,
        longitude: p.$2,
      );

  void _onSensorFix() {
    if (_exiting || !mounted) return;
    final fix = _sensor!.lastFix;
    if (fix == null || !fix.hasRoute) return;

    // Advance waypoint on arrival.
    if (fix.arrived) {
      setState(() {
        if (_waypointIndex < _geometry.length - 1) {
          _waypointIndex++;
          _sensor?.setWaypoint(
            _placeForWaypoint(_geometry[_waypointIndex]),
          );
        } else {
          // Reached the final destination.
          _sensor?.setWaypoint(_destination);
        }
      });
      HapticFeedback.mediumImpact();
      return;
    }

    // If no geometry waypoints remain, head straight for the destination.
    if (_geometry.isEmpty && _destination != null) {
      _sensor?.setWaypoint(_destination);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_permissionsGranted) {
      return _PermissionFallback(
        error: _permissionError,
        onRetry: _requestPermissionsAndStart,
        onOpenSettings: _openAppSettings,
      );
    }
    if (_camera == null || !_camera!.value.isInitialized) {
      return const _LoadingAR();
    }

    final fix = _sensor?.lastFix;

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Full-screen rear camera preview.
          CameraPreview(_camera!),

          // Dim the top/bottom bands slightly so the HUD pops.
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.black.withValues(alpha: 0.35),
                    Colors.black.withValues(alpha: 0.0),
                    Colors.black.withValues(alpha: 0.0),
                    Colors.black.withValues(alpha: 0.55),
                  ],
                  stops: const [0.0, 0.30, 0.70, 1.0],
                ),
              ),
            ),
          ),

          // AR path + directional arrow overlay.
          if (fix != null)
            CustomPaint(
              painter: AROverlayPainter(fix: fix, devicePitch: 0.0),
            ),

          // Top turn-by-turn banner.
          if (fix != null && fix.hasRoute)
            _TurnBanner(fix: fix),

          // Bottom mini-control bar (only when a route is active).
          if (fix != null)
            Positioned(
              left: 14,
              right: 14,
              bottom: 14 + MediaQuery.of(context).padding.bottom,
              child: _ARBottomBar(
                fix: fix,
                onExit: _exit,
              ),
            ),

          // No-route prompt.
          if (fix == null || !fix.hasRoute)
            const _NoRoutePrompt(),
        ],
      ),
    );
  }

  void _exit() {
    setState(() => _exiting = true);
    Navigator.of(context).pop();
  }

  Future<void> _openAppSettings() async {
    await Geolocator.openAppSettings();
  }
}

/// Permission-denied / unavailable fallback card.
class _PermissionFallback extends StatelessWidget {
  const _PermissionFallback({
    required this.error,
    required this.onRetry,
    required this.onOpenSettings,
  });

  final String? error;
  final VoidCallback onRetry;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = AppColors.forSettings(
      context.read<SettingsProvider>().settings,
    );
    return Scaffold(
      backgroundColor: Colors.black,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 82,
                height: 82,
                decoration: BoxDecoration(
                  color: colors.soft,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: colors.hairline),
                ),
                child: const Icon(
                  Icons.view_in_ar_rounded,
                  size: 36,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 22),
              Text(
                'AR Navigation',
                style: theme.textTheme.headlineMedium?.copyWith(
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                error ?? 'Camera or location permission is required.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: Colors.white70,
                ),
              ),
              const SizedBox(height: 26),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  OutlinedButton(
                    onPressed: onRetry,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: const BorderSide(color: Colors.white70),
                    ),
                    child: const Text('Retry'),
                  ),
                  const SizedBox(width: 12),
                  FilledButton(
                    onPressed: onOpenSettings,
                    child: const Text('App settings'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LoadingAR extends StatelessWidget {
  const _LoadingAR();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: Colors.black,
      body: Center(
        child: CircularProgressIndicator(color: Color(0xFF00E5FF)),
      ),
    );
  }
}

/// Top banner: next maneuver icon + text and live distance countdown.
class _TurnBanner extends StatelessWidget {
  const _TurnBanner({required this.fix});

  final ARFix fix;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = AppColors.forSettings(
      context.read<SettingsProvider>().settings,
    );

    final distance = fix.distanceMeters;
    final distanceText = distance < 1000
        ? '${distance.round()} m'
        : '${(distance / 1000).toStringAsFixed(1)} km';

    // Derive a simple maneuver from the relative angle.
    final angle = fix.relativeAngle;
    final (IconData, String) maneuver;
    if (angle < -45) {
      maneuver = (Icons.arrow_left_rounded, 'Turn left');
    } else if (angle > 45) {
      maneuver = (Icons.arrow_right_rounded, 'Turn right');
    } else if (angle.abs() <= 20) {
      maneuver = (Icons.arrow_forward_rounded, 'Head straight');
    } else if (angle < 0) {
      maneuver = (Icons.arrow_left_rounded, 'Bear left');
    } else {
      maneuver = (Icons.arrow_right_rounded, 'Bear right');
    }

    return Positioned(
      left: 14,
      right: 14,
      top: 52 + MediaQuery.of(context).padding.top,
      child: BlurPanel(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Icon(maneuver.$1, size: 30, color: colors.accent),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${maneuver.$2} in $distanceText',
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    fix.waypoint != null ? fix.waypoint!.name : 'Destination',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: Colors.white70,
                    ),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: colors.accent.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: colors.accent),
              ),
              child: Text(
                distanceText,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Bottom mini-control bar: mini-compass, ETA/distance, Exit AR button.
class _ARBottomBar extends StatelessWidget {
  const _ARBottomBar({required this.fix, required this.onExit});

  final ARFix fix;
  final VoidCallback onExit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final durationSec = fix.distanceMeters / 1.35; // walking pace ~1.35 m/s
    final minutes = durationSec / 60;
    final eta = minutes < 60
        ? '${minutes.round()} min'
        : '${(minutes ~/ 60)} h ${minutes % 60} min';

    return BlurPanel(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          // Mini compass pill.
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.45),
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white24),
            ),
            child: Transform.rotate(
              angle: fix.smoothedHeading * pi / 180.0,
              child: const Icon(
                Icons.north_rounded,
                color: Color(0xFF00E5FF),
                size: 26,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  fix.waypoint != null ? fix.waypoint!.name : 'Destination',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  '$eta · ${fix.distanceMeters.round()} m',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: Colors.white70,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          FilledButton.tonal(
            onPressed: onExit,
            style: const ButtonStyle(),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.close_rounded, size: 18),
                SizedBox(width: 6),
                Text('Exit AR'),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Prompt shown on the AR camera view when no route is active.
class _NoRoutePrompt extends StatelessWidget {
  const _NoRoutePrompt();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Positioned(
      left: 14,
      right: 14,
      top: 130 + MediaQuery.of(context).padding.top,
      child: BlurPanel(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            const Icon(Icons.trip_origin_rounded,
                color: Color(0xFF00E5FF), size: 22),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'No active route',
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Pick a destination on the map, then return here.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: Colors.white70,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
