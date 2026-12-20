/// On-device AI scene assist for visually specialised users and elders.
///
/// Analyses camera frames locally (no cloud, no data leaves the phone) and
/// converts scene understanding into spoken navigation cues. The detection
/// uses lightweight heuristics (edge density, brightness variation) across
/// left/center/right zones to identify potential obstacles — sufficient for
/// assistive guidance without a heavy ML model.
///
/// All processing happens on-device. No images are saved or transmitted.
///
/// Labeled "assistive guidance, not a mobility aid" — users must still
/// follow standard mobility practices.
import 'dart:async';
import 'dart:math' as math;

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';

import 'package:voyager/core/services/tts/tts_service.dart';

/// An obstacle cue detected by scene analysis.
class SceneCue {
  const SceneCue({
    required this.zone,
    required this.distance,
    required this.confidence,
    required this.description,
  });

  /// 'left', 'center', or 'right'.
  final String zone;

  /// 'near', 'mid', or 'far'.
  final String distance;

  /// Confidence score 0.0-1.0.
  final double confidence;

  /// Human-readable description.
  final String description;

  bool get isActionable => confidence >= 0.6 && distance != 'far';
}

/// Result of analysing a single camera frame.
class SceneAnalysis {
  const SceneAnalysis({
    required this.cues,
    required this.timestamp,
  });

  final List<SceneCue> cues;
  final DateTime timestamp;

  bool get hasActionableCue => cues.any((c) => c.isActionable);
}

/// Zone definitions for scene division.
enum SceneZone { left, center, right }

/// On-device scene analysis service.
///
/// Captures camera frames, divides them into left/center/right zones, and
/// analyses each zone for potential obstacles using edge density and
/// brightness variation. Emits spoken cues via [TtsService].
///
/// Processing runs on the UI thread but is lightweight enough to run at
/// ~2-5 fps without blocking.
class SceneAssistService extends ChangeNotifier {
  SceneAssistService(this._tts);

  final TtsService _tts;

  CameraController? _camera;
  bool _isActive = false;
  bool _isAnalysing = false;
  Timer? _speakTimer;
  DateTime? _lastSpeakTime;

  /// Last analysis result, consumed by the UI.
  SceneAnalysis _lastAnalysis = SceneAnalysis(cues: [], timestamp: DateTime.now());

  bool get isActive => _isActive;
  bool get isAnalysing => _isAnalysing;
  SceneAnalysis get lastAnalysis => _lastAnalysis;

  /// Initialises the camera controller. Returns false if no camera is
  /// available.
  Future<bool> initialise() async {
    final cameras = await availableCameras();
    if (cameras.isEmpty) return false;

    final rear = cameras.firstWhere(
      (c) => c.lensDirection == CameraLensDirection.back,
      orElse: () => cameras.first,
    );
    _camera = CameraController(rear, ResolutionPreset.low);
    await _camera!.initialize();
    return true;
  }

  /// Starts scene analysis. Captures frames and analyses them periodically.
  Future<void> start() async {
    if (_isActive || _camera == null || !_camera!.value.isInitialized) return;
    _isActive = true;
    notifyListeners();

    _camera!.startImageStream((image) {
      if (!_isActive || _isAnalysing) return;
      _analyseFrame(image);
    });
  }

  /// Stops scene analysis and releases the camera.
  Future<void> stop() async {
    _isActive = false;
    _isAnalysing = false;
    _speakTimer?.cancel();
    _speakTimer = null;
    await _camera?.stopImageStream();
    await _camera?.dispose();
    _camera = null;
    _lastAnalysis = SceneAnalysis(cues: [], timestamp: DateTime.now());
    notifyListeners();
  }

  /// Analyses a single camera frame for obstacles.
  Future<void> _analyseFrame(CameraImage image) async {
    _isAnalysing = true;
    try {
      final cues = <SceneCue>[];

      // Use the Y (luminance) plane - it's full resolution.
      final yPlane = image.planes[0];
      final yBytes = yPlane.bytes;
      final rowStride = yPlane.bytesPerRow;
      final height = image.height;
      final width = image.width;

      // Divide into left/center/right zones.
      final zoneWidth = width ~/ 3;

      for (int zoneIndex = 0; zoneIndex < 3; zoneIndex++) {
        final xStart = zoneIndex * zoneWidth;
        final xEnd = (zoneIndex == 2) ? width : (zoneIndex + 1) * zoneWidth;
        final zone = SceneZone.values[zoneIndex];

        final cue = _analyseZone(yBytes, rowStride, width, height, zone,
            xStart, xEnd);
        if (cue.confidence > 0.3) {
          cues.add(cue);
        }
      }

      _lastAnalysis = SceneAnalysis(cues: cues, timestamp: DateTime.now());
      notifyListeners();

      // Speak the most actionable cue (throttled to once per 8 seconds).
      final actionable = cues.where((c) => c.isActionable).toList()
        ..sort((a, b) => b.confidence.compareTo(a.confidence));
      if (actionable.isNotEmpty) {
        final now = DateTime.now();
        if (_lastSpeakTime == null ||
            now.difference(_lastSpeakTime!) >= const Duration(seconds: 8)) {
          _lastSpeakTime = now;
          _tts.speak('${actionable.first.description} '
              '${actionable.first.distance}', language: 'en');
        }
      }
    } finally {
      _isAnalysing = false;
    }
  }

  /// Analyses a zone for obstacles using edge density and brightness.
  SceneCue _analyseZone(Uint8List yBytes, int rowStride, int width, int height,
      SceneZone zone, int xStart, int xEnd) {
    // Sample pixels (every 4th pixel in x and y for performance).
    final samples = <int>[];
    final sampleStep = 4;

    for (var y = 0; y < height; y += sampleStep) {
      final rowOffset = y * rowStride;
      for (var x = xStart; x < xEnd; x += sampleStep) {
        final pixelOffset = rowOffset + x;
        if (pixelOffset < yBytes.length) {
          samples.add(yBytes[pixelOffset]);
        }
      }
    }

    if (samples.isEmpty) {
      return SceneCue(
        zone: zone.name,
        distance: 'unknown',
        confidence: 0.0,
        description: 'No data',
      );
    }

    // Compute mean luminance.
    int sum = 0;
    for (final p in samples) sum += p;
    final mean = sum / samples.length;

    // Compute standard deviation (edge density proxy).
    var varSum = 0.0;
    for (final p in samples) {
      final diff = p - mean;
      varSum += diff * diff;
    }
    final variance = varSum / samples.length;
    final stdDev = math.sqrt(variance);

    // Edge density: high variance = edges = potential obstacle.
    final edgeDensity = (stdDev / 255).clamp(0.0, 1.0);

    // Dark areas (low mean) could be shadows or holes; bright edges = obstacles.
    final isDark = mean < 60;
    final hasEdges = edgeDensity > 0.15;

    String distance;
    double confidence;
    String description;

    if (isDark && hasEdges) {
      distance = 'near';
      confidence = (edgeDensity * 0.8 + 0.2).clamp(0.0, 1.0);
      description = 'Obstacle ${zone.name}';
    } else if (hasEdges) {
      distance = 'mid';
      confidence = (edgeDensity * 0.6 + 0.1).clamp(0.0, 1.0);
      description = 'Something ${zone.name}';
    } else if (isDark) {
      distance = 'far';
      confidence = 0.3;
      description = 'Dark area ${zone.name}';
    } else {
      distance = 'far';
      confidence = 0.1;
      description = 'Clear ${zone.name}';
    }

    return SceneCue(
      zone: zone.name,
      distance: distance,
      confidence: confidence,
      description: description,
    );
  }

  @override
  void dispose() {
    stop();
    super.dispose();
  }
}
