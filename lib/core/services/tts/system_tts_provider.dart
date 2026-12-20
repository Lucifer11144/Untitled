import 'package:flutter_tts/flutter_tts.dart';

import 'package:voyager/core/services/tts/tts_service.dart';

/// System TTS provider using `flutter_tts`. Runs fully on-device, no network,
/// no API key. This is the zero-config fallback for voice guidance and AR
/// dictation.
class SystemTtsProvider implements TtsService {
  SystemTtsProvider() {
    _tts = FlutterTts();
    _tts.setStartHandler(() {
      _isSpeaking = true;
    });
    _tts.setCompletionHandler(() {
      _isSpeaking = false;
    });
    _tts.setErrorHandler((msg) {
      _isSpeaking = false;
    });
  }

  late final FlutterTts _tts;
  bool _isSpeaking = false;
  String _language = 'en';
  double _rate = 0.5;

  @override
  Future<bool> get isAvailable async => true;

  @override
  Future<void> speak(String text,
      {String? language, double? rate}) async {
    if (language != null && language != _language) {
      await _tts.setLanguage(language);
      _language = language;
    }
    if (rate != null && rate != _rate) {
      await _tts.setSpeechRate(rate);
      _rate = rate;
    }
    _isSpeaking = true;
    await _tts.speak(text);
  }

  /// Set the speech rate (0.1 = slow, 1.0 = normal).
  Future<void> setSpeechRate(double rate) async {
    _rate = rate.clamp(0.1, 1.0);
    await _tts.setSpeechRate(_rate);
  }

  @override
  Future<void> stop() async {
    _isSpeaking = false;
    await _tts.stop();
  }

  @override
  Future<bool> get isSpeaking async => _isSpeaking;

  @override
  String get engineName => 'System TTS';

  @override
  String get language => _language;

  void dispose() {
    _tts.stop();
  }
}
