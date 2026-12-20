import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persisted TTS preferences.
class TtsSettings extends ChangeNotifier {
  TtsSettings(this._prefs);

  final SharedPreferences _prefs;

  static const _keyVoiceGuidance = 'untitled.tts.voice_guidance';
  static const _keyTtsRate = 'untitled.tts.rate';
  static const _keyTtsLanguage = 'untitled.tts.language';

  bool get voiceGuidance =>
      _prefs.getBool(_keyVoiceGuidance) ?? false;

  set voiceGuidance(bool value) {
    _prefs.setBool(_keyVoiceGuidance, value);
    notifyListeners();
  }

  double get ttsRate =>
      (_prefs.getDouble(_keyTtsRate) ?? 0.5).clamp(0.1, 1.0);

  set ttsRate(double value) {
    _prefs.setDouble(_keyTtsRate, value.clamp(0.1, 1.0));
    notifyListeners();
  }

  String get ttsLanguage =>
      _prefs.getString(_keyTtsLanguage) ?? 'en';

  set ttsLanguage(String value) {
    _prefs.setString(_keyTtsLanguage, value);
    notifyListeners();
  }
}
