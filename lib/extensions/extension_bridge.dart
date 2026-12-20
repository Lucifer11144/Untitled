import 'dart:async';

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/services.dart';

import 'package:voyager/extensions/extension_models.dart';

/// Thin Dart facade over the native extension host.
///
/// The host (and therefore both platform channels) is only registered by
/// `MainActivity` on Android. On every other target (Web, desktop, iOS) the
/// bridge short-circuits and returns an empty/unsupported state instead of
/// letting a [MissingPluginException] escape.
class ExtensionBridge {
  ExtensionBridge._();

  static const _methods = MethodChannel('com.jigyasa.app/extensions');
  static const _events = EventChannel('com.jigyasa.app/extensions/events');

  static bool get _isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static const ExtensionState _unsupported = ExtensionState();

  /// Stream of host state snapshots.
  ///
  /// On non-Android targets this is an empty stream: there is no native host
  /// to listen to, so no channel subscription is ever created.
  static Stream<ExtensionState> get states {
    if (!_isSupported) return const Stream<ExtensionState>.empty();
    return _events
        .receiveBroadcastStream()
        .where((event) => event is Map)
        .map((event) =>
            ExtensionState.fromMap((event as Map).cast<dynamic, dynamic>()));
  }

  static Future<ExtensionState> getState() async {
    if (!_isSupported) return _unsupported;
    return ExtensionState.fromMap(
      _map(await _methods.invokeMethod<Object?>('getState')),
    );
  }

  static Future<ExtensionState> refresh() async {
    if (!_isSupported) return _unsupported;
    return ExtensionState.fromMap(
      _map(await _methods.invokeMethod<Object?>('refresh')),
    );
  }

  static Future<ExtensionState> reloadExtensions() async {
    if (!_isSupported) return _unsupported;
    return ExtensionState.fromMap(
      _map(await _methods.invokeMethod<Object?>('reload')),
    );
  }

  static Future<ExtensionState> addRepository(
    String url,
    String signerSha256,
  ) async {
    if (!_isSupported) return _unsupported;
    return ExtensionState.fromMap(_map(await _methods.invokeMethod<Object?>(
      'addRepository',
      {'url': url, 'signerSha256': signerSha256},
    )));
  }

  static Future<ExtensionState> removeRepository(String url) async {
    if (!_isSupported) return _unsupported;
    return ExtensionState.fromMap(_map(await _methods.invokeMethod<Object?>(
      'removeRepository',
      {'url': url},
    )));
  }

  static Future<ExtensionState> install(String packageName) async {
    if (!_isSupported) return _unsupported;
    return ExtensionState.fromMap(_map(await _methods.invokeMethod<Object?>(
      'install',
      {'pkg': packageName},
    )));
  }

  static Future<ExtensionState> uninstall(String id) async {
    if (!_isSupported) return _unsupported;
    return ExtensionState.fromMap(_map(await _methods.invokeMethod<Object?>(
      'uninstall',
      {'id': id},
    )));
  }

  static Future<List<TransitRecord>> search(
    String extensionId,
    String query, {
    Map<String, String> config = const {},
  }) async {
    if (!_isSupported) return const [];
    return _records(await _methods.invokeMethod<Object?>(
      'search',
      {'id': extensionId, 'query': query, 'config': config},
    ));
  }

  static Future<TransitRecord?> fetchDetails(
    String extensionId,
    String itemId, {
    Map<String, String> config = const {},
  }) async {
    if (!_isSupported) return null;
    final result = _checkedMap(await _methods.invokeMethod<Object?>(
      'fetchDetails',
      {'id': extensionId, 'itemId': itemId, 'config': config},
    ));
    final data = result['data'];
    return data is Map ? TransitRecord.fromMap(data) : null;
  }

  static Future<List<TransitRecord>> fetchItems(
    String extensionId,
    String itemId, {
    Map<String, String> config = const {},
  }) async {
    if (!_isSupported) return const [];
    return _records(await _methods.invokeMethod<Object?>(
      'fetchItems',
      {'id': extensionId, 'itemId': itemId, 'config': config},
    ));
  }

  static List<TransitRecord> _records(Object? raw) {
    final data = _checkedMap(raw)['data'];
    if (data is! List) return const [];
    return data
        .whereType<Map>()
        .map(TransitRecord.fromMap)
        .toList(growable: false);
  }

  /// Surfaces native `ExtensionResult.Failure` messages instead of treating
  /// them as an empty result list.
  static Map<dynamic, dynamic> _checkedMap(Object? raw) {
    final map = _map(raw);
    if (map['success'] == false) {
      final error = map['error'];
      final message = error is Map ? error['message']?.toString().trim() : null;
      throw Exception(
        message == null || message.isEmpty
            ? 'Extension request failed.'
            : message,
      );
    }
    return map;
  }

  static Map<dynamic, dynamic> _map(Object? value) =>
      value is Map ? value.cast<dynamic, dynamic>() : const {};
}
