import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show AssetBundle, rootBundle;

import 'package:voyager/extensions/reclaim-buses/legacy/bus_schedule.dart';
import 'package:voyager/core/services/fuzzy_search.dart';

/// Compact row payload produced by `scripts/build_bus_routes.py`.
///
/// The asset is dictionary-encoded array-of-arrays (see the script's docstring),
/// keeping ~35k schedules at ~1–2 MB minified:
///
///     {
///       "meta": {"generated": "...", "count": 35667, "fields": [...],
///                "cities": ["Chennai", "Coimbatore", ...],
///                "operators": ["TNSTC", "KSRTC", ...],
///                "busTypes": ["AC", "Sleeper", "Non-AC", ...],
///                "attribution": ["rohitgds/... (CC BY 4.0)", ...]},
///       "rows": [
///         [0, 12, 3, 420.5, 480, 0, 390, 750],  // Chennai→..., dep 06:30, arr 12:30
///         ...
///       ]
///     }
class BusScheduleData {
  const BusScheduleData(this.schedules, this.byTo, this.byFrom);

  static const BusScheduleData empty = BusScheduleData([], {}, {});

  final List<BusSchedule> schedules;

  /// Normalized destination city key → row indices.
  final Map<String, List<int>> byTo;

  /// Normalized origin city key → row indices.
  final Map<String, List<int>> byFrom;

  bool get isEmpty => schedules.isEmpty;
}

/// Parses the bundled bus schedule dataset. Top-level so it can run inside
/// [compute] on a background isolate (inline on web, where isolates are
/// unavailable).
BusScheduleData parseBusSchedules(String raw) {
  final Object? decoded;
  try {
    decoded = jsonDecode(raw);
  } catch (_) {
    return BusScheduleData.empty;
  }
  if (decoded is! Map) return BusScheduleData.empty;
  final rows = decoded['rows'];
  if (rows is! List) return BusScheduleData.empty;

  final meta = decoded['meta'];
  final cities = _stringTable(meta, 'cities');
  final operators = _stringTable(meta, 'operators');
  final busTypes = _stringTable(meta, 'busTypes');

  final schedules = <BusSchedule>[];
  final byTo = <String, List<int>>{};
  final byFrom = <String, List<int>>{};

  for (var i = 0; i < rows.length; i++) {
    final row = rows[i];
    if (row is! List || row.length < 8) continue;
    try {
      final schedule = BusSchedule.fromRow(
        row,
        cities: cities,
        operators: operators,
        busTypes: busTypes,
      );
      if (schedule.from.isEmpty || schedule.to.isEmpty) continue;

      schedules.add(schedule);

      final toKey = _cityKey(schedule.to);
      final fromKey = _cityKey(schedule.from);
      byTo.putIfAbsent(toKey, () => []).add(i);
      byFrom.putIfAbsent(fromKey, () => []).add(i);
    } catch (_) {
      // Skip malformed rows rather than failing the whole load.
      continue;
    }
  }

  return BusScheduleData(schedules, byTo, byFrom);
}

List<String> _stringTable(Object? meta, String key) {
  if (meta is! Map) return const [];
  final value = meta[key];
  if (value is! List) return const [];
  return [for (final entry in value) entry?.toString() ?? ''];
}

/// Normalizes a city name to a matchable key: lowercase, strip punctuation,
/// collapse whitespace, apply known aliases (Bengaluru/Bangalore, …).
String _cityKey(String input) {
  var key = FuzzySearch.normalize(input);
  key = _aliases[key] ?? key;
  return key.trim();
}

/// Known Indian city name aliases so "Madras" matches "Chennai", etc.
final Map<String, String> _aliases = {
  'bangalore': 'bengaluru',
  'bengaluru': 'bengaluru',
  'madras': 'chennai',
  'chennai': 'chennai',
  'trichy': 'tiruchirappalli',
  'tiruchirapalli': 'tiruchirappalli',
  'tiruchirappalli': 'tiruchirappalli',
  'cochin': 'kochi',
  'kochi': 'kochi',
  'trivandrum': 'thiruvananthapuram',
  'thiruvananthapuram': 'thiruvananthapuram',
  'baroda': 'vadodara',
  'vadodara': 'vadodara',
  'bombay': 'mumbai',
  'mumbai': 'mumbai',
  'calcutta': 'kolkata',
  'kolkata': 'kolkata',
};

/// Offline-first bus schedule index.
///
/// Loaded once from the bundled asset, off the UI thread, and never blocks the
/// first frame. Queries are bounded prefix/fuzzy matches over pre-indexed city
/// keys, so a lookup costs a few milliseconds even for 35k rows.
class BusScheduleStore extends ChangeNotifier {
  BusScheduleStore({this._bundle, this._assetPath = defaultAssetPath});

  @visibleForTesting
  BusScheduleStore.fromData(BusScheduleData data)
      : _bundle = null,
        _assetPath = defaultAssetPath {
    _schedules = data.schedules;
    _byTo = data.byTo;
    _byFrom = data.byFrom;
    _ready = true;
  }

  static const String defaultAssetPath = 'assets/data/bus_routes_in.json';

  /// Stop scanning once this many matches are found per city index.
  static const int _candidateCap = 500;

  final AssetBundle? _bundle;
  final String _assetPath;

  List<BusSchedule> _schedules = const [];
  Map<String, List<int>> _byTo = const {};
  Map<String, List<int>> _byFrom = const {};
  bool _ready = false;
  bool _loading = false;
  Object? _error;

  bool get ready => _ready;
  bool get loading => _loading;
  int get count => _schedules.length;
  Object? get error => _error;

  /// Loads and parses the asset. Safe to call more than once; a failure is
  /// recorded and leaves the index empty so the UI degrades gracefully.
  Future<void> load() async {
    if (_ready || _loading) return;
    _loading = true;
    notifyListeners();
    try {
      final raw = await (_bundle ?? rootBundle).loadString(_assetPath);
      final data = await compute(parseBusSchedules, raw);
      _schedules = data.schedules;
      _byTo = data.byTo;
      _byFrom = data.byFrom;
      _error = null;
    } catch (error) {
      _error = error;
      _schedules = const [];
      _byTo = const {};
      _byFrom = const {};
    } finally {
      _ready = true;
      _loading = false;
      notifyListeners();
    }
  }

  /// Schedules reaching [to], optionally originating from [from].
  ///
  /// City names are fuzzy-matched against the dataset's city dictionary, so
  /// "Coimbatore" matches "Coimbatore" and "Madras" matches "Chennai". Results
  /// are sorted by (exact/near origin match first, then earliest departure,
  /// then shortest duration).
  List<BusSchedule> query({
    String? from,
    required String to,
    int limit = 20,
  }) {
    if (!_ready || _schedules.isEmpty) return const [];
    final toKey = _cityKey(to);
    if (toKey.isEmpty) return const [];

    final toIndices = <int>[];
    // Exact / alias key match first.
    final direct = _byTo[toKey];
    if (direct != null) toIndices.addAll(direct);
    // Fuzzy fallback: any indexed city key containing or contained by the query.
    if (toIndices.length < _candidateCap) {
      for (final entry in _byTo.entries) {
        if (entry.key.contains(toKey) || toKey.contains(entry.key)) {
          toIndices.addAll(entry.value);
          if (toIndices.length >= _candidateCap) break;
        }
      }
    }

    final fromKey = from == null || from.isEmpty
        ? null
        : _cityKey(from);
    final fromIndices = fromKey == null
        ? <int>{}
        : (_byFrom[fromKey] ?? const <int>[]).toSet();

    final results = <BusSchedule>[];
    final seen = <int>{};
    for (final idx in toIndices) {
      if (seen.contains(idx)) continue;
      seen.add(idx);
      final schedule = _schedules[idx];
      if (fromKey != null && fromIndices.isNotEmpty && !fromIndices.contains(idx)) {
        continue;
      }
      results.add(schedule);
      if (results.length >= limit) break;
    }

    // Sort: exact-origin match first, then earliest departure, then shortest
    // duration. Unparseable times sort last.
    results.sort((a, b) {
      final aFromMatch = fromKey == null ||
          _cityKey(a.from) == fromKey;
      final bFromMatch = fromKey == null ||
          _cityKey(b.from) == fromKey;
      if (aFromMatch != bFromMatch) {
        return aFromMatch ? -1 : 1;
      }
      final aDep = a.departureMin;
      final bDep = b.departureMin;
      if (aDep >= 0 && bDep >= 0) {
        if (aDep != bDep) return aDep.compareTo(bDep);
      } else if (aDep >= 0) {
        return -1;
      } else if (bDep >= 0) {
        return 1;
      }
      return a.durationMin.compareTo(b.durationMin);
    });

    return results.take(limit).toList();
  }

  /// All distinct destination cities known to the index, sorted alphabetically.
  /// Useful for populating a "To" city picker.
  List<String> get destinationCities {
    final cities = <String>{};
    for (final schedule in _schedules) {
      if (schedule.to.isNotEmpty) cities.add(schedule.to);
    }
    final list = cities.toList()..sort();
    return list;
  }

  /// All distinct origin cities known to the index, sorted alphabetically.
  List<String> get originCities {
    final cities = <String>{};
    for (final schedule in _schedules) {
      if (schedule.from.isNotEmpty) cities.add(schedule.from);
    }
    final list = cities.toList()..sort();
    return list;
  }

  /// TN-tagged cities for "TN-first" ranking in the UI.
  static const List<String> tnCities = [
    'chennai',
    'coimbatore',
    'madurai',
    'tiruchirappalli',
    'salem',
    'tirunelveli',
    'erode',
    'vellore',
    'thoothukudi',
    'dindigul',
    'thanjavur',
    'karur',
    'nagercoil',
    'hosur',
    'krishnagiri',
    'tiruvannamalai',
    'villupuram',
    'cuddalore',
    'ramanathapuram',
    'sivaganga',
    'namakkal',
    'dharmapuri',
    'krishnagiri',
    'tiruppur',
    'kanchipuram',
    'tiruvallur',
    'tambaram',
    'avadi',
  ];

  /// Whether [city] is a Tamil Nadu city (for TN-first ranking).
  static bool isTnCity(String city) {
    return tnCities.contains(_cityKey(city));
  }
}
