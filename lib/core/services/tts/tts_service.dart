import 'dart:async';

/// Interface for text-to-speech providers.
///
/// Implementations must be safe to call from any isolate and should degrade
/// gracefully when the underlying engine is unavailable.
abstract class TtsService {
  /// Whether the engine is initialized and ready to speak.
  Future<bool> get isAvailable;

  /// Speak [text]. Returns when the utterance has been queued (not when it
  /// finishes).
  Future<void> speak(String text, {String? language, double? rate});

  /// Stop any in-progress speech and clear the queue.
  Future<void> stop();

  /// Whether speech is currently in progress.
  Future<bool> get isSpeaking;

  /// Human-readable name of the engine (e.g. "System TTS", "DhVaani-0.5").
  String get engineName;

  /// Language currently in use (BCP-47, e.g. "en", "ta-IN").
  String get language;
}

/// A simple in-memory implementation that does nothing. Used as a fallback
/// when no TTS engine is available.
class NullTtsService implements TtsService {
  const NullTtsService();

  @override
  Future<bool> get isAvailable async => false;

  @override
  Future<void> speak(String text, {String? language, double? rate}) async {}

  @override
  Future<void> stop() async {}

  @override
  Future<bool> get isSpeaking async => false;

  @override
  String get engineName => 'None';

  @override
  String get language => 'en';
}

/// A spoken navigation cue, ready to be handed to [TtsService.speak].
class NavigationUtterance {
  const NavigationUtterance({
    required this.text,
    this.priority = 0,
    this.language,
  });

  final String text;
  final int priority; // higher = spoken first / interrupts lower priority
  final String? language; // BCP-47 override, null = use service default
}
