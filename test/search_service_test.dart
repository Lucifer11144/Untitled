import 'package:flutter_test/flutter_test.dart';
import 'package:untitled/core/services/search_service.dart';

void main() {
  group('SearchService', () {
    test('returns suggestions for an empty query', () async {
      const service = SearchService();
      final results = await service.search('  ');
      expect(results, isNotEmpty);
      expect(service.suggestions, isNotEmpty);
    });

    test('filters by name, category, and subtitle', () async {
      const service = SearchService();

      final byName = await service.search('tate');
      expect(byName.map((place) => place.name), contains('Tate Modern'));

      final byCategory = await service.search('park');
      expect(byCategory, isNotEmpty);
      expect(
        byCategory.every((place) => place.category == 'Park'),
        isTrue,
      );

      final bySubtitle = await service.search('bankside');
      expect(bySubtitle, isNotEmpty);
    });

    test('returns an empty list when nothing matches', () async {
      const service = SearchService();
      final results = await service.search('zzzz-not-a-place');
      expect(results, isEmpty);
    });
  });
}
