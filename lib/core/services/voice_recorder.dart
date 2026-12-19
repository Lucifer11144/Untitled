import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

/// Thin wrapper over the `record` package that captures microphone audio and
/// returns it as raw bytes ready to send to a speech-to-text endpoint.
///
/// - Mobile/desktop: records to a temp WAV file, reads it back as `Uint8List`.
//- Web: records via `startStream`, collecting `Uint8List` chunks in memory.
class VoiceRecorder {
  VoiceRecorder() : _recorder = AudioRecorder();

  final AudioRecorder _recorder;
  String? _filePath;
  StreamSubscription<Uint8List>? _streamSub;
  final List<int> _chunks = <int>[];
  bool _disposed = false;

  /// Whether mic permission is already granted (without prompting).
  Future<bool> get hasPermission async {
    try {
      return await _recorder.hasPermission(request: false);
    } catch (_) {
      return false;
    }
  }

  /// Requests mic permission. Returns true once granted.
  Future<bool> requestPermission() async {
    try {
      return await _recorder.hasPermission(request: true);
    } catch (_) {
      return false;
    }
  }

  /// Whether a recording session is currently active.
  bool get isRecording => _filePath != null || _streamSub != null;

  /// Starts recording mono 16 kHz audio (Whisper-friendly).
  Future<void> start({AudioEncoder encoder = AudioEncoder.wav}) async {
    if (_disposed) return;
    final config = RecordConfig(
      encoder: encoder,
      numChannels: 1,
      sampleRate: 16000,
      bitRate: 128000,
    );
    if (kIsWeb) {
      _chunks.clear();
      final stream = await _recorder.startStream(config);
      _streamSub = stream.listen((data) {
        _chunks.addAll(data);
      });
      return;
    }
    final dir = await getTemporaryDirectory();
    _filePath =
        '${dir.path}${Platform.pathSeparator}voice_'
        '${DateTime.now().millisecondsSinceEpoch}.wav';
    await _recorder.start(config, path: _filePath!);
  }

  /// Stops recording and returns the raw audio bytes, or `null` if nothing
  /// was recording.
  Future<Uint8List?> stop() async {
    if (_disposed) return null;
    if (kIsWeb) {
      await _streamSub?.cancel();
      _streamSub = null;
      try {
        await _recorder.stop();
      } catch (_) {
        // The stream may already be closed; ignore.
      }
      final bytes = _chunks.isNotEmpty
          ? Uint8List.fromList(_chunks)
          : null;
      _chunks.clear();
      return bytes;
    }
    if (_filePath == null) return null;
    try {
      await _recorder.stop();
      final bytes = File(_filePath!).readAsBytesSync();
      try {
        await File(_filePath!).delete();
      } catch (_) {
        // Ignore cleanup failures.
      }
      return bytes;
    } finally {
      _filePath = null;
    }
  }

  /// Cancels the recording without keeping any data.
  Future<void> cancel() async {
    if (_disposed) return;
    if (kIsWeb) {
      await _streamSub?.cancel();
      _streamSub = null;
      _chunks.clear();
    }
    try {
      await _recorder.cancel();
    } catch (_) {
      // Ignore.
    } finally {
      _filePath = null;
    }
  }

  /// Releases the platform recorder.
  Future<void> dispose() async {
    _disposed = true;
    await cancel();
  }
}
