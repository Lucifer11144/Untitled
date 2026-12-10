import '../models/models.dart';

class SearchService {
  const SearchService();

  static const _places = <Place>[
    Place(
      name: 'The British Museum',
      subtitle: 'Great Russell Street · 1.2 km',
      category: 'Culture',
      latitude: 51.5194,
      longitude: -0.1270,
      accessibility: ['Step-free entrance', 'Lift access', 'Quiet hours'],
    ),
    Place(
      name: 'Soho Square',
      subtitle: 'Soho · 0.8 km',
      category: 'Park',
      latitude: 51.5153,
      longitude: -0.1322,
      accessibility: ['Level paths', 'Benches', 'Rest points'],
    ),
    Place(
      name: 'King’s Cross Station',
      subtitle: 'Euston Road · 2.4 km',
      category: 'Transit',
      latitude: 51.5308,
      longitude: -0.1238,
      accessibility: ['Step-free platform', 'Staff assistance', 'Accessible toilets'],
    ),
    Place(
      name: 'Tate Modern',
      subtitle: 'Bankside · 1.9 km',
      category: 'Culture',
      latitude: 51.5076,
      longitude: -0.0994,
      accessibility: ['Wheelchair access', 'Lifts', 'Assisted listening'],
    ),
    Place(
      name: 'Hyde Park',
      subtitle: 'Serpentine Road · 3.1 km',
      category: 'Park',
      latitude: 51.5073,
      longitude: -0.1657,
      accessibility: ['Paved routes', 'Accessible toilets', 'Rest points'],
    ),
    Place(
      name: 'Granary Square',
      subtitle: 'King’s Cross · 2.7 km',
      category: 'Food',
      latitude: 51.5355,
      longitude: -0.1255,
      accessibility: ['Level access', 'Outdoor seating', 'Quiet mornings'],
    ),
    Place(
      name: 'Royal National Theatre',
      subtitle: 'South Bank · 1.6 km',
      category: 'Culture',
      latitude: 51.5072,
      longitude: -0.1140,
      accessibility: ['Step-free', 'Audio description', 'Captioned shows'],
    ),
    Place(
      name: 'Covent Garden',
      subtitle: 'Covent Garden · 0.6 km',
      category: 'Food',
      latitude: 51.5117,
      longitude: -0.1240,
      accessibility: ['Level access', 'Lifts to platforms', 'Quiet mornings'],
    ),
  ];

  Future<List<Place>> search(String query) async {
    await Future<void>.delayed(const Duration(milliseconds: 220));
    final normalized = query.trim().toLowerCase();
    if (normalized.isEmpty) return _places;
    return _places.where((place) {
      return place.name.toLowerCase().contains(normalized) ||
          place.category.toLowerCase().contains(normalized) ||
          place.subtitle.toLowerCase().contains(normalized);
    }).toList();
  }

  List<Place> get suggestions => _places.take(4).toList();
}
