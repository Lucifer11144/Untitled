import 'package:voyager/core/services/fuzzy_search.dart';

/// Classifies a user query as a category intent or a named place/brand.
enum QueryKind {
  category, // "cafe", "pharmacy", "petrol bunk nearby"
  named, // "zudio", "apollo pharmacy", "starbucks"
}

/// Words that describe *looking for* a place rather than naming one.
const Set<String> _categoryModifiers = {
  'near',
  'nearby',
  'near me',
  'me',
  'shop',
  'store',
  'shops',
  'stores',
  'centre',
  'center',
  'station',
  'stations',
  'pump',
  'pumps',
  'bunk',
  'bunks',
  'places',
  'best',
  'open',
};

/// Split query into normalized tokens (reuses FuzzySearch.normalize).
List<String> _tokens(String raw) =>
    FuzzySearch.normalize(raw)
        .split(RegExp(r'\s+'))
        .where((t) => t.isNotEmpty)
        .toList();

/// Classifies [raw] as [QueryKind.category] when every token is either a
/// known intent keyword or a category modifier. Anything else — a brand,
/// proper noun, or multi-word store name — is [QueryKind.named].
QueryKind classifyQuery(String raw, {SearchIntent? intent}) {
  if (intent != null) return QueryKind.category;

  final tokens = _tokens(raw);
  if (tokens.isEmpty) return QueryKind.named;

  final known = <String>{};
  for (final candidate in SearchIntent.values) {
    known.addAll(candidate.keywords);
  }
  known.addAll(_categoryModifiers);

  final allKnown = tokens.every((t) => known.contains(t));
  if (allKnown) return QueryKind.category;
  return QueryKind.named;
}

/// Escapes regex metacharacters so user input is safe inside Overpass regexes.
String escapeOverpassRegex(String input) {
  return input.replaceAllMapped(
    RegExp(r'[.*+?^${}()|[\]\\]'),
    (m) => '\\${m.group(0)}',
  );
}

/// Builds an escaped, case-insensitive regex clause matching any token
/// separated by `.*`, e.g. "zudio store" -> `zudio.*store`.
String buildRegexClause(String field, String rawQuery) {
  final tokens = _tokens(rawQuery);
  if (tokens.isEmpty) return '';
  final body = tokens.map(escapeOverpassRegex).join('.*');
  return '["$field"~"$body",i]';
}

/// Builds an Overpass radius query for a **named place/brand** query.
///
/// Scope: `nwr` across `name`, `name:en`, `brand`, `alt_name`, `operator` —
/// no `amenity`/`shop` restriction so brands like "Zudio" (shop=clothes) or
/// "Apollo Pharmacy" never drop out. Radius is 12 km so city-wide brand
/// stores still surface. Ways/relations return coordinates via `center`.
String buildNamedOverpassQuery({
  required String query,
  required double lat,
  required double lon,
  double radiusMeters = 12000,
}) {
  final fields = ['name', 'name:en', 'brand', 'alt_name', 'operator'];
  final around =
      'around:${radiusMeters.toInt()},${lat.toString()},${lon.toString()}';
  final clauses = fields
      .map((f) {
        final regex = buildRegexClause(f, query);
        return regex.isEmpty ? '' : 'nwr($around)$regex;';
      })
      .where((c) => c.isNotEmpty)
      .toList();
  return '''
[out:json][timeout:18];
(
  ${clauses.join('\n  ')}
);
out center tags 60;
''';
}

/// Builds an Overpass radius query for a **category intent** query.
///
/// Radius is 5 km and the query is restricted by the intent's tag filter
/// only (e.g. `nwr["amenity"="cafe"]`); brand/name clauses are skipped so
/// category results stay clean.
String buildCategoryOverpassQuery({
  required SearchIntent intent,
  required double lat,
  required double lon,
  double radiusMeters = 5000,
}) {
  final around =
      'around:${radiusMeters.toInt()},${lat.toString()},${lon.toString()}';
  return '''
[out:json][timeout:18];
(
  ${intent.overpassFilter}($around);
);
out center tags 40;
''';
}

