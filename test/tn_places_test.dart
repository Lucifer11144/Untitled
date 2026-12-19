import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voyager/core/services/hybrid_search_service.dart';
import 'package:voyager/core/services/tn_places_store.dart';

/// Small fixture in the exact array-of-arrays shape the Python script emits
/// (integer indexes into the `meta` category/district/source tables).
const _fixture = '''
{"meta":{"count":4,"fields":["name","lat","lon","category","district","population","altNames","source"],
"categories":["City","Railway Station"],
"districts":["","Chennai","Madurai","Kallakurichi"],
"sources":["geonames","overpass"]},
"places":[
  ["Chennai",13.0827,80.2707,0,1,4681087,["சென்னை","Madras"],0],
  ["Chennai Central",13.0827,80.2755,1,1,0,["MGR Chennai Central"],1],
  ["Madurai",9.9252,78.1198,0,2,1465625,["மதுரை"],0],
  ["Kallakurichi",11.7385,78.9601,0,3,1682687,["கள்ளக்குறிச்சி"],0]
]}
''';

class _MissingBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async {
    throw StateError('Unable to load asset: $key');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('parseTnPlaces', () {
    test('maps the compact rows onto SearchPlace', () {
      final data = parseTnPlaces(_fixture);
      expect(data.places, hasLength(4));

      final chennai = data.places.first;
      expect(chennai.name, 'Chennai');
      expect(chennai.subtitle, 'Chennai, Tamil Nadu');
      expect(chennai.categoryLabel, 'City');
      expect(chennai.latitude, 13.0827);
      expect(chennai.longitude, 80.2707);
      expect(chennai.population, 4681087);
      expect(chennai.altName, contains('சென்னை'));
      expect(chennai.altName, contains('Madras'));
      expect(chennai.source.name, 'local');
    });

    test('legacy rows with plain string columns still parse', () {
      final legacy = parseTnPlaces(
        '{"places":[["Salem",11.6643,78.146,'
        '"City","Salem",829000,[],"geonames"]]}',
      );
      expect(legacy.places.single.name, 'Salem');
      expect(legacy.places.single.categoryLabel, 'City');
      expect(legacy.places.single.subtitle, 'Salem, Tamil Nadu');
    });

    test('malformed payloads parse to an empty index', () {
      expect(parseTnPlaces('not json').isEmpty, isTrue);
      expect(parseTnPlaces('{}').isEmpty, isTrue);
      expect(parseTnPlaces('{"places":{"a":1}}').isEmpty, isTrue);
    });

    test('importance is population-scaled and zero-safe', () {
      expect(importanceOf(0), 0);
      expect(importanceOf(500), inInclusiveRange(0.3, 0.5));
      expect(importanceOf(4681087), greaterThan(0.9));
    });
  });

  group('TnPlacesStore.search', () {
    final store = TnPlacesStore.fromData(parseTnPlaces(_fixture));

    test('prefix matches rank major places first', () {
      final hits = store.search('chen');
      expect(hits.map((p) => p.name).toList(), [
        'Chennai',
        'Chennai Central',
      ]);
    });

    test('Tamil script queries match Tamil alternate names', () {
      expect(store.search('சென்').first.name, 'Chennai');
      expect(store.search('மதுரை').first.name, 'Madurai');
    });

    test('misspelled single-token query falls back to fuzzy match', () {
      expect(store.search('chenai').first.name, 'Chennai');
    });

    test('respects the result limit', () {
      expect(store.search('chen', limit: 1), hasLength(1));
    });

    test('stamps distance when a reference point is supplied', () {
      final hits = store.search('madurai', refLat: 9.9252, refLon: 78.1198);
      expect(hits.first.distanceMeters, closeTo(0, 1));
    });

    test('empty or unmatched queries return nothing', () {
      expect(store.search('   '), isEmpty);
      expect(store.search('zzzzqqq'), isEmpty);
    });
  });

  group('TnPlacesStore.load', () {
    test('missing asset degrades gracefully instead of throwing', () async {
      final store = TnPlacesStore(bundle: _MissingBundle());
      await store.load();
      expect(store.ready, isTrue);
      expect(store.loading, isFalse);
      expect(store.count, 0);
      expect(store.error, isNotNull);
      expect(store.search('chennai'), isEmpty);
    });
  });

  group('HybridSearchService with TN index', () {
    test('instantLocal leads with TN hits and caps at 15', () {
      final store = TnPlacesStore.fromData(parseTnPlaces(_fixture));
      final service = HybridSearchService(tnPlaces: store);
      final hits = service.instantLocal('chennai', 13.05, 80.25);
      expect(hits.first.name, 'Chennai');
      expect(hits.first.distanceMeters, isNotNull);
      expect(hits.length, lessThanOrEqualTo(HybridSearchService.instantLimit));
    });

    test('Photon query is biased to the Tamil Nadu bbox', () {
      final url = HybridSearchService.buildPhotonUrl(
        query: 'chennai',
        lat: 13.0827,
        lon: 80.2707,
      );
      final params = Uri.parse(url).queryParameters;
      expect(params['bbox'], '76.23,8.07,80.35,13.56');
      expect(params['q'], 'chennai');
    });
  });

  group('bundled dataset', () {
    late TnPlacesData data;
    late TnPlacesStore store;

    setUpAll(() async {
      // Goes through rootBundle so the pubspec `assets/data/` entry is
      // exercised too (a missing entry throws here).
      final raw = await rootBundle.loadString(TnPlacesStore.defaultAssetPath);
      data = parseTnPlaces(raw);
      store = TnPlacesStore.fromData(data);
    });

    test('ships more than 40k Tamil Nadu places', () {
      expect(data.places.length, greaterThan(40000));
    });

    test('finds major cities from the real asset', () {
      final hits = store.search('chennai', refLat: 13.08, refLon: 80.27);
      expect(hits.first.name, 'Chennai');
      expect(hits.first.subtitle, 'Chennai, Tamil Nadu');
      expect(store.search('coimbatore').first.name, 'Coimbatore');
      expect(store.search('madurai').first.name, 'Madurai');
    });

    test('Tamil names are indexed for real places', () {
      final hits = store.search('சென்னை');
      expect(hits, isNotEmpty);
      expect(hits.first.name, 'Chennai');
    });

    test('alternate names resolve common variants', () {
      expect(store.search('madras'), isNotEmpty);
      expect(store.search('tiruc'), isNotEmpty);
    });

        test('a keystroke on the full index stays in the low-millisecond range', () {
      // Warm up (JIT + lazy string hashing).
      store.search('chennai', refLat: 13.08, refLon: 80.27);
      final watch = Stopwatch()..start();
      const queries = ['chennai', 'madurai', '??????', 'kovai', 'hospital'];
      for (var round = 0; round < 20; round++) {
        for (final query in queries) {
          store.search(query, refLat: 13.08, refLon: 80.27);
        }
      }
      watch.stop();
      final perQueryMs = watch.elapsedMicroseconds / 100 / 1000;
      // ignore: avoid_print
      print('TN index: ${perQueryMs.toStringAsFixed(1)} ms per keystroke');
      // Generous bound to avoid machine-load flakiness while still catching
      // accidental O(n^2)/parsing regressions on the full 40k+ dataset.
      expect(perQueryMs, lessThan(120));
    });
  });
}
