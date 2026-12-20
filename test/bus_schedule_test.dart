import 'package:flutter_test/flutter_test.dart';
import 'package:voyager/extensions/reclaim-buses/legacy/bus_schedule.dart';
import 'package:voyager/extensions/reclaim-buses/legacy/bus_schedule_store.dart';

/// Mirrors the store's private `_cityKey` for the test cities only.
String _testCityKey(String input) {
  var key = input.toLowerCase().replaceAll(RegExp(r'[^a-z0-9\s]'), ' ');
  key = key.replaceAll(RegExp(r'\s+'), ' ').trim();
  return key;
}

void main() {
  group('BusSchedule', () {
    final cities = ['Chennai', 'Coimbatore', 'Madurai'];
    final operators = ['TNSTC', 'KSRTC'];
    final busTypes = ['AC', 'Sleeper', 'Non-AC'];

    test('fromRow builds a schedule from a positional asset row', () {
      // [fromIdx, toIdx, operatorIdx, distanceKm, durationMin,
      //  typeIdx, depMin, arrMin]
      final row = [0, 1, 0, 420.5, 480, 0, 390, 750];
      final schedule = BusSchedule.fromRow(
        row,
        cities: cities,
        operators: operators,
        busTypes: busTypes,
      );
      expect(schedule.from, 'Chennai');
      expect(schedule.to, 'Coimbatore');
      expect(schedule.operator, 'TNSTC');
      expect(schedule.distanceKm, 420.5);
      expect(schedule.durationMin, 480);
      expect(schedule.busType, 'AC');
      expect(schedule.departure, '06:30');
      expect(schedule.arrival, '12:30');
      expect(schedule.departureMin, 390);
      expect(schedule.arrivalMin, 750);
    });

    test('fromRow resolves out-of-range indexes to empty strings', () {
      final row = [99, 99, 99, 0, 0, 99, -1, -1];
      final schedule = BusSchedule.fromRow(
        row,
        cities: cities,
        operators: operators,
        busTypes: busTypes,
      );
      expect(schedule.from, '');
      expect(schedule.to, '');
      expect(schedule.operator, '');
      expect(schedule.busType, '');
      expect(schedule.departure, '--:--');
      expect(schedule.arrival, '--:--');
    });

    test('durationLabel formats minutes', () {
      final schedule = BusSchedule(
        from: 'A', to: 'B', operator: 'X', distanceKm: 10, durationMin: 45,
        busType: 'AC', departure: '06:00', arrival: '06:45',
      );
      expect(schedule.durationLabel, '45 min');

      final long = BusSchedule(
        from: 'A', to: 'B', operator: 'X', distanceKm: 10, durationMin: 135,
        busType: 'AC', departure: '06:00', arrival: '08:15',
      );
      expect(long.durationLabel, '2 h 15 min');
    });

    test('summaryLine joins the published fields', () {
      final schedule = BusSchedule(
        from: 'Chennai', to: 'Coimbatore', operator: 'TNSTC',
        distanceKm: 420, durationMin: 480, busType: 'AC',
        departure: '06:30', arrival: '12:30',
      );
      expect(
        schedule.summaryLine,
        'Dep 06:30 · Arr 12:30 · 420 km · TNSTC · AC · 8 h 0 min',
      );
    });

    test('summaryLine omits empty fields', () {
      final schedule = BusSchedule(
        from: 'A', to: 'B', operator: '', distanceKm: 0, durationMin: 0,
        busType: '', departure: '--:--', arrival: '--:--',
      );
      expect(schedule.summaryLine, '');
    });
  });

  group('time and duration parsing', () {
    test('parseHhmm', () {
      expect(parseHhmm('06:30'), 390);
      expect(parseHhmm('00:00'), 0);
      expect(parseHhmm('23:59'), 23 * 60 + 59);
      expect(parseHhmm(''), -1);
      expect(parseHhmm('--:--'), -1);
      expect(parseHhmm('25:00'), -1);
      expect(parseHhmm('12:60'), -1);
      expect(parseHhmm(null), -1);
    });

    test('hhmm', () {
      expect(hhmm(390), '06:30');
      expect(hhmm(0), '00:00');
      expect(hhmm(-1), '--:--');
      expect(hhmm(24 * 60), '--:--');
    });

    test('parseDurationMinutes', () {
      expect(parseDurationMinutes('5h 30m'), 330);
      expect(parseDurationMinutes('330 min'), 330);
      expect(parseDurationMinutes('5.5'), 330);
      expect(parseDurationMinutes('45'), 45);
      expect(parseDurationMinutes(''), 0);
      expect(parseDurationMinutes(null), 0);
    });

    test('parseDistanceKm', () {
      expect(parseDistanceKm('420.5 km'), 420.5);
      expect(parseDistanceKm('420'), 420.0);
      expect(parseDistanceKm(''), 0.0);
      expect(parseDistanceKm(null), 0.0);
    });
  });

  group('city key normalization', () {
    test('TN city detection handles aliases', () {
      expect(BusScheduleStore.isTnCity('Chennai'), isTrue);
      expect(BusScheduleStore.isTnCity('Madras'), isTrue); // alias → Chennai
      expect(BusScheduleStore.isTnCity('Bangalore'), isFalse); // Karnataka
      expect(BusScheduleStore.isTnCity('Bengaluru'), isFalse); // Karnataka
      expect(BusScheduleStore.isTnCity('London'), isFalse);
    });
  });

  group('BusScheduleStore', () {
    List<BusSchedule> schedules() => [
          BusSchedule(
            from: 'Chennai', to: 'Coimbatore', operator: 'TNSTC',
            distanceKm: 420, durationMin: 480, busType: 'AC',
            departure: '06:30', arrival: '12:30',
            departureMin: 390, arrivalMin: 750,
          ),
          BusSchedule(
            from: 'Madurai', to: 'Coimbatore', operator: 'KSRTC',
            distanceKm: 200, durationMin: 240, busType: 'Non-AC',
            departure: '08:00', arrival: '12:00',
            departureMin: 480, arrivalMin: 720,
          ),
          BusSchedule(
            from: 'Bengaluru', to: 'Chennai', operator: 'TNSTC',
            distanceKm: 350, durationMin: 420, busType: 'AC',
            departure: '22:00', arrival: '05:00',
            departureMin: 1320, arrivalMin: 300,
          ),
          BusSchedule(
            from: 'Chennai', to: 'Coimbatore', operator: 'KSRTC',
            distanceKm: 420, durationMin: 500, busType: 'Sleeper',
            departure: '10:00', arrival: '18:20',
            departureMin: 600, arrivalMin: 1100,
          ),
        ];

    /// Builds a [BusScheduleData] with the same indexes the parser produces.
    BusScheduleData buildData(List<BusSchedule> scheduleList) {
      final byTo = <String, List<int>>{};
      final byFrom = <String, List<int>>{};
      for (var i = 0; i < scheduleList.length; i++) {
        final s = scheduleList[i];
        byTo.putIfAbsent(_testCityKey(s.to), () => []).add(i);
        byFrom.putIfAbsent(_testCityKey(s.from), () => []).add(i);
      }
      return BusScheduleData(scheduleList, byTo, byFrom);
    }

    test('query returns schedules reaching a destination', () {
      final store = BusScheduleStore.fromData(buildData(schedules()));
      final results = store.query(to: 'Coimbatore');
      expect(results.length, 3);
      expect(results.every((s) => s.to == 'Coimbatore'), isTrue);
    });

    test('query filters by origin when provided', () {
      final store = BusScheduleStore.fromData(buildData(schedules()));
      final results = store.query(from: 'Madurai', to: 'Coimbatore');
      expect(results.length, 1);
      expect(results.first.from, 'Madurai');
      expect(results.first.operator, 'KSRTC');
    });

    test('query sorts by earliest departure then shortest duration', () {
      final store = BusScheduleStore.fromData(buildData(schedules()));
      final results = store.query(to: 'Coimbatore');
      expect(results.map((s) => s.departure), ['06:30', '08:00', '10:00']);
    });

    test('query with unknown destination returns empty', () {
      final store = BusScheduleStore.fromData(buildData(schedules()));
      expect(store.query(to: 'Nowhere'), isEmpty);
    });

    test('origin match ranks first', () {
      final store = BusScheduleStore.fromData(buildData(schedules()));
      final results = store.query(from: 'Chennai', to: 'Coimbatore');
      expect(results.length, 2);
      expect(results.every((s) => s.from == 'Chennai'), isTrue);
      // 06:30 before 10:00
      expect(results.map((s) => s.departure), ['06:30', '10:00']);
    });

    test('destinationCities and originCities list known cities', () {
      final store = BusScheduleStore.fromData(buildData(schedules()));
      expect(store.destinationCities, contains('Coimbatore'));
      expect(store.destinationCities, contains('Chennai'));
      expect(store.originCities, contains('Chennai'));
      expect(store.originCities, contains('Bengaluru'));
      expect(store.count, 4);
    });
  });
}
