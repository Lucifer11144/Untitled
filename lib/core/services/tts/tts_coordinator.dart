import 'package:flutter/foundation.dart';

import 'package:voyager/core/state/navigation_provider.dart';
import 'package:voyager/core/state/settings_provider.dart';
import 'package:voyager/core/services/tts/tts_service.dart';

/// Coordinates speaking navigation cues through [TtsService].
///
/// Listens to [NavigationProvider] and speaks the next maneuver when it comes
/// within the announcement distance. Respects the `voiceGuidance` setting and
/// deduplicates repeated utterances.
class TtsCoordinator extends ChangeNotifier {
  TtsCoordinator({
    required this.navigation,
    required this.settings,
    required this.tts,
  }) {
    navigation.addListener(_onNavigationChanged);
  }

  final NavigationProvider navigation;
  final SettingsProvider settings;
  final TtsService tts;

  String? _lastSpokenText;
  DateTime? _lastSpokenAt;
  static const _dedupeInterval = Duration(seconds: 15);

  @override
  void dispose() {
    navigation.removeListener(_onNavigationChanged);
    super.dispose();
  }

  void _onNavigationChanged() {
    if (!settings.settings.voiceGuidance) return;
    if (!navigation.isNavigating) return;

    final cue = navigation.currentCue;
    if (cue.maneuver == null) return;
    if (!cue.shouldAnnounce) return;

    final text = _buildUtterance(cue);
    if (text == null) return;

    // Dedupe: don't speak the same maneuver twice within the dedupe interval.
    final now = DateTime.now();
    if (_lastSpokenText == text &&
        _lastSpokenAt != null &&
        now.difference(_lastSpokenAt!) < _dedupeInterval) {
      return;
    }

    _speak(text, tts.language);
  }

  String? _buildUtterance(NavigationCue cue) {
    final m = cue.maneuver!;
    final instruction = m.instruction.isNotEmpty
        ? m.instruction
        : _defaultInstruction(m.type);
    final distance = cue.distanceLabel;
    return '$instruction in $distance';
  }

  String _defaultInstruction(String type) => switch (type) {
        'depart' => 'Start navigation',
        'arrive' => 'You have arrived at your destination',
        'turn_left' => 'Turn left',
        'turn_right' => 'Turn right',
        'slight_left' => 'Bear left',
        'slight_right' => 'Bear right',
        'uturn' => 'Make a U-turn',
        'continue' => 'Continue straight',
        'roundabout' => 'Enter the roundabout',
        _ => 'Continue',
      };

  Future<void> _speak(String text, String? language) async {
    await tts.stop();
    await tts.speak(text, language: language);
    _lastSpokenText = text;
    _lastSpokenAt = DateTime.now();
    notifyListeners();
  }

  /// Manually speak a message (e.g. from AR scene assist).
  Future<void> speakNow(String text, {String? language}) async {
    await _speak(text, language);
  }

  Future<bool> get isSpeaking => tts.isSpeaking;

  Future<void> stop() => tts.stop();
}
