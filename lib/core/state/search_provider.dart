import 'package:flutter/foundation.dart';

import 'package:voyager/core/models/search_place.dart';
import 'package:voyager/core/services/fuzzy_search.dart';
import 'package:voyager/core/services/hybrid_search_service.dart';
import 'package:voyager/core/services/search_query.dart';

/// Search-dropdown state: instant local fuzzy hits first, then the
/// merged Overpass + Photon (+ Nominatim fallback) results when they land.
/// The reference point is the user's GPS fix when available, else the
/// current map centre.
class SearchProvider extends ChangeNotifier {
  SearchProvider(this._hybrid, {required this.referenceOf});

  final HybridSearchService _hybrid;

  /// Returns (lat, lon) of GPS fix or map centre.
  final ({double lat, double lon}) Function() referenceOf;

  String _query = '';
  String _lastQuery = '';
  List<SearchPlace> _results = const [];
  bool _loading = false;
  SearchIntent? _intent;
  QueryKind _kind = QueryKind.named;
  String? _correctedHint;
  int _generation = 0;
  ({double lat, double lon})? _lastCenter;

  /// Last executed query (kept so "Search this area" can re-run it).
  /// Survives result selection so panning away can re-search the same term.
  String get lastQuery => _lastQuery;

  /// Last centre used for the query.
  ({double lat, double lon})? get lastCenter => _lastCenter;

  String get query => _query;
  List<SearchPlace> get results => _results;
  bool get loading => _loading;
  SearchIntent? get intent => _intent;
  QueryKind get kind => _kind;
  String? get correctedHint => _correctedHint;
  bool get hasQuery => _query.trim().isNotEmpty;

  Future<void> onQueryChanged(String value) async {
    final generation = ++_generation;
    _query = value;
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      _results = const [];
      _loading = false;
      _intent = null;
      _kind = QueryKind.named;
      _correctedHint = null;
      notifyListeners();
      return;
    }
    _lastQuery = trimmed;
    _lastCenter = null; // will be stamped below with the reference point

    final correction = FuzzySearch.correctQuery(trimmed);
    _intent = FuzzySearch.detectIntent(correction.corrected);
    _kind = classifyQuery(trimmed, intent: _intent);
    _correctedHint =
        correction.changed &&
            correction.corrected.toLowerCase() != trimmed.toLowerCase()
        ? 'Showing nearby results for "${correction.corrected}"'
        : null;

    // Instant local fuzzy suggestions while the APIs run.
    final ref = referenceOf();
    final local = _hybrid.instantLocal(trimmed, ref.lat, ref.lon);
    _results = local;
    _loading = true;
    notifyListeners();

    final merged = await _hybrid.search(
      trimmed,
      refLat: ref.lat,
      refLon: ref.lon,
      intent: _intent,
    );
    if (generation != _generation) return; // stale (AbortController-style)
    _results = merged;
    _loading = false;
    notifyListeners();
  }

  /// Re-run the last query around a new map centre ("Search this area").
  Future<void> searchHere(double lat, double lon) async {
    if (_query.trim().isEmpty) return;
    final generation = ++_generation;
    _lastCenter = (lat: lat, lon: lon);
    final merged = await _hybrid.search(
      _query,
      refLat: lat,
      refLon: lon,
      intent: _intent,
    );
    if (generation != _generation) return;
    _results = merged;
    _loading = false;
    notifyListeners();
  }

  /// Instant offline results for a query (bundled + seen cache), no network.
  List<SearchPlace> instant(String query) {
    return _hybrid.instantLocal(query, referenceOf().lat, referenceOf().lon);
  }

  /// Records a place the user tapped (search result or pin) so it appears
  /// instantly on the next keystroke.
  void recordSeen(SearchPlace place) {
    _hybrid.seenPlaces?.record(place);
  }

  void clear() {
    _generation++;
    _hybrid.cancelInFlight();
    _query = '';
    _results = const [];
    _loading = false;
    _intent = null;
    _kind = QueryKind.named;
    _correctedHint = null;
    notifyListeners();
  }
}
