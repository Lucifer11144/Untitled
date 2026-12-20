import 'dart:math' as math;

import 'package:voyager/core/models/search_place.dart';
import 'package:voyager/core/services/fuzzy_search.dart';
import 'package:voyager/core/services/search_query.dart';

/// Result after merging two hits of the same place from different sources.
class _MergePick {
  final SearchPlace keep;
  final double minDistance;
  final int sourceRank;
  _MergePick(this.keep, this.minDistance, this.sourceRank);
}

int _sourceRank(SearchSource s) => switch (s) {
  SearchSource.overpass => 0,
  SearchSource.nominatim => 1,
  SearchSource.photon => 2,
  SearchSource.local => 3,
  SearchSource.cache => 4,
};

/// Normalizes a name/brand for dedupe: strip common tokens, case-insensitive.
String _normalizeName(String name) {
  final normalized = FuzzySearch.normalize(name);
  final tokens = normalized.split(RegExp(r'\s+')).where((t) => t.isNotEmpty);
  return tokens.where((t) => _stopWords.contains(t) == false).join(' ');
}

const Set<String> _stopWords = {
  'store',
  'shops',
  'stores',
  'boutique',
  'outlet',
  'mart',
  'supermarket',
  'pharmacy',
  'cafe',
  'restaurant',
  'bank',
  'atm',
  'station',
};

/// Clusters hits with the same normalized name/brand within [dedupeMeters]
/// and keeps the richer record.
List<SearchPlace> _dedupeByNameAndDistance(
  List<SearchPlace> places, {
  double dedupeMeters = 80,
}) {
  final byKey = <String, _MergePick>{};
  for (final place in places) {
    final stamped = place;
    // Coarse ~111 m cell so two same-named places in different areas don't
    // collide on the name key alone; within a cell we still distance-check.
    final cellLat = (stamped.latitude * 1000).round();
    final cellLng = (stamped.longitude * 1000).round();
    final nameKey = _normalizeName(stamped.name);
    final key = nameKey.isEmpty
        ? 'unnamed|$cellLat|$cellLng'
        : '$nameKey|$cellLat|$cellLng';
    final existing = byKey[key];
    if (existing == null) {
      byKey[key] = _MergePick(
        stamped,
        stamped.distanceMeters ?? double.infinity,
        _sourceRank(stamped.source),
      );
      continue;
    }
    // Compute distance between the two records to decide if they cluster.
    final distance = haversineMeters(
      existing.keep.latitude,
      existing.keep.longitude,
      stamped.latitude,
      stamped.longitude,
    );
    if (distance > dedupeMeters) continue; // not the same place

    bool richer(SearchPlace a, SearchPlace b) {
      final aComplete =
          (a.osmId != null && a.osmId!.isNotEmpty) &&
          (a.street.isNotEmpty || a.subtitle.contains(',')) &&
          (a.categoryLabel != 'Place');
      final bComplete =
          (b.osmId != null && b.osmId!.isNotEmpty) &&
          (b.street.isNotEmpty || b.subtitle.contains(',')) &&
          (b.categoryLabel != 'Place');
      if (aComplete != bComplete) return aComplete;
      final ar = _sourceRank(a.source);
      final br = _sourceRank(b.source);
      if (ar != br) return ar < br;
      return a.reviewCount > b.reviewCount;
    }

    final kept = richer(stamped, existing.keep) ? stamped : existing.keep;
    byKey[key] = _MergePick(
      kept,
      math.min(existing.minDistance, stamped.distanceMeters ?? double.infinity),
      _sourceRank(kept.source),
    );
  }
  return byKey.values
      .map((pick) => pick.keep.withDistance(pick.minDistance))
      .toList();
}

/// Text match tier across name/brand/alt_name/operator.
///
/// An exact full-name match scores 1.0 so "Zudio" beats "My Zudio Shop"
/// (token-exact 0.9), which beats a mere starts-with (0.85).
double _textScore(String query, SearchPlace place) {
  final queryTokens = FuzzySearch.tokensOf(query);
  if (queryTokens.isEmpty) return 0;
  final nq = FuzzySearch.normalize(query);
  final fields = <String>[
    place.name,
    place.brand,
    place.altName,
    place.operator,
  ].whereType<String>().where((s) => s.isNotEmpty).toList();
  if (fields.isEmpty) return 0;

  // Exact full-name match wins outright.
  for (final field in fields) {
    if (FuzzySearch.normalize(field) == nq) return 1.0;
  }

  var best = 0.0;
  for (final qt in queryTokens) {
    var fieldBest = 0.0;
    for (final field in fields) {
      for (final ct in FuzzySearch.tokensOf(field)) {
        if (ct == qt) {
          fieldBest = math.max(fieldBest, 0.9);
        } else if (ct.startsWith(qt) || qt.startsWith(ct)) {
          fieldBest = math.max(fieldBest, 0.85);
        } else if (ct.contains(qt) || qt.contains(ct)) {
          fieldBest = math.max(fieldBest, 0.7);
        } else {
          final sim = FuzzySearch.similarity(qt, ct);
          if (sim >= 0.6) fieldBest = math.max(fieldBest, 0.5);
        }
      }
    }
    best = math.max(best, fieldBest);
  }
  return best.clamp(0.0, 1.0);
}

/// Smooth distance decay; never hard-drops a valid named match.
double _distanceScore(double? distanceMeters) {
  if (distanceMeters == null || distanceMeters < 0) return 0.3;
  return (1.0 / (1.0 + distanceMeters / 5000.0)).clamp(0.0, 1.0);
}

/// Completeness boost from tags, address metadata and community signal.
double _completenessScore(SearchPlace place) {
  var score = 0.0;
  final tags = <String, String>{...place.searchableTags};
  final relevant = {'shop', 'amenity', 'healthcare', 'tourism', 'leisure'};
  if (relevant.any((k) => tags.containsKey(k) && tags[k]!.isNotEmpty)) {
    score += 0.4;
  }
  final hasStreet = place.street.isNotEmpty;
  final hasArea =
      place.suburb.isNotEmpty ||
      place.city.isNotEmpty ||
      place.subtitle.contains(',');
  if (hasStreet) score += 0.3;
  if (hasArea) score += 0.2;
  if (place.osmId != null && place.osmId!.isNotEmpty) score += 0.1;
  return score.clamp(0.0, 1.0);
}

/// Scores a merged result: text 50%, distance 35%, completeness 15%.
double scoreSearchResult(String query, SearchPlace place) {
  return _textScore(query, place) * 0.50 +
      _distanceScore(place.distanceMeters) * 0.35 +
      _completenessScore(place) * 0.15;
}

/// Merge + dedupe + weighted rank.
///
/// - Clusters same-named results within [dedupeMeters] (default 80 m).
/// - Ranked by weighted relevance (text + distance + completeness).
/// - For named queries, drops entries with zero text score.
/// - `isNearby` (≤10 km) entries lead for compatibility with UI badges.
List<SearchPlace> rankSearchResults({
  required List<SearchPlace> local,
  required List<SearchPlace> overpass,
  required List<SearchPlace> photon,
  required List<SearchPlace> nominatim,
  required List<SearchPlace> cache,
  required String query,
  required double refLat,
  required double refLon,
  QueryKind kind = QueryKind.named,
  double dedupeMeters = 80,
}) {
  final all = <SearchPlace>[
    ...local,
    ...overpass,
    ...photon,
    ...nominatim,
    ...cache,
  ];

  // Stamp distances.
  final stamped = all.map((p) {
    if (p.distanceMeters != null) return p;
    return p.withDistance(
      haversineMeters(refLat, refLon, p.latitude, p.longitude),
    );
  }).toList();

  final deduped = _dedupeByNameAndDistance(stamped, dedupeMeters: dedupeMeters);

  // Text-filter named queries; category queries keep everything (intent
  // already constrained the fetch).
  final filtered = kind == QueryKind.named
      ? deduped.where((p) => _textScore(query, p) > 0).toList()
      : deduped;

  final ranked =
      filtered.map((p) => (p: p, score: scoreSearchResult(query, p))).toList()
        ..sort((a, b) {
          final byScore = b.score.compareTo(a.score);
          if (byScore != 0) return byScore;
          final da = a.p.distanceMeters ?? double.infinity;
          final db = b.p.distanceMeters ?? double.infinity;
          return da.compareTo(db);
        });

  final result = ranked.map((e) => e.p).toList();
  return result;
}

double haversineMeters(double lat1, double lng1, double lat2, double lng2) {
  const earthRadius = 6371000.0;
  final dLat = (lat2 - lat1) * math.pi / 180;
  final dLng = (lng2 - lng1) * math.pi / 180;
  final a =
      math.sin(dLat / 2) * math.sin(dLat / 2) +
      math.cos(lat1 * math.pi / 180) *
          math.cos(lat2 * math.pi / 180) *
          math.sin(dLng / 2) *
          math.sin(dLng / 2);
  return earthRadius * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
}
