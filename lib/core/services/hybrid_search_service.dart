import 'dart:convert';

import 'package:http/http.dart' as http;

import 'package:voyager/core/models/search_place.dart';
import 'package:voyager/core/services/fuzzy_search.dart';
import 'package:voyager/core/services/places_firebase_service.dart';
import 'package:voyager/core/services/search_query.dart';
import 'package:voyager/core/services/search_ranking.dart' hide haversineMeters;
import 'package:voyager/core/services/seen_places_store.dart';
import 'package:voyager/core/services/tn_places_store.dart';

/// Common POI categories for nearby-place discovery. Each maps an OSM
/// Overpass filter to a human-readable label so users can filter what they
/// want to see around them (shops, theatres, cafes, pharmacies, etc.).
class NearbyCategory {
  const NearbyCategory({
    required this.label,
    required this.overpassFilter,
    this.iconName = 'place',
  });

  final String label;
  final String overpassFilter; // raw Overpass node/way/relation filter
  final String iconName; // Material icon name, resolved by UI layer

  /// All available categories, ordered by typical relevance.
  static final List<NearbyCategory> all = [
    NearbyCategory(
      label: 'Shops',
      overpassFilter: SearchIntent.grocery.overpassFilter,
    ),
    NearbyCategory(
      label: 'Cafes',
      overpassFilter: SearchIntent.coffee.overpassFilter,
    ),
    NearbyCategory(
      label: 'Restaurants',
      overpassFilter: SearchIntent.food.overpassFilter,
    ),
    NearbyCategory(
      label: 'Pharmacies',
      overpassFilter: SearchIntent.pharmacy.overpassFilter,
    ),
    NearbyCategory(
      label: 'Parks',
      overpassFilter: SearchIntent.parks.overpassFilter,
    ),
    NearbyCategory(
      label: 'Theatres',
      overpassFilter:
          'nwr["tourism"~"theatre|cinema|theme_park|attraction"];'
          'nwr["leisure"~"stadium|nightclub|adult_gaming_centre"];',
    ),
    NearbyCategory(
      label: 'Fuel & EV',
      overpassFilter: SearchIntent.fuel.overpassFilter,
    ),
    NearbyCategory(
      label: 'ATM & Bank',
      overpassFilter: SearchIntent.atm.overpassFilter,
    ),
    NearbyCategory(
      label: 'Salon',
      overpassFilter: SearchIntent.salon.overpassFilter,
    ),
    NearbyCategory(
      label: 'Gym',
      overpassFilter: SearchIntent.gym.overpassFilter,
    ),
  ];

  /// Finds a category by its display label.
  static NearbyCategory? byLabel(String label) {
    try {
      return all.firstWhere((c) => c.label.toLowerCase() == label.toLowerCase());
    } catch (_) {
      return null;
    }
  }
}

/// Bundled offline dataset for instant fuzzy suggestions (same London
/// places the app shipped with; enriched with cuisine/brand/street tags).
const localDatasetTemplates = <SearchPlace>[
  SearchPlace(
    name: 'The British Museum',
    subtitle: 'Great Russell Street',
    categoryLabel: 'Culture',
    latitude: 51.5194,
    longitude: -0.1270,
    street: 'Great Russell Street',
    cuisine: 'museum',
    brand: 'British Museum',
    poiClass: 'tourism',
  ),
  SearchPlace(
    name: 'Soho Square',
    subtitle: 'Soho',
    categoryLabel: 'Parks',
    latitude: 51.5153,
    longitude: -0.1322,
    street: 'Soho Square',
    cuisine: 'park',
    poiClass: 'leisure',
  ),
  SearchPlace(
    name: "King's Cross Station",
    subtitle: 'Euston Road',
    categoryLabel: 'Transit',
    latitude: 51.5308,
    longitude: -0.1238,
    street: 'Euston Road',
    poiClass: 'railway',
  ),
  SearchPlace(
    name: 'Tate Modern',
    subtitle: 'Bankside',
    categoryLabel: 'Culture',
    latitude: 51.5076,
    longitude: -0.0994,
    street: 'Bankside',
    cuisine: 'gallery museum',
    poiClass: 'tourism',
  ),
  SearchPlace(
    name: 'Hyde Park',
    subtitle: 'Serpentine Road',
    categoryLabel: 'Parks',
    latitude: 51.5073,
    longitude: -0.1657,
    street: 'Serpentine Road',
    cuisine: 'park garden',
    poiClass: 'leisure',
  ),
  SearchPlace(
    name: 'Granary Square',
    subtitle: "King's Cross",
    categoryLabel: 'Food',
    latitude: 51.5355,
    longitude: -0.1255,
    street: 'Granary Square',
    cuisine: 'restaurant cafe',
    poiClass: 'amenity',
  ),
  SearchPlace(
    name: 'Royal National Theatre',
    subtitle: 'South Bank',
    categoryLabel: 'Culture',
    latitude: 51.5072,
    longitude: -0.1140,
    street: 'South Bank',
    poiClass: 'tourism',
  ),
  SearchPlace(
    name: 'Covent Garden',
    subtitle: 'Covent Garden',
    categoryLabel: 'Food',
    latitude: 51.5117,
    longitude: -0.1240,
    street: 'Covent Garden',
    cuisine: 'restaurant bakery cafe',
    poiClass: 'amenity',
  ),
];

/// Location-biased hybrid search:
///  1. Local fuzzy match + seen-places cache (instant).
///  2. Overpass radius query (12 km named / 5 km category).
///  3. Photon geocoding biased toward the reference point.
///  4. Nominatim fallback when live results are thin for a named query.
///
/// Results are merged, de-duplicated by name+80 m, ranked with weighted
/// relevance (text 50% + distance 35% + completeness 15%), and enriched
/// with Firestore ratings when available. Stale generations are discarded
/// (AbortController analogue: each new search supersedes the previous one).
class HybridSearchService {
  HybridSearchService({
    http.Client? client,
    PlacesFirebaseService? placesFirebase,
    this._seenPlaces,
    this._tnPlaces,
  }) : _client = client ?? http.Client(),
       _placesFirebase = placesFirebase ?? const PlacesFirebaseService();

  static const overpassEndpoints = <String>[
    'https://overpass-api.de/api/interpreter',
    'https://overpass.kumi.systems/api/interpreter',
    'https://z.overpass-api.de/api/interpreter',
  ];

  /// Nominatim public policy: 1 request per second. We only fall back for
  /// named queries with thin results and throttle internally.
  static const _nominatimUrl = 'https://nominatim.openstreetmap.org/search';

  final http.Client _client;
  final PlacesFirebaseService _placesFirebase;
  final SeenPlacesStore? _seenPlaces;
  final TnPlacesStore? _tnPlaces;

  /// Tamil Nadu bounding box as `minLon,minLat,maxLon,maxLat` (Photon order).
  static const String tnBbox = '76.23,8.07,80.35,13.56';

  /// Maximum instant suggestions shown while the live APIs run.
  static const int instantLimit = 15;

  /// Exposed so [SearchProvider] can read the cache without crossing privacy.
  SeenPlacesStore? get seenPlaces => _seenPlaces;
  int _generation = 0;
  DateTime? _lastNominatimAt;

  int get currentGeneration => _generation;

  void cancelInFlight() => _generation++;

  static String escapeRegex(String input) {
    return input.replaceAllMapped(
      RegExp(r'[.*+?^${}()|[\]\\]'),
      (m) => '\\${m.group(0)}',
    );
  }

  // ------------------------------------------------------------- query build

  /// Builds the Overpass query for [query], choosing named vs category shape
  /// automatically based on [classifyQuery].
  static String buildOverpassQuery({
    required String query,
    required double lat,
    required double lon,
    SearchIntent? intent,
    double radiusMeters = 5000,
  }) {
    final kind = classifyQuery(query, intent: intent);
    switch (kind) {
      case QueryKind.named:
        return buildNamedOverpassQuery(
          query: query,
          lat: lat,
          lon: lon,
          radiusMeters: 12000,
        );
      case QueryKind.category:
        return buildCategoryOverpassQuery(
          lat: lat,
          lon: lon,
          intent: intent!,
          radiusMeters: radiusMeters,
        );
    }
  }

  /// The resolved kind for [query] (exposed for callers/tests).
  static QueryKind classify(String query, {SearchIntent? intent}) =>
      classifyQuery(query, intent: intent);

  static String buildPhotonUrl({
    required String query,
    required double lat,
    required double lon,
    int limit = 15,
  }) {
    return Uri.parse('https://photon.komoot.io/api/')
        .replace(
          queryParameters: {
            'q': query,
            'lat': '$lat',
            'lon': '$lon',
            'bbox': tnBbox,
            'zoom': '14',
            'location_bias_scale': '0.2',
            'limit': '$limit',
            'lang': 'en',
          },
        )
        .toString();
  }

  // ------------------------------------------------------------- nearby places

  /// Searches for Points of Interest (POIs) near [lat]/[lon] within
  /// [radiusMeters] using the Overpass API. Returns all matching places
  /// across the requested [categories] (defaults to all categories).
  ///
  /// Results are de-duplicated by name+distance and stamped with distance
  /// from the reference point. No Photon/Nominatim calls are made — this is
  /// a pure Overpass radius scan so it stays fast and cache-friendly.
  Future<List<SearchPlace>> searchNearbyPlaces({
    required double lat,
    required double lon,
    double radiusMeters = 2000,
    List<NearbyCategory>? categories,
  }) async {
    final cats = categories ?? NearbyCategory.all;
    if (cats.isEmpty) return const [];

    final generation = ++_generation;
    bool stale() => generation != _generation;

    // Build one Overpass query per category and run them in parallel.
    final futures = <Future<List<SearchPlace>>>[];
    for (final cat in cats) {
      final around =
          'around:${radiusMeters.toInt()},${lat.toString()},${lon.toString()}';
      // Apply the around filter to each nwr/way/node selector in the filter
      // string, so multi-selector filters (e.g. theatre) all stay within radius.
      final selectors = cat.overpassFilter
          .split(';')
          .where((s) => s.trim().isNotEmpty)
          .map((s) => '${s.trim()}($around);')
          .join('\n  ');
      final query = '''
[out:json][timeout:18];
(
  $selectors
);
out center tags 40;
''';
      futures.add(
        _postOverpass(query).catchError((_) => const <SearchPlace>[]),
      );
    }

    final allResults = <SearchPlace>[];
    final results = await Future.wait(futures);
    for (final r in results) {
      if (stale()) break;
      allResults.addAll(r);
    }
    if (stale()) return const [];

    // De-duplicate by name+distance across categories.
    final deduped = <SearchPlace>[];
    final seen = <String>{};
    for (final place in allResults) {
      final key = place.dedupKey;
      if (seen.add(key)) {
        deduped.add(
          place.withDistance(
            haversineMeters(lat, lon, place.latitude, place.longitude),
          ),
        );
      }
    }

    // Sort by distance (nearest first) for nearby discovery.
    deduped.sort((a, b) {
      final da = a.distanceMeters ?? double.infinity;
      final db = b.distanceMeters ?? double.infinity;
      return da.compareTo(db);
    });

    return deduped.take(60).toList();
  }

  /// Posts an Overpass QL query and parses the result into SearchPlaces.
  Future<List<SearchPlace>> _postOverpass(String body) async {
    for (final endpoint in overpassEndpoints) {
      try {
        final response = await _client
            .post(
              Uri.parse(endpoint),
              headers: {
                'Content-Type': 'application/x-www-form-urlencoded',
                'Accept': 'application/json',
                'User-Agent': 'voyager-beta (flutter_map; nearby places)',
              },
              body: 'data=${Uri.encodeQueryComponent(body)}',
            )
            .timeout(const Duration(seconds: 18));
        if (response.statusCode != 200) continue;
        return parseOverpass(response.body, kind: QueryKind.category);
      } catch (_) {
        continue; // try the next mirror
      }
    }
    return const [];
  }

  // ------------------------------------------------------------- main entry

  /// Runs the full hybrid pipeline for [rawQuery] around a reference point.
  Future<List<SearchPlace>> search(
    String rawQuery, {
    required double refLat,
    required double refLon,
    SearchIntent? intent,
  }) async {
    final generation = ++_generation;
    final query = rawQuery.trim();
    if (query.isEmpty) return const [];

    bool stale() => generation != _generation;

    final kind = classifyQuery(query, intent: intent);

    // 1) Instant local fuzzy results (bundled dataset + seen cache).
    final local = instantLocal(query, refLat, refLon);

    // 2) Overpass + Photon in parallel.
    final overpassFuture = _overpassSearch(
      query,
      refLat,
      refLon,
      intent: intent,
      kind: kind,
    ).catchError((_) => const <SearchPlace>[]);
    final photonFuture = _photonSearch(
      query,
      refLat,
      refLon,
    ).catchError((_) => const <SearchPlace>[]);

    final overpass = await overpassFuture;
    if (stale()) return local;
    final photon = await photonFuture;
    if (stale()) return local;

    final live = [...overpass, ...photon];

    // 3) Nominatim fallback for named queries when live results are thin.
    List<SearchPlace> nominatim = const [];
    if (kind == QueryKind.named && live.length < 3 && query.length >= 3) {
      final now = DateTime.now();
      final canNominatim =
          _lastNominatimAt == null ||
          now.difference(_lastNominatimAt!) >= const Duration(seconds: 1);
      if (canNominatim) {
        _lastNominatimAt = now;
        nominatim = await _nominatimSearch(
          query,
          refLat,
          refLon,
        ).catchError((_) => const <SearchPlace>[]);
      }
    }

    var merged = rankSearchResults(
      local: local,
      overpass: overpass,
      photon: photon,
      nominatim: nominatim,
      cache: _seenPlaces?.cachedPlaces ?? const [],
      query: query,
      refLat: refLat,
      refLon: refLon,
      kind: kind,
    );

    // 4) Typo fallback: if raw results are thin, retry corrected variants.
    if (merged.length < 3) {
      final correction = FuzzySearch.correctQuery(query);
      if (correction.changed &&
          correction.corrected.toLowerCase() != query.toLowerCase()) {
        final retryKind = classifyQuery(
          correction.corrected,
          intent: FuzzySearch.detectIntent(correction.corrected) ?? intent,
        );
        final retryOverpass = await _overpassSearch(
          correction.corrected,
          refLat,
          refLon,
          intent: retryKind == QueryKind.category
              ? FuzzySearch.detectIntent(correction.corrected) ?? intent
              : null,
          kind: retryKind,
        ).catchError((_) => const <SearchPlace>[]);
        final retryPhoton = await _photonSearch(
          correction.corrected,
          refLat,
          refLon,
        ).catchError((_) => const <SearchPlace>[]);
        if (!stale()) {
          merged = rankSearchResults(
            local: [
              ...local,
              ...FuzzySearch.searchLocal(
                correction.corrected,
                localDatasetTemplates,
              ).map((p) => _stamp(p, refLat, refLon)),
            ],
            overpass: [...overpass, ...retryOverpass],
            photon: [...photon, ...retryPhoton],
            nominatim: nominatim,
            cache: _seenPlaces?.cachedPlaces ?? const [],
            query: correction.corrected,
            refLat: refLat,
            refLon: refLon,
            kind: retryKind,
          );
        }
      }
    }

    // 5) Record live results into the seen-places cache (best effort).
    if (!stale() && _seenPlaces != null && merged.isNotEmpty) {
      _seenPlaces.recordAll(merged.take(20));
    }

    // 6) Firestore ratings for the visible head of the list (best effort).
    if (!stale()) {
      merged = await _enrichRatings(merged);
    }
    return stale() ? local : merged;
  }

  /// Instant offline tier, in priority order:
  ///  1. Bundled Tamil Nadu dataset (prefix-ranked, up to 10).
  ///  2. The user's seen-places cache.
  ///  3. The tiny legacy sample set, so an empty cache still answers.
  ///
  /// Never touches the network, so it is safe to run on every keystroke.
  List<SearchPlace> instantLocal(String query, double refLat, double refLon) {
    final results = <SearchPlace>[];
    final seen = <String>{};

    void add(SearchPlace place, {double? distance}) {
      final stamped = place.withDistance(
        distance ??
            haversineMeters(refLat, refLon, place.latitude, place.longitude),
      );
      if (seen.add(stamped.dedupKey)) results.add(stamped);
    }

    final tn =
        _tnPlaces?.search(
          query,
          limit: 10,
          refLat: refLat,
          refLon: refLon,
        ) ??
        const <SearchPlace>[];
    for (final place in tn) {
      add(place, distance: place.distanceMeters);
    }

    final cached = (_seenPlaces?.cachedPlaces ?? const <SearchPlace>[]).where(
      (p) => FuzzySearch.scorePlace(query, p) >= 0.45,
    );
    for (final place in cached) {
      add(place);
    }

    for (final place in FuzzySearch.searchLocal(query, localDatasetTemplates)) {
      add(place);
    }

    return results.take(instantLimit).toList();
  }

  SearchPlace _stamp(SearchPlace place, double lat, double lon) => place
      .withDistance(haversineMeters(lat, lon, place.latitude, place.longitude));

  // ------------------------------------------------------------- Overpass

  Future<List<SearchPlace>> _overpassSearch(
    String query,
    double lat,
    double lon, {
    SearchIntent? intent,
    required QueryKind kind,
  }) async {
    final body = buildOverpassQuery(
      query: query,
      lat: lat,
      lon: lon,
      intent: kind == QueryKind.category ? intent : null,
    );
    for (final endpoint in overpassEndpoints) {
      try {
        final response = await _client
            .post(
              Uri.parse(endpoint),
              headers: {
                'Content-Type': 'application/x-www-form-urlencoded',
                'Accept': 'application/json',
                'User-Agent': 'voyager-beta (flutter_map; hybrid search)',
              },
              body: 'data=${Uri.encodeQueryComponent(body)}',
            )
            .timeout(const Duration(seconds: 18));
        if (response.statusCode != 200) continue;
        return parseOverpass(response.body, kind: kind, query: query);
      } catch (_) {
        continue; // try the next mirror
      }
    }
    return const [];
  }

  // ------------------------------------------------------------- Photon

  Future<List<SearchPlace>> _photonSearch(
    String query,
    double lat,
    double lon,
  ) async {
    try {
      final response = await _client
          .get(Uri.parse(buildPhotonUrl(query: query, lat: lat, lon: lon)))
          .timeout(const Duration(seconds: 8));
      if (response.statusCode != 200) return const [];
      return parsePhoton(response.body);
    } catch (_) {
      return const [];
    }
  }

  // ------------------------------------------------------------- Nominatim

  Future<List<SearchPlace>> _nominatimSearch(
    String query,
    double lat,
    double lon,
  ) async {
    try {
      final uri = Uri.parse(_nominatimUrl).replace(
        queryParameters: {
          'q': query,
          'format': 'jsonv2',
          'limit': '10',
          'lat': '$lat',
          'lon': '$lon',
          'accept-language': 'en',
        },
      );
      final response = await _client
          .get(
            uri,
            headers: {
              'User-Agent': 'voyager/0.1.0-beta (https://github.com/Lucifer11144/voyager)',
              'Accept-Language': 'en',
            },
          )
          .timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) return const [];
      return parseNominatim(response.body);
    } catch (_) {
      return const [];
    }
  }

  // ------------------------------------------------------------- ratings

  Future<List<SearchPlace>> _enrichRatings(List<SearchPlace> places) async {
    final ids = places.map((p) => p.osmId).whereType<String>().toList();
    if (ids.isEmpty) return places;
    final aggregates = await _placesFirebase.fetchAggregates(ids);
    if (aggregates.isEmpty) return places;
    return places.map((place) {
      final agg = aggregates[place.osmId];
      if (agg == null) return place;
      return place.withDistance(
        place.distanceMeters,
        rating: agg.avgRating,
        reviews: agg.reviewCount,
      );
    }).toList();
  }

  // ------------------------------------------------------------- parsers

  static List<SearchPlace> parseOverpass(
    String body, {
    QueryKind kind = QueryKind.named,
    String? query,
  }) {
    final decoded = jsonDecode(body);
    if (decoded is! Map) return const [];
    final elements = decoded['elements'];
    if (elements is! List) return const [];
    final results = <SearchPlace>[];
    final seen = <String>{};
    for (final element in elements) {
      if (element is! Map) continue;
      final place = _overpassElement(element);
      if (place != null && seen.add(place.dedupKey)) results.add(place);
    }
    return results;
  }

  static SearchPlace? _overpassElement(Map element) {
    final type = element['type']?.toString();
    final id = element['id'];
    if (type == null || id == null) return null;
    double? lat;
    double? lng;
    if (element['lat'] is num && element['lon'] is num) {
      lat = (element['lat'] as num).toDouble();
      lng = (element['lon'] as num).toDouble();
    } else if (element['center'] is Map) {
      final center = element['center'] as Map;
      if (center['lat'] is num && center['lon'] is num) {
        lat = (center['lat'] as num).toDouble();
        lng = (center['lon'] as num).toDouble();
      }
    }
    if (lat == null || lng == null) return null;

    final tags = <String, String>{};
    final rawTags = element['tags'];
    if (rawTags is Map) {
      rawTags.forEach((k, v) => tags[k.toString()] = v.toString());
    }

    final name = tags['name']?.trim().isNotEmpty == true
        ? tags['name']!.trim()
        : (tags['brand']?.trim().isNotEmpty == true
              ? tags['brand']!.trim()
              : 'Unnamed place');
    final category =
        tags['amenity'] ??
        tags['shop'] ??
        tags['leisure'] ??
        tags['tourism'] ??
        'Place';

    final street = [
      tags['addr:housenumber'],
      tags['addr:street'],
    ].where((s) => s?.isNotEmpty ?? false).join(' ');
    final subtitleParts = <String>[
      street,
      tags['addr:suburb'] ?? '',
      tags['addr:city'] ?? '',
    ].where((s) => s.isNotEmpty).toList();

    return SearchPlace(
      name: name,
      subtitle: subtitleParts.join(', '),
      categoryLabel: _prettifyCategory(category),
      latitude: lat,
      longitude: lng,
      osmId: '${type}_$id',
      cuisine: tags['cuisine'] ?? '',
      brand: tags['brand'] ?? '',
      street: tags['addr:street'] ?? '',
      altName: tags['alt_name'] ?? '',
      operator: tags['operator'] ?? '',
      suburb: tags['addr:suburb'] ?? '',
      city: tags['addr:city'] ?? '',
      poiClass: category,
      source: SearchSource.overpass,
    );
  }

  static String _prettifyCategory(String raw) {
    switch (raw) {
      case 'cafe':
        return 'Coffee';
      case 'restaurant':
      case 'fast_food':
      case 'bakery':
      case 'ice_cream':
        return 'Food';
      case 'park':
      case 'garden':
      case 'playground':
        return 'Parks';
      case 'museum':
      case 'gallery':
      case 'attraction':
        return 'Culture';
      case 'clothes':
      case 'clothing':
        return 'Clothing Store';
      case 'convenience':
        return 'Convenience Store';
      case 'supermarket':
        return 'Supermarket';
      case 'department_store':
        return 'Department Store';
      default:
        return raw
            .split('_')
            .map((w) => w.isEmpty ? w : w[0].toUpperCase() + w.substring(1))
            .join(' ');
    }
  }

  static List<SearchPlace> parsePhoton(String body) {
    final decoded = jsonDecode(body);
    if (decoded is! Map) return const [];
    final features = decoded['features'];
    if (features is! List) return const [];
    final results = <SearchPlace>[];
    for (final feature in features) {
      if (feature is! Map) continue;
      final geometry = feature['geometry'];
      final properties = feature['properties'];
      if (geometry is! Map || properties is! Map) continue;
      final coordinates = geometry['coordinates'];
      if (coordinates is! List || coordinates.length < 2) continue;
      final name = properties['name']?.toString() ?? '';
      if (name.isEmpty) continue;
      final street = [
        properties['street']?.toString(),
        properties['housenumber']?.toString(),
      ].whereType<String>().join(' ');
      final area = [
        street,
        properties['district']?.toString(),
        properties['city']?.toString(),
        properties['country']?.toString(),
      ].whereType<String>().where((s) => s.isNotEmpty).join(', ');
      final osmType = properties['osm_type']?.toString() ?? '';
      final osmId = properties['osm_id']?.toString() ?? '';
      results.add(
        SearchPlace(
          name: name,
          subtitle: area,
          categoryLabel: _prettifyCategory(
            properties['type']?.toString() ?? 'place',
          ),
          latitude: (coordinates[1] as num).toDouble(),
          longitude: (coordinates[0] as num).toDouble(),
          street: properties['street']?.toString() ?? '',
          brand: properties['name']?.toString() ?? '',
          osmId: osmType.isNotEmpty && osmId.isNotEmpty
              ? '${osmType}_$osmId'
              : null,
          suburb: properties['district']?.toString() ?? '',
          city: properties['city']?.toString() ?? '',
          poiClass: properties['type']?.toString() ?? '',
          source: SearchSource.photon,
        ),
      );
    }
    return results;
  }

  static List<SearchPlace> parseNominatim(String body) {
    final decoded = jsonDecode(body);
    if (decoded is! List) return const [];
    final results = <SearchPlace>[];
    for (final item in decoded) {
      if (item is! Map) continue;
      final name = item['display_name']?.toString() ?? '';
      if (name.isEmpty) continue;
      // Nominatim returns lat/lon as strings; parse defensively.
      final lat = double.tryParse(item['lat']?.toString() ?? '');
      final lng = double.tryParse(item['lon']?.toString() ?? '');
      if (lat == null || lng == null) continue;
      final address = item['address'] is Map ? item['address'] as Map : {};
      final osmType = item['osm_type']?.toString() ?? '';
      final osmId = item['osm_id']?.toString() ?? '';
      results.add(
        SearchPlace(
          name: item['name']?.toString().isNotEmpty == true
              ? item['name']!.toString()
              : name.split(',').first.trim(),
          subtitle: [
            address['road']?.toString(),
            address['suburb']?.toString(),
            address['city']?.toString() ?? address['town']?.toString(),
          ].whereType<String>().where((s) => s.isNotEmpty).join(', '),
          categoryLabel: _prettifyCategory(
            item['type']?.toString() ?? item['class']?.toString() ?? 'place',
          ),
          latitude: lat,
          longitude: lng.toDouble(),
          osmId: osmType.isNotEmpty && osmId.isNotEmpty
              ? '${osmType}_$osmId'
              : null,
          street: address['road']?.toString() ?? '',
          suburb: address['suburb']?.toString() ?? '',
          city:
              (address['city'] ?? address['town'] ?? address['village'])
                  ?.toString() ??
              '',
          poiClass: item['class']?.toString() ?? '',
          source: SearchSource.nominatim,
        ),
      );
    }
    return results;
  }
}

