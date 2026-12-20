import 'package:flutter/foundation.dart';

import 'package:voyager/core/services/scene_assist_service.dart';

/// Scene assist provider — exposes on-device scene analysis to the UI.
///
/// Manages the camera lifecycle and scene analysis for assistive navigation
/// cues. All processing is local; no images leave the device.
class SceneAssistProvider extends ChangeNotifier {
  SceneAssistProvider(this._sceneAssistService);

  final SceneAssistService _sceneAssistService;

  bool get isActive => _sceneAssistService.isActive;
  bool get isAnalysing => _sceneAssistService.isAnalysing;
  SceneAnalysis get lastAnalysis => _sceneAssistService.lastAnalysis;

  bool _initialising = false;
  bool get initialising => _initialising;

  /// Initialises the camera and returns true if successful.
  Future<bool> initialise() async {
    _initialising = true;
    notifyListeners();
    try {
      return await _sceneAssistService.initialise();
    } finally {
      _initialising = false;
      notifyListeners();
    }
  }

  /// Starts scene analysis.
  Future<void> start() async {
    await _sceneAssistService.start();
    notifyListeners();
  }

  /// Stops scene analysis and releases the camera.
  Future<void> stop() async {
    await _sceneAssistService.stop();
    notifyListeners();
  }

  @override
  void dispose() {
    _sceneAssistService.dispose();
    super.dispose();
  }
}
