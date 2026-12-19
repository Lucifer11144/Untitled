import 'dart:math' as math;

/// One result in the hybrid search pipeline (Overpass, Photon, Nominatim,
/// bundled local dataset, or the user's seen-places cache).
class SearchPlace {
  const SearchPlace({
    required this.name,
    required this.subtitle,
    required this.categoryLabel,
    required this.latitude,
    required this.longitude,
    this.osmId,
    this.cuisine = '',
    this.brand = '',
    this.street = '',
    this.distanceMeters,
    this.avgRating,
    this.reviewCount = 0,
    this.source = SearchSource.local,
    this.altName = '',
    this.operator = '',
    this.suburb = '',
    this.city = '',
    this.poiClass = '',
    this.population = 0,
  });

  final String name;

  /// Area / street line shown under the name.
  final String subtitle;
  final String categoryLabel;
  final double latitude;
  final double longitude;

  /// Firestore key for Overpass results (`node_123`), else null.
  final String? osmId;
  final String cuisine;
  final String brand;
  final String street;

  /// OSM alternative name (alt_name) and operator (useful for brand lookup).
  final String altName;
  final String operator;

  /// Address locality pieces from Overpass/Nominatim.
  final String suburb;
  final String city;

  /// OSM class (e.g. shop, amenity) carried for category badges.
  final String poiClass;

  /// Population from the bundled GeoNames/Overpass dataset (0 when unknown).
  /// Drives importance ranking so major places surface first.
  final int population;

  final double? distanceMeters;
  final double? avgRating;
  final int reviewCount;
  final SearchSource source;

  String get distanceLabel {
    final meters = distanceMeters;
    if (meters == null) return '';
    if (meters < 1000) return '${meters.round()} m';
    return '${(meters / 1000).toStringAsFixed(1)} km';
  }

  bool get isNearby => distanceMeters != null && distanceMeters! <= 10000;

  SearchPlace withDistance(double? meters, {double? rating, int? reviews}) =>
      SearchPlace(
        name: name,
        subtitle: subtitle,
        categoryLabel: categoryLabel,
        latitude: latitude,
        longitude: longitude,
        osmId: osmId,
        cuisine: cuisine,
        brand: brand,
        street: street,
        altName: altName,
        operator: operator,
        suburb: suburb,
        city: city,
        poiClass: poiClass,
        population: population,
        distanceMeters: meters ?? distanceMeters,
        avgRating: rating ?? avgRating,
        reviewCount: reviews ?? reviewCount,
        source: source,
      );

  /// Dedup key: rounded coordinates + normalized name.
  String get dedupKey =>
      '${latitude.toStringAsFixed(4)},${longitude.toStringAsFixed(4)}|'
      '${name.toLowerCase().trim()}';

  Map<String, String> get searchableTags => {
    'name': name,
    'cuisine': cuisine,
    'shop': categoryLabel,
    'amenity': categoryLabel,
    'brand': brand,
    'alt_name': altName,
    'operator': operator,
    'addr:street': street,
  };

  /// JSON for the seen-places cache.
  Map<String, dynamic> toJson() => {
    'name': name,
    'subtitle': subtitle,
    'categoryLabel': categoryLabel,
    'latitude': latitude,
    'longitude': longitude,
    if (osmId != null) 'osmId': osmId,
    if (cuisine.isNotEmpty) 'cuisine': cuisine,
    if (brand.isNotEmpty) 'brand': brand,
    if (street.isNotEmpty) 'street': street,
    if (altName.isNotEmpty) 'altName': altName,
    if (operator.isNotEmpty) 'operator': operator,
    if (suburb.isNotEmpty) 'suburb': suburb,
    if (city.isNotEmpty) 'city': city,
    if (poiClass.isNotEmpty) 'poiClass': poiClass,
    if (population > 0) 'population': population,
    if (avgRating != null) 'avgRating': avgRating,
    if (reviewCount > 0) 'reviewCount': reviewCount,
    'source': source.name,
  };

  factory SearchPlace.fromJson(Map<String, dynamic> json) => SearchPlace(
    name: json['name'] as String? ?? '',
    subtitle: json['subtitle'] as String? ?? '',
    categoryLabel: json['categoryLabel'] as String? ?? 'Place',
    latitude: (json['latitude'] as num?)?.toDouble() ?? 0.0,
    longitude: (json['longitude'] as num?)?.toDouble() ?? 0.0,
    osmId: json['osmId'] as String?,
    cuisine: json['cuisine'] as String? ?? '',
    brand: json['brand'] as String? ?? '',
    street: json['street'] as String? ?? '',
    altName: json['altName'] as String? ?? '',
    operator: json['operator'] as String? ?? '',
    suburb: json['suburb'] as String? ?? '',
    city: json['city'] as String? ?? '',
    poiClass: json['poiClass'] as String? ?? '',
    population: (json['population'] as num?)?.toInt() ?? 0,
    avgRating: (json['avgRating'] as num?)?.toDouble(),
    reviewCount: (json['reviewCount'] as num?)?.toInt() ?? 0,
    source: SearchSource.values.firstWhere(
      (s) => s.name == json['source'],
      orElse: () => SearchSource.cache,
    ),
  );

  @override
  String toString() =>
      'SearchPlace($name, $categoryLabel, $latitude,$longitude)';
}

enum SearchSource { local, overpass, photon, nominatim, cache }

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

/// Bounds helper used to fit the camera around category results.
({double south, double west, double north, double east}) boundsFor(
  List<SearchPlace> places,
) {
  var south = places.first.latitude;
  var north = places.first.latitude;
  var west = places.first.longitude;
  var east = places.first.longitude;
  for (final place in places) {
    south = math.min(south, place.latitude);
    north = math.max(north, place.latitude);
    west = math.min(west, place.longitude);
    east = math.max(east, place.longitude);
  }
  const padLat = 0.002;
  const padLng = 0.003;
  return (
    south: south - padLat,
    west: west - padLng,
    north: north + padLat,
    east: east + padLng,
  );
}
