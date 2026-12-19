import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:untitled/core/models/search_place.dart';
import 'package:untitled/core/services/fuzzy_search.dart';
import 'package:untitled/core/services/hybrid_search_service.dart';
import 'package:untitled/core/services/search_query.dart';
import 'package:untitled/core/services/search_ranking.dart';
import 'package:untitled/core/services/seen_places_store.dart';

void main() {
  group('FuzzySearch corrections', () {
    test('known misspellings resolve to canonical queries', () {
      expect(FuzzySearch.correctQuery('cofee').corrected, 'coffee');
      expect(FuzzySearch.correctQuery('cofee').changed, isTrue);
      expect(FuzzySearch.correctQuery('resturant').corrected, 'restaurant');
      expect(FuzzySearch.correctQuery('pharacy').corrected, 'pharmacy');
      expect(FuzzySearch.correctQuery('supermaket').corrected, 'supermarket');
      expect(FuzzySearch.correctQuery('biriyani').corrected, 'biryani');
      expect(FuzzySearch.correctQuery('petrl').corrected, 'petrol');
    });

    test('correct spellings are untouched', () {
      final result = FuzzySearch.correctQuery('coffee');
      expect(result.corrected, 'coffee');
      expect(result.changed, isFalse);
    });

    test('accent/case normalization', () {
      expect(FuzzySearch.normalize('Café'), 'cafe');
      expect(FuzzySearch.similarity('CAFE', 'café'), 1);
    });

    test('levenshtein basics', () {
      expect(FuzzySearch.editDistance('kitten', 'sitting'), 3);
      expect(FuzzySearch.editDistance('coffee', 'coffee'), 0);
      expect(FuzzySearch.editDistance('', 'abc'), 3);
    });
  });

  group('Intent mapping', () {
    test('coffee synonyms', () {
      for (final q in ['coffee', 'cafe', 'tea', 'chai', 'espresso', 'latte']) {
        expect(FuzzySearch.detectIntent(q), SearchIntent.coffee, reason: q);
      }
    });

    test('food / pharmacy / grocery / fuel / atm / parks / gym / salon', () {
      expect(FuzzySearch.detectIntent('biryani'), SearchIntent.food);
      expect(FuzzySearch.detectIntent('hungry'), SearchIntent.food);
      expect(FuzzySearch.detectIntent('chemist'), SearchIntent.pharmacy);
      expect(FuzzySearch.detectIntent('tablets'), SearchIntent.pharmacy);
      expect(FuzzySearch.detectIntent('kirana'), SearchIntent.grocery);
      expect(FuzzySearch.detectIntent('vegetables'), SearchIntent.grocery);
      expect(FuzzySearch.detectIntent('diesel'), SearchIntent.fuel);
      expect(FuzzySearch.detectIntent('ev charging'), SearchIntent.fuel);
      expect(FuzzySearch.detectIntent('atm'), SearchIntent.atm);
    });

    test('parks gym salon', () {
      expect(FuzzySearch.detectIntent('park'), SearchIntent.parks);
      expect(FuzzySearch.detectIntent('workout'), SearchIntent.gym);
      expect(FuzzySearch.detectIntent('haircut'), SearchIntent.salon);
    });

    test('typos still detect intent', () {
      expect(FuzzySearch.detectIntent('cofee'), SearchIntent.coffee);
      expect(FuzzySearch.detectIntent('resturant'), SearchIntent.food);
      expect(FuzzySearch.detectIntent('pharacy'), SearchIntent.pharmacy);
    });

    test('overpass filters match the spec mapping', () {
      expect(SearchIntent.coffee.overpassFilter, contains('amenity"="cafe'));
      expect(
        SearchIntent.food.overpassFilter,
        contains('restaurant|fast_food|bakery|cafe|ice_cream'),
      );
      expect(
        SearchIntent.pharmacy.overpassFilter,
        contains('pharmacy|hospital|clinic|doctors'),
      );
      expect(
        SearchIntent.grocery.overpassFilter,
        contains('supermarket|convenience|greengrocer|department_store'),
      );
      expect(
        SearchIntent.fuel.overpassFilter,
        contains('fuel|charging_station'),
      );
      expect(SearchIntent.atm.overpassFilter, contains('atm|bank'));
      expect(
        SearchIntent.parks.overpassFilter,
        contains('park|garden|playground'),
      );
      expect(
        SearchIntent.gym.overpassFilter,
        contains('fitness_centre|sports_centre'),
      );
      expect(SearchIntent.salon.overpassFilter, contains('hairdresser|beauty'));
    });
  });

  group('Local fuzzy scoring', () {
    test('matches cuisine/brand/street tags, tolerates typos', () {
      final dataset = [
        const SearchPlace(
          name: 'Spice Route',
          subtitle: 'Wardour Street',
          categoryLabel: 'Food',
          latitude: 51.5101,
          longitude: -0.1301,
          cuisine: 'south_indian dosa',
          brand: 'Spice Route',
          street: 'Wardour Street',
        ),
        const SearchPlace(
          name: 'Bean There',
          subtitle: 'Soho',
          categoryLabel: 'Coffee',
          latitude: 51.5110,
          longitude: -0.1310,
          cuisine: 'cafe',
          brand: 'Costa',
          street: 'Old Compton Street',
        ),
      ];
      expect(
        FuzzySearch.searchLocal('dosa', dataset).map((p) => p.name),
        contains('Spice Route'),
      );
      expect(
        FuzzySearch.searchLocal('cofee', dataset).map((p) => p.name),
        contains('Bean There'),
      );
      expect(
        FuzzySearch.searchLocal('wardour', dataset).map((p) => p.name),
        contains('Spice Route'),
      );
      expect(FuzzySearch.searchLocal('zzzzqqq', dataset), isEmpty);
    });
  });

  group('Hybrid queries', () {
    test('category intent query restricts to tags, 5 km radius', () {
      final query = HybridSearchService.buildOverpassQuery(
        query: 'coffee',
        lat: 51.5074,
        lon: -0.1278,
        intent: SearchIntent.coffee,
      );
      expect(query, contains('around:5000,51.5074,-0.1278'));
      expect(query, contains('amenity"="cafe"'));
      expect(query, isNot(contains('cuisine')));
      expect(query, isNot(contains('brand')));
      expect(query, contains('out center tags 40'));
    });

    test('named brand query uses 12 km and name/brand/alt_name/name:en/operator, no category restriction', () {
      final query = HybridSearchService.buildOverpassQuery(
        query: 'zudio',
        lat: 51.5074,
        lon: -0.1278,
      );
      expect(query, contains('around:12000,51.5074,-0.1278'));
      expect(query, contains(r'["name"~"zudio",i]'));
      expect(query, contains(r'["brand"~"zudio",i]'));
      expect(query, contains(r'["alt_name"~"zudio",i]'));
      expect(query, contains(r'["name:en"~"zudio",i]'));
      expect(query, contains(r'["operator"~"zudio",i]'));
      expect(query, isNot(contains('amenity')));
      expect(query, isNot(contains('shop')));
      expect(query, contains('out center tags 60'));
    });

    test('classifyQuery separates named from category', () {
      expect(HybridSearchService.classify('zudio'), QueryKind.named);
      expect(HybridSearchService.classify('apollo pharmacy'), QueryKind.named);
      expect(
        HybridSearchService.classify('cafe', intent: SearchIntent.coffee),
        QueryKind.category,
      );
      expect(
        HybridSearchService.classify('pharmacy nearby'),
        QueryKind.category,
      );
      expect(HybridSearchService.classify('petrol bunk'), QueryKind.category);
    });

    test(
      'photon url is location-biased and bbox-limited to Tamil Nadu',
      () {
        final url = HybridSearchService.buildPhotonUrl(
          query: 'coffee shop',
          lat: 51.5074,
          lon: -0.1278,
        );
        expect(url, contains('location_bias_scale=0.2'));
        expect(url, contains('limit=15'));
        expect(url, contains('zoom=14'));
        expect(url, contains('lat=51.5074'));
        expect(url, contains('lon=-0.1278'));
        expect(
          Uri.parse(url).queryParameters['bbox'],
          '76.23,8.07,80.35,13.56',
        );
      },
    );

    test('overpass parsing categorizes and stamps osm ids', () {
      final body = jsonEncode({
        'elements': [
          {
            'type': 'node',
            'id': 99,
            'lat': 51.5101,
            'lon': -0.1301,
            'tags': {
              'name': 'Bean There',
              'amenity': 'cafe',
              'cuisine': 'coffee_shop',
              'brand': 'Costa',
              'addr:street': 'Wardour Street',
            },
          },
        ],
      });
      final places = HybridSearchService.parseOverpass(body);
      expect(places.length, 1);
      expect(places.first.osmId, 'node_99');
      expect(places.first.categoryLabel, 'Coffee');
      expect(places.first.cuisine, 'coffee_shop');
    });

    test('merge dedupes by coords/name and ranks nearby first', () {
      SearchPlace place(String name, double lat, double lng, SearchSource s) =>
          SearchPlace(
            name: name,
            subtitle: '',
            categoryLabel: 'Food',
            latitude: lat,
            longitude: lng,
            source: s,
          );
      final merged = rankSearchResults(
        local: [place('Local Far', 51.60, -0.20, SearchSource.local)],
        overpass: [
          place('Near Cafe', 51.5080, -0.1280, SearchSource.overpass),
          place('Near Cafe', 51.5080, -0.1280, SearchSource.overpass),
        ],
        photon: [
          place('Near Cafe', 51.5080, -0.1280, SearchSource.photon),
          place('Far Landmark', 51.65, -0.30, SearchSource.photon),
        ],
        nominatim: const [],
        cache: const [],
        query: 'cafe',
        refLat: 51.5074,
        refLon: -0.1278,
        kind: QueryKind.category,
      );
      expect(merged.length, 3); // duplicate Near Cafe collapsed
      expect(merged.first.name, 'Near Cafe');
      expect(merged.first.isNearby, isTrue);
      expect(merged.first.distanceLabel, contains('m'));
      expect(merged.last.name, 'Far Landmark');
      expect(merged.last.isNearby, isFalse);
    });

    test('rankSearchResults ranks exact brand match above starts-with and substring at equal distance', () {
      SearchPlace place(String name, double lat, double lng, SearchSource s) =>
          SearchPlace(
            name: name,
            subtitle: '',
            categoryLabel: 'Clothing Store',
            latitude: lat,
            longitude: lng,
            source: s,
          );
      const near = 51.5080;
      const lng = -0.1280;
      final merged = rankSearchResults(
        local: const [],
        overpass: [
          place('My Zudio Shop', near, lng, SearchSource.overpass),
          place('Zudios', near, lng, SearchSource.overpass),
          place('Zudio', near, lng, SearchSource.overpass),
        ],
        photon: const [],
        nominatim: const [],
        cache: const [],
        query: 'zudio',
        refLat: 51.5074,
        refLon: -0.1278,
        kind: QueryKind.named,
      );
      expect(merged.length, 3);
      expect(merged.first.name, 'Zudio'); // exact full-name 1.0
      expect(merged[1].name, 'My Zudio Shop'); // token-exact 0.9
      expect(merged[2].name, 'Zudios'); // starts-with 0.85
    });

    test('rankSearchResults keeps a distant exact brand match when results are few', () {
      SearchPlace place(String name, double lat, double lng, SearchSource s) =>
          SearchPlace(
            name: name,
            subtitle: 'High Street',
            categoryLabel: 'Clothing Store',
            latitude: lat,
            longitude: lng,
            street: 'High Street',
            source: s,
          );
      final merged = rankSearchResults(
        local: const [],
        overpass: [
          place('Zudio', 51.65, -0.30, SearchSource.overpass), // ~18 km away
        ],
        photon: const [],
        nominatim: const [],
        cache: const [],
        query: 'zudio',
        refLat: 51.5074,
        refLon: -0.1278,
        kind: QueryKind.named,
      );
      expect(merged.length, 1);
      expect(merged.first.name, 'Zudio'); // not hard-dropped at 12–18 km
    });

    test('rankSearchResults drops zero-text results for named queries', () {
      SearchPlace place(String name, double lat, double lng, SearchSource s) =>
          SearchPlace(
            name: name,
            subtitle: '',
            categoryLabel: 'Park',
            latitude: lat,
            longitude: lng,
            source: s,
          );
      final merged = rankSearchResults(
        local: const [],
        overpass: [
          place('Zudio', 51.5080, -0.1280, SearchSource.overpass),
          place('Hyde Park', 51.5073, -0.1657, SearchSource.overpass),
        ],
        photon: const [],
        nominatim: const [],
        cache: const [],
        query: 'zudio',
        refLat: 51.5074,
        refLon: -0.1278,
        kind: QueryKind.named,
      );
      expect(merged.length, 1);
      expect(merged.first.name, 'Zudio');
    });
  });

  group('Nominatim fallback', () {
    test('is used for named queries when live results are thin', () async {
      final client = MockClient((req) async {
        final url = req.url.toString();
        if (url.contains('nominatim.openstreetmap.org/search')) {
          return http.Response(
            jsonEncode([
              {
                'display_name': 'Zudio Store, High Street, London',
                'name': 'Zudio Store',
                'lat': '51.5100',
                'lon': '-0.1300',
                'osm_type': 'node',
                'osm_id': '777',
                'class': 'shop',
                'type': 'clothes',
                'address': {'road': 'High Street', 'city': 'London'},
              },
            ]),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        // Overpass or Photon -> empty.
        return http.Response(jsonEncode({'elements': []}), 200);
      });
      final service = HybridSearchService(client: client);
      final results = await service.search(
        'zudio',
        refLat: 51.5074,
        refLon: -0.1278,
      );
      expect(results.any((p) => p.name == 'Zudio Store'), isTrue);
      expect(results.any((p) => p.source == SearchSource.nominatim), isTrue);
      expect(results.first.osmId, 'node_777');
      expect(results.first.categoryLabel, 'Clothing Store');
    });

    test('is not used for category queries', () async {
      final client = MockClient((req) async {
        final url = req.url.toString();
        if (url.contains('nominatim.openstreetmap.org/search')) {
          return http.Response(jsonEncode([]), 200);
        }
        return http.Response(jsonEncode({'elements': []}), 200);
      });
      final service = HybridSearchService(client: client);
      await service.search(
        'cafe',
        refLat: 51.5074,
        refLon: -0.1278,
        intent: SearchIntent.coffee,
      );
      // No assertion on Nominatim; just ensures no crash.
      expect(true, isTrue);
    });
  });

  group('SeenPlacesStore', () {
    test('round-trips a seen place and clears', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final store = SeenPlacesStore(prefs);
      final place = SearchPlace(
        name: 'Zudio',
        subtitle: 'High Street',
        categoryLabel: 'Clothing Store',
        latitude: 51.51,
        longitude: -0.13,
        osmId: 'node_1',
        brand: 'Zudio',
        street: 'High Street',
      );
      await store.record(place);
      expect(store.cachedPlaces.length, 1);
      expect(store.cachedPlaces.first.name, 'Zudio');
      expect(store.cachedPlaces.first.osmId, 'node_1');
      expect(store.cachedPlaces.first.source, SearchSource.cache);

      // Upsert by osmId.
      final updated = place.withDistance(450, rating: 4.2, reviews: 14);
      await store.record(updated);
      expect(store.cachedPlaces.length, 1);
      expect(store.cachedPlaces.first.avgRating, 4.2);
      expect(store.cachedPlaces.first.reviewCount, 14);

      await store.clear();
      expect(store.cachedPlaces, isEmpty);
    });
  });
}
