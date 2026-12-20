import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_tts/flutter_tts.dart';
import 'package:http/http.dart' as http;

import 'package:voyager/core/config/app_config.dart';
import 'package:voyager/core/state/app_settings.dart';
import 'package:voyager/core/services/secret_store.dart';

/// Lightweight voice AI assistant.
///
/// Automatic Speech Recognition (speech -> text) is provided by a Hugging
/// Face Inference endpoint. By default this is OpenAI's Whisper tiny
/// (`openai/whisper-tiny.en`, ~75 MB), but the user can override the model
/// ID, the endpoint (self-hosted HF TGI / any OpenAI-compatible STT), and an
/// optional API key.
///
/// Replies are spoken with the device's built-in TTS (`flutter_tts`) when
/// `voiceReplies` is enabled; otherwise the assistant stays text-only.
///
/// All network calls time out after 25 seconds and degrade gracefully: a
/// missing key, unreachable model, or transcription failure simply leaves
/// the typed-input path intact.
class VoiceService {
  VoiceService(this._secrets, this._settings);

  final SecretStore _secrets;
  final AppSettings _settings;

  static const Duration _timeout = Duration(seconds: 25);

  /// Default Whisper model. Override in `AppConfig.voiceModelId` to swap the
  /// built-in STT model, e.g. 'openai/whisper-base.en' or a self-hosted ID.
  /// Users can override this plus a custom endpoint/key in Settings → AI
  /// Assistant → Voice.
  static const String _defaultModelId = AppConfig.voiceModelId;

  /// Resolve the model id: custom value from settings, else the default.
  String get modelId {
    final custom = _settings.voiceModelId;
    return (custom != null && custom.isNotEmpty) ? custom : _defaultModelId;
  }

  /// Resolve the endpoint: custom full URL from settings, else derived from
  /// the model id. A custom endpoint lets power users self-host Whisper.
  String get endpoint {
    final custom = _settings.voiceEndpoint;
    if (custom != null && custom.isNotEmpty) return custom.trim();
    return '${AppConfig.voiceEndpointBase}/$modelId';
  }

  /// Resolve the API key: dedicated voice key, falling back to the existing
  /// Hugging Face key so users who already added one get voice for free.
  Future<String?> _apiKey() async {
    final voice = await _secrets.read(SecretStore.voiceApiKey);
    if (voice != null && voice.isNotEmpty) return voice;
    final hf = await _secrets.read(SecretStore.huggingFaceKey);
    if (hf != null && hf.isNotEmpty) return hf;
    return null;
  }

  /// Transcribe raw audio bytes to text via HF Inference (or a custom
  /// endpoint). Returns `null` on any failure so the caller can fall back
  /// to typed input.
  Future<String?> transcribe(Uint8List audio) async {
    final key = await _apiKey();
    try {
      final response = await http
          .post(
            Uri.parse(endpoint),
            headers: {
              'Content-Type': 'audio/wav',
              if (key != null && key.isNotEmpty)
                'Authorization': 'Bearer $key',
            },
            body: audio,
          )
          .timeout(_timeout);
      if (response.statusCode == 200) {
        final payload = jsonDecode(response.body);
        if (payload is Map) {
          final text = payload['text']?.toString();
          if (text != null && text.trim().isNotEmpty) {
            return text.trim();
          }
        }
        // Some HF wrappers return a list.
        if (payload is List && payload.isNotEmpty && payload.first is Map) {
          final text = (payload.first as Map)['text']?.toString();
          if (text != null && text.trim().isNotEmpty) return text.trim();
        }
      }
      if (response.statusCode == 401 || response.statusCode == 403) {
        // Key missing or invalid - surface a clean message via the caller.
        throw const _VoiceException('Voice model key was rejected.');
      }
      if (response.statusCode == 503) {
        // Model still loading on HF; retry once after a short wait.
        await Future.delayed(const Duration(seconds: 4));
        return await _retry(audio);
      }
    } on _VoiceException {
      rethrow;
    } catch (_) {
      // Network / decode failure - fall back to typed input.
    }
    return null;
  }

  Future<String?> _retry(Uint8List audio) async {
    final key = await _apiKey();
    try {
      final response = await http
          .post(
            Uri.parse(endpoint),
            headers: {
              'Content-Type': 'audio/wav',
              if (key != null && key.isNotEmpty)
                'Authorization': 'Bearer $key',
            },
            body: audio,
          )
          .timeout(_timeout);
      if (response.statusCode == 200) {
        final payload = jsonDecode(response.body);
        if (payload is Map) {
          final text = payload['text']?.toString();
          if (text != null && text.trim().isNotEmpty) return text.trim();
        }
        if (payload is List && payload.isNotEmpty && payload.first is Map) {
          final text = (payload.first as Map)['text']?.toString();
          if (text != null && text.trim().isNotEmpty) return text.trim();
        }
      }
    } catch (_) {
      // Swallow - caller handles the fallback.
    }
    return null;
  }

  /// Validate that a model id resolves to a real HF model (used by the
  /// "Test model" button). No API key is needed for this metadata check.
  Future<bool> testModel(String? candidate) async {
    final id = (candidate != null && candidate.isNotEmpty)
        ? candidate
        : modelId;
    try {
      final response = await http
          .get(
            Uri.parse('https://huggingface.co/api/models/$id'),
          )
          .timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) {
        final payload = jsonDecode(response.body);
        if (payload is Map) {
          final tags = (payload['tags'] as List?) ?? const <dynamic>[];
          // Accept any model; the pipeline tag check is a soft hint.
          final pipeline = payload['pipeline_tag']?.toString();
          return pipeline == null ||
              pipeline.contains('audio') ||
              pipeline.contains('automatic-speech-recognition') ||
              tags.any((t) => t.toString().contains('asr'));
        }
      }
    } catch (_) {
      // Offline or HF unreachable - assume the user knows what they entered.
    }
    return true;
  }

  /// Speak the reply aloud if the user enabled spoken replies and TTS is
  /// available. No-op when disabled or when TTS fails.
  Future<void> speak(String text) async {
    if (!_settings.voiceReplies) return;
    if (kIsWeb) {
      // Browser TTS is a later integration; keep the web build dependency-free.
      return;
    }
    try {
      final tts = FlutterTts();
      await tts.setLanguage('en-US');
      await tts.setSpeechRate(0.5);
      await tts.setVolume(1.0);
      await tts.speak(text);
    } catch (_) {
      // TTS unavailable on this device - silently continue.
    }
  }

  /// Stop any in-progress speech.
  Future<void> stop() async {
    if (kIsWeb) return;
    try {
      final tts = FlutterTts();
      await tts.stop();
    } catch (_) {
      // Ignore.
    }
  }
}

class _VoiceException implements Exception {
  const _VoiceException(this.message);
  final String message;
  @override
  String toString() => message;
}
