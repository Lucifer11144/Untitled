import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import 'package:voyager/core/config/app_config.dart';

class ModelDownloadProgress {
  const ModelDownloadProgress({
    required this.receivedBytes,
    required this.totalBytes,
  });

  final int receivedBytes;
  final int totalBytes;

  double get fraction {
    if (totalBytes <= 0) return 0;
    return (receivedBytes / totalBytes).clamp(0, 1);
  }
}

class ModelDownloadException implements Exception {
  const ModelDownloadException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Downloads the default GGUF model to app support storage. The file is real
/// and reusable; a native inference runtime is a later integration.
class ModelManager {
  Future<File> modelFile() async {
    final base = await getApplicationSupportDirectory();
    final dir = Directory('${base.path}${Platform.pathSeparator}models');
    if (!await dir.exists()) await dir.create(recursive: true);
    return File('${dir.path}${Platform.pathSeparator}qwen2.5-0.5b-instruct-q4_0.gguf');
  }

  Future<double> existingSizeMb() async {
    try {
      final file = await modelFile();
      if (!await file.exists()) return 0;
      final length = await file.length();
      return length / (1024 * 1024);
    } catch (_) {
      return 0;
    }
  }

  Stream<ModelDownloadProgress> download() async* {
    final client = http.Client();
    try {
      final request = http.Request('GET', Uri.parse(AppConfig.modelUrl));
      final response = await client.send(request);
      if (response.statusCode != 200) {
        throw ModelDownloadException(
          'The model host returned ${response.statusCode}. Try again later.',
        );
      }
      final file = await modelFile();
      final partial = File('${file.path}.part');
      final sink = partial.openWrite();
      final total = response.contentLength ?? AppConfig.modelSizeMb * 1024 * 1024;
      var received = 0;
      var lastReport = 0;
      try {
        await for (final chunk in response.stream) {
          sink.add(chunk);
          received += chunk.length;
          if (received - lastReport > 1024 * 1024) {
            lastReport = received;
            yield ModelDownloadProgress(
              receivedBytes: received,
              totalBytes: total,
            );
          }
        }
      } finally {
        await sink.flush();
        await sink.close();
      }
      if (await file.exists()) await file.delete();
      await partial.rename(file.path);
      yield ModelDownloadProgress(
        receivedBytes: received,
        totalBytes: total,
      );
    } on ModelDownloadException {
      rethrow;
    } catch (error) {
      throw ModelDownloadException(
        'The download could not finish. Check your connection and try again. '
        '($error)',
      );
    } finally {
      client.close();
    }
  }

  Future<void> delete() async {
    final file = await modelFile();
    if (await file.exists()) await file.delete();
    final partial = File('${file.path}.part');
    if (await partial.exists()) await partial.delete();
  }
}
