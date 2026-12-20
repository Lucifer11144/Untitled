import 'package:voyager/core/models/search_place.dart';

/// Category intent understood by the hybrid search pipeline. Each intent
/// maps user wording (incl. local terms & synonyms) to an OSM filter.
enum SearchIntent {
  coffee(
    label: 'Coffee',
    keywords: ['coffee', 'cafe', 'tea', 'chai', 'espresso', 'latte'],
    overpassFilter: 'nwr["amenity"="cafe"]',
  ),
  food(
    label: 'Food',
    keywords: [
      'food', 'eat', 'restaurant', 'lunch', 'dinner', 'biryani', 'biriyani',
      'pizza', 'burger', 'snacks', 'bakery', 'dosa', 'hungry',
    ],
    overpassFilter:
        'nwr["amenity"~"restaurant|fast_food|bakery|cafe|ice_cream"]',
  ),
  pharmacy(
    label: 'Pharmacy',
    keywords: [
      'pharmacy', 'medical', 'medicine', 'chemist', 'tablets', 'hospital',
      'clinic', 'doctor', 'doctors',
    ],
    overpassFilter: 'nwr["amenity"~"pharmacy|hospital|clinic|doctors"]',
  ),
  grocery(
    label: 'Grocery',
    keywords: [
      'grocery', 'supermarket', 'provisions', 'vegetables', 'fruits',
      'mart', 'kirana',
    ],
    overpassFilter:
        'nwr["shop"~"supermarket|convenience|greengrocer|department_store"]',
  ),
  fuel(
    label: 'Fuel & EV',
    keywords: ['petrol', 'fuel', 'gas', 'diesel', 'ev', 'charging'],
    overpassFilter: 'nwr["amenity"~"fuel|charging_station"]',
  ),
  atm(
    label: 'ATM & Bank',
    keywords: ['atm', 'bank', 'cash'],
    overpassFilter: 'nwr["amenity"~"atm|bank"]',
  ),
  parks(
    label: 'Parks',
    keywords: ['park', 'garden', 'walk', 'ground'],
    overpassFilter: 'nwr["leisure"~"park|garden|playground"]',
  ),
  gym(
    label: 'Gym',
    keywords: ['gym', 'fitness', 'workout'],
    overpassFilter: 'nwr["leisure"~"fitness_centre|sports_centre"]',
  ),
  salon(
    label: 'Salon',
    keywords: ['salon', 'barber', 'haircut'],
    overpassFilter: 'nwr["shop"~"hairdresser|beauty"]',
  );

  const SearchIntent({
    required this.label,
    required this.keywords,
    required this.overpassFilter,
  });

  final String label;
  final List<String> keywords;
  final String overpassFilter;
}

/// Known misspellings -> canonical query tokens.
const typoCorrections = <String, String>{
  'cofee': 'coffee',
  'coffe': 'coffee',
  'cafea': 'cafe',
  'resturant': 'restaurant',
  'restraunt': 'restaurant',
  'restarant': 'restaurant',
  'pharacy': 'pharmacy',
  'pharamcy': 'pharmacy',
  'supermaket': 'supermarket',
  'suparmarket': 'supermarket',
  'biriyani': 'biryani',
  'petrl': 'petrol',
  'petol': 'petrol',
  'piza': 'pizza',
  'pizz': 'pizza',
  'burgar': 'burger',
  'grocey': 'grocery',
  'grocerry': 'grocery',
  'hospitel': 'hospital',
  'medcine': 'medicine',
  'parkk': 'park',
  'bakary': 'bakery',
  'saloon': 'salon',
};

/// Lightweight fuzzy matcher: Levenshtein + token-prefix, accent/case
/// insensitive (the zero-dependency Fuse.js equivalent for this stack).
abstract final class FuzzySearch {
  static const _accents = {
    'à': 'a', 'á': 'a', 'â': 'a', 'ã': 'a', 'ä': 'a', 'å': 'a',
    'è': 'e', 'é': 'e', 'ê': 'e', 'ë': 'e',
    'ì': 'i', 'í': 'i', 'î': 'i', 'ï': 'i',
    'ò': 'o', 'ó': 'o', 'ô': 'o', 'õ': 'o', 'ö': 'o',
    'ù': 'u', 'ú': 'u', 'û': 'u', 'ü': 'u',
    'ý': 'y', 'ÿ': 'y', 'ñ': 'n', 'ç': 'c', 'ß': 'ss',
  };

  static String normalize(String input) {
    final buffer = StringBuffer();
    for (final rune in input.toLowerCase().runes) {
      if (_isWordRune(rune)) {
        final ch = String.fromCharCode(rune);
        buffer.write(_accents[ch] ?? ch);
      } else {
        buffer.write(' ');
      }
    }
    return buffer.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  /// Keeps Latin, digits, Latin-1/Extended and the Tamil block so Tamil
  /// queries survive normalization (the old `[^a-z0-9]` strip erased them).
  static bool _isWordRune(int rune) =>
      (rune >= 0x61 && rune <= 0x7A) || // a-z
      (rune >= 0x30 && rune <= 0x39) || // 0-9
      (rune >= 0x0B80 && rune <= 0x0BFF) || // Tamil
      (rune >= 0xC0 && rune <= 0x24F); // Latin-1 Supplement / Extended

  static List<String> tokensOf(String input) =>
      normalize(input).split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();

  /// Classic Levenshtein edit distance.
  static int editDistance(String a, String b) {
    if (a.isEmpty) return b.length;
    if (b.isEmpty) return a.length;
    var previous = List<int>.generate(b.length + 1, (i) => i);
    var current = List<int>.filled(b.length + 1, 0);
    for (var i = 1; i <= a.length; i++) {
      current[0] = i;
      for (var j = 1; j <= b.length; j++) {
        final cost = a.codeUnitAt(i - 1) == b.codeUnitAt(j - 1) ? 0 : 1;
        final deletion = previous[j] + 1;
        final insertion = current[j - 1] + 1;
        final substitution = previous[j - 1] + cost;
        var best = deletion < insertion ? deletion : insertion;
        if (substitution < best) best = substitution;
        current[j] = best;
      }
      final swap = previous;
      previous = current;
      current = swap;
    }
    return previous[b.length];
  }

  /// Similary score in [0,1]: 1 is an exact normalized match.
  static double similarity(String a, String b) {
    final na = normalize(a);
    final nb = normalize(b);
    if (na.isEmpty || nb.isEmpty) return 0;
    if (na == nb) return 1;
    if (nb.startsWith(na) || na.startsWith(nb)) return 0.85;
    final distance = editDistance(na, nb);
    final longest = na.length > nb.length ? na.length : nb.length;
    return 1 - distance / longest;
  }

  /// Token-level fuzzy match (threshold ~0.4 like Fuse.js default-ish,
  /// expressed here as similarity >= 0.6 or a shared prefix).
  static bool tokenMatches(String queryToken, String candidateToken) {
    if (queryToken.isEmpty || candidateToken.isEmpty) return false;
    if (candidateToken.startsWith(queryToken)) return true;
    if (queryToken.startsWith(candidateToken) && candidateToken.length >= 3) {
      return true;
    }
    return similarity(queryToken, candidateToken) >= 0.6;
  }

  /// Corrects misspelled query tokens using the typo dictionary first,
  /// then fuzzy-matching against every intent keyword.
  static ({String corrected, bool changed}) correctQuery(String raw) {
    final tokens = tokensOf(raw);
    if (tokens.isEmpty) return (corrected: raw.trim(), changed: false);
    final correctedTokens = <String>[];
    var changed = false;
    final vocabulary = <String>{
      ...typoCorrections.keys,
      for (final intent in SearchIntent.values) ...intent.keywords,
      'coffee', 'restaurant', 'pharmacy', 'supermarket', 'petrol',
      'biryani', 'pizza', 'burger', 'hospital', 'bakery', 'salon',
      'park', 'garden', 'atm', 'bank', 'gym',
    };
    for (final token in tokens) {
      if (typoCorrections.containsKey(token)) {
        correctedTokens.add(typoCorrections[token]!);
        changed = true;
        continue;
      }
      // Already a known keyword (or a plausible proper noun): keep as-is
      // unless a very close vocabulary word exists.
      if (vocabulary.contains(token)) {
        correctedTokens.add(token);
        continue;
      }
      String? best;
      var bestScore = 0.0;
      for (final word in vocabulary) {
        final score = similarity(token, word);
        if (score > bestScore) {
          bestScore = score;
          best = word;
        }
      }
      if (best != null && bestScore >= 0.72 && best != token) {
        correctedTokens.add(best);
        changed = true;
      } else {
        correctedTokens.add(token);
      }
    }
    final corrected = correctedTokens.join(' ');
    return (corrected: corrected, changed: changed && corrected != tokens.join(' '));
  }

  /// Detects a category intent from (possibly mistyped) query text.
  static SearchIntent? detectIntent(String raw) {
    final tokens = tokensOf(raw);
    if (tokens.isEmpty) return null;
    for (final intent in SearchIntent.values) {
      for (final token in tokens) {
        if (intent.keywords.contains(token)) return intent;
        for (final keyword in intent.keywords) {
          if (tokenMatches(token, keyword)) return intent;
        }
      }
    }
    return null;
  }

  /// Scores a place against a query across name/cuisine/shop/amenity/
  /// brand/street tags. Returns 0 when there is no fuzzy match.
  static double scorePlace(String query, SearchPlace place) {
    final queryTokens = tokensOf(query);
    if (queryTokens.isEmpty) return 0;
    final haystacks = place.searchableTags.values
        .expand(tokensOf)
        .toList();
    var matched = 0;
    var bonus = 0.0;
    for (final token in queryTokens) {
      for (final candidate in haystacks) {
        if (tokenMatches(token, candidate)) {
          matched++;
          if (candidate == token) bonus += 0.15;
          break;
        }
      }
    }
    if (matched == 0) return 0;
    final coverage = matched / queryTokens.length;
    return (coverage + bonus).clamp(0, 1.2);
  }

  /// Local (offline dataset) fuzzy results ranked by score then distance.
  static List<SearchPlace> searchLocal(
    String query,
    List<SearchPlace> dataset, {
    double minScore = 0.5,
  }) {
    final scored = <(double, SearchPlace)>[];
    for (final place in dataset) {
      final score = scorePlace(query, place);
      if (score >= minScore) scored.add((score, place));
    }
    scored.sort((a, b) {
      final byScore = b.$1.compareTo(a.$1);
      if (byScore != 0) return byScore;
      return (a.$2.distanceMeters ?? 1e12)
          .compareTo(b.$2.distanceMeters ?? 1e12);
    });
    return scored.map((e) => e.$2).toList();
  }
}
