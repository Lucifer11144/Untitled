import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show AssetBundle, rootBundle;

import 'package:voyager/core/models/search_place.dart';
import 'package:voyager/core/services/fuzzy_search.dart';

/// Compact row payload produced by `scripts/build_tn_places.py`.
///
/// The asset is an array-of-arrays (see the script's docstring), which keeps
/// the file at ~3 MB for ~43k places instead of ~8 MB of keyed JSON.
class TnPlacesData {
  const TnPlacesData(this.places, this.keys, this.importance);

  static const TnPlacesData empty = TnPlacesData([], [], []);

  final List<SearchPlace> places;

  /// Pre-normalized searchable text per row (`' chennai சென்னை chennai city '`).
  final List<String> keys;

  /// 0..1 importance derived from population, used as a ranking tiebreak.
  final List<double> importance;

  bool get isEmpty => places.isEmpty;
}

/// Parses the bundled Tamil Nadu dataset. Top-level so it can run inside
/// [compute] on a background isolate (inline on web, where isolates are
/// unavailable).
TnPlacesData parseTnPlaces(String raw) {
  final Object? decoded;
  try {
    decoded = jsonDecode(raw);
  } catch (_) {
    return TnPlacesData.empty;
  }
  if (decoded is! Map) return TnPlacesData.empty;
  final rows = decoded['places'];
  if (rows is! List) return TnPlacesData.empty;

  final places = <SearchPlace>[];
  final keys = <String>[];
  final importance = <double>[];

  final meta = decoded['meta'];
  final categories = _stringTable(meta, 'categories');
  final districts = _stringTable(meta, 'districts');
  final sources = _stringTable(meta, 'sources');

  for (final row in rows) {
    if (row is! List || row.length < 8) continue;
    final name = (row[0] as String?)?.trim() ?? '';
    final lat = (row[1] as num?)?.toDouble();
    final lon = (row[2] as num?)?.toDouble();
    if (name.isEmpty || lat == null || lon == null) continue;

    final category = _resolve(categories, row[3], 'Place');
    final district = _resolve(districts, row[4], '');
    final population = (row[5] as num?)?.toInt() ?? 0;
    final altNames = row[6] is List
        ? (row[6] as List).whereType<String>().toList(growable: false)
        : const <String>[];
    final source = _resolve(sources, row[7], 'geonames');

    places.add(
      SearchPlace(
        name: name,
        subtitle: district.isEmpty ? 'Tamil Nadu' : '$district, Tamil Nadu',
        categoryLabel: category,
        latitude: lat,
        longitude: lon,
        altName: altNames.join(' '),
        city: district,
        poiClass: source,
        population: population,
        source: SearchSource.local,
      ),
    );
    keys.add(indexKey(name, altNames, district, category));
    importance.add(importanceOf(population));
  }

  return TnPlacesData(places, keys, importance);
}

List<String> _stringTable(Object? meta, String key) {
  if (meta is! Map) return const [];
  final value = meta[key];
  if (value is! List) return const [];
  return [
    for (final entry in value) entry?.toString() ?? '',
  ];
}

/// Rows hold an integer index into a `meta` table; legacy plain strings are
/// accepted too so old/hand-written files still parse.
String _resolve(List<String> table, Object? value, String fallback) {
  if (value is num) {
    final index = value.toInt();
    return index >= 0 && index < table.length ? table[index] : fallback;
  }
  if (value is String) return value.trim();
  return fallback;
}

/// Normalizes text for prefix matching while keeping Tamil code points.
String normalizeIndexText(String input) {
  final buffer = StringBuffer();
  for (final rune in input.toLowerCase().runes) {
    if (_isWordRune(rune)) {
      buffer.writeCharCode(rune);
    } else {
      buffer.write(' ');
    }
  }
  return buffer.toString().replaceAll(_whitespace, ' ').trim();
}

final RegExp _whitespace = RegExp(r'\s+');

bool _isWordRune(int rune) =>
    (rune >= 0x61 && rune <= 0x7A) || // a-z
    (rune >= 0x30 && rune <= 0x39) || // 0-9
    (rune >= 0x0B80 && rune <= 0x0BFF) || // Tamil
    (rune >= 0xC0 && rune <= 0x24F); // Latin-1 / Latin Extended

/// `' name alt alt district category '` - every word start is matchable with
/// `key.contains(' $token')`.
String indexKey(
  String name,
  List<String> altNames,
  String district,
  String category,
) {
  final parts = <String>[
    normalizeIndexText(name),
    for (final alt in altNames) normalizeIndexText(alt),
    normalizeIndexText(district),
    normalizeIndexText(category),
  ].where((part) => part.isNotEmpty);
  return ' ${parts.join(' ')} ';
}

/// log10(population) scaled to 0..1; 4.7M (Chennai) -> ~0.95, village -> ~0.3.
double importanceOf(int population) {
  if (population <= 0) return 0;
  return (math.log(population + 1) / math.log(10) / 7.0).clamp(0.0, 1.0);
}

/// Offline-first Tamil Nadu place index.
///
/// Loaded once from the bundled asset, off the UI thread, and never blocks the
/// first frame. Searches are a bounded prefix scan over pre-normalized strings,
/// so a keystroke costs a few milliseconds even for 43k rows.
class TnPlacesStore extends ChangeNotifier {
  TnPlacesStore({this._bundle, this._assetPath = defaultAssetPath});

  @visibleForTesting
  TnPlacesStore.fromData(TnPlacesData data)
    : _bundle = null,
      _assetPath = defaultAssetPath {
    _places = data.places;
    _keys = data.keys;
    _importance = data.importance;
    _ready = true;
  }

  static const String defaultAssetPath = 'assets/data/tn_places.json';

  /// Stop scanning once this many matches are found; the dataset is sorted by
  /// importance, so the first hits are the ones worth ranking.
  static const int _candidateCap = 250;

  final AssetBundle? _bundle;
  final String _assetPath;

  List<SearchPlace> _places = const [];
  List<String> _keys = const [];
  List<double> _importance = const [];
  bool _ready = false;
  bool _loading = false;
  Object? _error;

  bool get ready => _ready;
  bool get loading => _loading;
  int get count => _places.length;
  Object? get error => _error;

  /// Loads and parses the asset. Safe to call more than once; a failure is
  /// recorded and leaves the index empty so live search still works.
  Future<void> load() async {
    if (_ready || _loading) return;
    _loading = true;
    notifyListeners();
    try {
      final raw = await (_bundle ?? rootBundle).loadString(_assetPath);
      final data = await compute(parseTnPlaces, raw);
      _places = data.places;
      _keys = data.keys;
      _importance = data.importance;
      _error = null;
    } catch (error) {
      _error = error;
      _places = const [];
      _keys = const [];
      _importance = const [];
    } finally {
      _ready = true;
      _loading = false;
      notifyListeners();
    }
  }

  /// Ranks offline matches for [query]. Returns an empty list until [load]
  /// completes, or when the query has no prefix match.
  List<SearchPlace> search(
    String query, {
    int limit = 10,
    double? refLat,
    double? refLon,
  }) {
    if (!_ready || _places.isEmpty) return const [];
    final tokens = normalizeIndexText(query)
        .split(' ')
        .where((token) => token.isNotEmpty)
        .toList();
    if (tokens.isEmpty) return const [];
    final full = tokens.join(' ');
    final first = tokens.first;

    final hits = <_Hit>[];
    for (var i = 0; i < _places.length; i++) {
      final score = _score(
        key: _keys[i],
        name: _places[i].name,
        full: full,
        tokens: tokens,
        first: first,
      );
      if (score <= 0) continue;

      final place = _places[i];
      double? distance;
      if (refLat != null && refLon != null) {
        distance = haversineMeters(refLat, refLon, place.latitude, place.longitude);
      }
      final proximity = distance == null
          ? 0.35
          : (1.0 / (1.0 + distance / 8000.0)).clamp(0.0, 1.0);
      hits.add(
        _Hit(
          index: i,
          distance: distance,
          rank: score * 0.65 + proximity * 0.20 + _importance[i] * 0.15,
        ),
      );
      if (hits.length >= _candidateCap) break;
    }

    if (hits.isEmpty && tokens.length == 1 && first.length >= 4) {
      _fuzzyFallback(first, refLat, refLon, hits);
    }

    if (hits.isEmpty) return const [];
    hits.sort((a, b) => b.rank.compareTo(a.rank));
    return [
      for (final hit in hits.take(limit))
        _places[hit.index].withDistance(hit.distance),
    ];
  }

  /// Typo tolerance: only runs when the prefix pass found nothing, and only
  /// against rows sharing the first two characters, so it stays cheap.
  void _fuzzyFallback(
    String token,
    double? refLat,
    double? refLon,
    List<_Hit> hits,
  ) {
    final prefix = token.substring(0, 2);
    for (var i = 0; i < _places.length; i++) {
      final key = _keys[i];
      if (!key.contains(prefix)) continue;
      final similarity = FuzzySearch.similarity(token, _places[i].name);
      if (similarity < 0.72) continue;
      final place = _places[i];
      double? distance;
      if (refLat != null && refLon != null) {
        distance = haversineMeters(
          refLat,
          refLon,
          place.latitude,
          place.longitude,
        );
      }
      hits.add(
        _Hit(
          index: i,
          distance: distance,
          rank: 0.35 + 0.3 * similarity + _importance[i] * 0.15,
        ),
      );
      if (hits.length >= 120) break;
    }
  }

  /// Prefix-oriented score. `key` words all start after a space, so
  /// `contains(' $token')` is a cheap word-prefix test.
  static double _score({
    required String key,
    required String name,
    required String full,
    required List<String> tokens,
    required String first,
  }) {
    if (key.length < 2) return 0;
    // Cheap reject before the token loop.
    if (!key.contains(' $first')) {
      // Still allow mid-word matches for longer queries ("chennai" in
      // "madraschennai" style concatenations is rare, but typo queries
      // like "chenai" should not hard-fail).
      if (first.length < 4 || !key.contains(first)) return 0;
    }

    final normalizedName = normalizeIndexText(name);
    if (normalizedName == full) return 1.0;
    if (normalizedName.startsWith(full)) return 0.94;
    if (key.startsWith(' $full')) return 0.90;
    if (key.contains(' $full')) return 0.86;

    var matched = 0;
    for (final token in tokens) {
      if (key.contains(' $token') || key.contains(token)) matched++;
    }
    if (matched == 0) return 0;
    return 0.45 + 0.35 * (matched / tokens.length);
  }
}

class _Hit {
  const _Hit({required this.index, required this.distance, required this.rank});

  final int index;
  final double? distance;
  final double rank;
}
