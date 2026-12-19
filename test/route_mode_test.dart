import 'package:flutter_test/flutter_test.dart';
import 'package:voyager/core/models/route_mode.dart';

void main() {
  group('RouteMode matrix', () {
    test('defines the requested travel modes', () {
      final ids = RouteMode.all.map((m) => m.id).toSet();
      expect(ids, contains('walk_office'));
      expect(ids, contains('walk_casual'));
      expect(ids, contains('walk_exercise'));
      expect(ids, contains('walk_noon'));
      expect(ids, contains('walk_evening'));
      expect(ids, contains('walk_safety'));
      expect(ids, contains('car_normal'));
      expect(ids, contains('car_fast'));
      expect(ids, contains('car_emergency'));
      expect(ids, contains('bike'));
      expect(ids, contains('bicycle_casual'));
      expect(ids, contains('bicycle_competition'));
      expect(ids, contains('bus'));
    });

    test('walk sub-modes are Exercise, Office, Casual, Noon, Evening, Safety', () {
      final walks = RouteMode.all.where((m) => m.travelMode == TravelMode.walk).toList();
      expect(walks.length, 6);
      expect(walks.map((m) => m.subMode).toSet(),
          equals({'Exercise', 'Office', 'Casual', 'Noon', 'Evening', 'Safety'}));
    });

    test('driving sub-modes are Normal, Fast, Emergency', () {
      final cars = RouteMode.all.where((m) => m.travelMode == TravelMode.car).toList();
      expect(cars.length, 3);
      expect(cars.map((m) => m.subMode).toSet(),
          equals({'Normal', 'Fast', 'Emergency'}));
    });

    test('bicycle sub-modes are Casual, Competition', () {
      final bikes = RouteMode.all.where((m) => m.travelMode == TravelMode.bicycle).toList();
      expect(bikes.length, 2);
      expect(bikes.map((m) => m.subMode).toSet(), equals({'Casual', 'Competition'}));
    });

    test('bus mode has no road profile and is flagged isBus', () {
      final bus = RouteMode.fromId('bus');
      expect(bus.travelMode, TravelMode.bus);
      expect(bus.isBus, isTrue);
      expect(bus.orsProfile, isNull);
      expect(bus.tomTomTravelMode, isNull);
    });

    test('emergency mode is flagged isEmergency', () {
      expect(RouteMode.fromId('car_emergency').isEmergency, isTrue);
      expect(RouteMode.fromId('car_normal').isEmergency, isFalse);
      expect(RouteMode.fromId('bus').isEmergency, isFalse);
    });

    test('default mode is walk_casual', () {
      expect(RouteMode.defaultMode.id, 'walk_casual');
    });

    test('unknown id falls back to default mode', () {
      expect(RouteMode.fromId('does_not_exist').id, RouteMode.defaultMode.id);
    });

    test('displayLabel joins label and sub-mode with middot', () {
      expect(RouteMode.fromId('walk_noon').displayLabel, 'Walk · Noon');
      expect(RouteMode.fromId('car_normal').displayLabel, 'Car · Normal');
      expect(RouteMode.fromId('bike').displayLabel, 'Bike');
    });
  });

  group('TravelMode enum', () {
    test('includes bus', () {
      expect(TravelMode.values, contains(TravelMode.bus));
    });
  });
}
