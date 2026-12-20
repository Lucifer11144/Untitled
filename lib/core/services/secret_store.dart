import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Stores provider keys. Mobile uses the platform keychain/keystore; desktop
/// falls back to the preferences store if secure storage is unavailable.
class SecretStore {
  SecretStore(this._prefs);

  final SharedPreferences _prefs;
  final FlutterSecureStorage _secure = const FlutterSecureStorage();

  static const orsKey = 'ors_api_key';
  static const tomtomKey = 'tomtom_api_key';
  static const huggingFaceKey = 'huggingface_api_key';
  static const openAiKey = 'openai_api_key';
  static const geminiKey = 'gemini_api_key';
  static const voiceApiKey = 'voice_api_key';
  static const stravaClientId = 'strava_client_id';
  static const stravaClientSecret = 'strava_client_secret';
  static const stravaToken = 'strava_token';

  String _fallbackKey(String key) => 'untitled.secret.$key';

  Future<String?> read(String key) async {
    try {
      final value = await _secure.read(key: key);
      if (value != null && value.isNotEmpty) return value;
    } catch (_) {
      // Fall through to the local fallback.
    }
    return _prefs.getString(_fallbackKey(key));
  }

  Future<void> write(String key, String value) async {
    try {
      await _secure.write(key: key, value: value);
    } catch (_) {
      await _prefs.setString(_fallbackKey(key), value);
    }
  }

  Future<void> delete(String key) async {
    try {
      await _secure.delete(key: key);
    } catch (_) {
      // Ignore.
    }
    await _prefs.remove(_fallbackKey(key));
  }

  Future<bool> has(String key) async {
    final value = await read(key);
    return value != null && value.isNotEmpty;
  }
}

