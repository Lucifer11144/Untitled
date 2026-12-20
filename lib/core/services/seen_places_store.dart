import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'package:voyager/core/models/search_place.dart';

/// Persistent lightweight cache of places the user has seen or tapped.
///
/// Stored under `untitled.seenPlaces.v1` in SharedPreferences, capped at 300
/// entries and pruned to a 30-day window. No new dependency.
class SeenPlacesStore {
  SeenPlacesStore(this._prefs);

  static const _storageKey = 'untitled.seenPlaces.v1';
  static const int _maxEntries = 300;
  static const Duration _maxAge = Duration(days: 30);

  final SharedPreferences _prefs;

  List<Map<String, dynamic>> _readRaw() {
    final value = _prefs.getString(_storageKey);
    if (value == null) return <Map<String, dynamic>>[];
    try {
      final decoded = jsonDecode(value) as List?;
      if (decoded == null) return <Map<String, dynamic>>[];
      return List<Map<String, dynamic>>.from(
        decoded.cast<Map<String, dynamic>>(),
      );
    } catch (_) {
      return <Map<String, dynamic>>[];
    }
  }

  Future<void> _writeRaw(List<Map<String, dynamic>> entries) async {
    await _prefs.setString(_storageKey, jsonEncode(entries));
  }

  /// Call once on startup; prunes stale entries and re-sorts by recency.
  Future<void> prune() async {
    final entries = _readRaw();
    final now = DateTime.now().millisecondsSinceEpoch;
    final cutoff = now - _maxAge.inMilliseconds;
    final kept = entries
        .where((e) {
          final ts = (e['ts'] as num?) ?? 0;
          return ts >= cutoff;
        })
        .take(_maxEntries)
        .toList();
    if (kept.length != entries.length) {
      await _writeRaw(kept);
    }
  }

  /// All cached places as [SearchPlace]s (no distances stamped).
  List<SearchPlace> get cachedPlaces {
    final entries = _readRaw();
    return entries.map((e) => SearchPlace.fromJson(e)).toList();
  }

  /// Records one place (upserts by osmId, else by name+coords).
  Future<void> record(SearchPlace place) async {
    final entries = _readRaw();
    final now = DateTime.now().millisecondsSinceEpoch;
    final json = place.toJson()
      ..['ts'] = now
      ..['source'] = SearchSource.cache.name;

    int? replaceAt;
    for (var i = 0; i < entries.length; i++) {
      final e = entries[i];
      if (e['osmId'] != null && e['osmId'] == place.osmId) {
        replaceAt = i;
        break;
      }
      if (e['name'] == place.name &&
          (e['latitude'] as num?)?.toDouble() == place.latitude &&
          (e['longitude'] as num?)?.toDouble() == place.longitude) {
        replaceAt = i;
      }
    }

    if (replaceAt != null) {
      entries[replaceAt] = json;
    } else {
      entries.add(json);
      entries.sort((a, b) {
        final ta = (a['ts'] as num?) ?? 0;
        final tb = (b['ts'] as num?) ?? 0;
        return tb.compareTo(ta);
      });
      if (entries.length > _maxEntries) entries.length = _maxEntries;
    }

    await _writeRaw(entries);
  }

  /// Records multiple places (e.g. after a live search lands).
  Future<void> recordAll(Iterable<SearchPlace> places) async {
    for (final place in places) {
      await record(place);
    }
  }

  /// Clears all cached seen places.
  Future<void> clear() async {
    await _prefs.remove(_storageKey);
  }
}

