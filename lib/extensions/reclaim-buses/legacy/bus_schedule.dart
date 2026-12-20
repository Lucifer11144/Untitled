/// One bus schedule row from the bundled offline dataset
/// (`assets/data/bus_routes_in.json`, built from the Kaggle
/// `rohitgds/pan-india-bus-routes-35k-schedules-1000-cities` CSV, CC BY 4.0).
///
/// This is **intercity schedule data** (city → city). It is not stop-level /
/// GTFS data: there are no stop coordinates, no live GPS, and no guarantee a
/// bus serves a particular street address. The UI labels it as schedule data
/// so expectations stay honest.
class BusSchedule {
  const BusSchedule({
    required this.from,
    required this.to,
    required this.operator,
    required this.distanceKm,
    required this.durationMin,
    required this.busType,
    required this.departure,
    required this.arrival,
    this.departureMin = -1,
    this.arrivalMin = -1,
  });

  /// Origin city (e.g. "Chennai").
  final String from;

  /// Destination city (e.g. "Coimbatore").
  final String to;

  /// Operating company (e.g. "TNSTC", "KSRTC").
  final String operator;

  /// Route distance in kilometres, as published in the schedule.
  final double distanceKm;

  /// Scheduled duration in minutes.
  final int durationMin;

  /// Bus class as published (e.g. "AC", "Sleeper", "Non-AC", "Volvo").
  final String busType;

  /// Scheduled departure as `HH:MM`.
  final String departure;

  /// Scheduled arrival as `HH:MM`.
  final String arrival;

  /// Departure as minutes since midnight, parsed from [departure] for sorting.
  /// `-1` when the time could not be parsed.
  final int departureMin;

  /// Arrival as minutes since midnight, parsed from [arrival] for sorting.
  /// `-1` when the time could not be parsed.
  final int arrivalMin;

  /// Build a [BusSchedule] from a positional asset row plus the string tables.
  ///
  /// `row` is `[fromIdx, toIdx, operatorIdx, distanceKm, durationMin,
  /// typeIdx, depMin, arrMin]`.
  factory BusSchedule.fromRow(
    List<dynamic> row, {
    required List<String> cities,
    required List<String> operators,
    required List<String> busTypes,
  }) {
    if (row.length < 8) {
      throw ArgumentError('Bus schedule row needs 8 fields, got ${row.length}');
    }
    final fromIdx = (row[0] as num?)?.toInt() ?? 0;
    final toIdx = (row[1] as num?)?.toInt() ?? 0;
    final operatorIdx = (row[2] as num?)?.toInt() ?? 0;
    final typeIdx = (row[5] as num?)?.toInt() ?? 0;
    return BusSchedule(
      from: _resolve(cities, fromIdx),
      to: _resolve(cities, toIdx),
      operator: _resolve(operators, operatorIdx),
      distanceKm: (row[3] as num?)?.toDouble() ?? 0.0,
      durationMin: (row[4] as num?)?.toInt() ?? 0,
      busType: _resolve(busTypes, typeIdx),
      departure: hhmm((row[6] as num?)?.toInt() ?? -1),
      arrival: hhmm((row[7] as num?)?.toInt() ?? -1),
      departureMin: (row[6] as num?)?.toInt() ?? -1,
      arrivalMin: (row[7] as num?)?.toInt() ?? -1,
    );
  }

  String get durationLabel {
    final minutes = durationMin;
    if (minutes <= 0) return '';
    if (minutes < 60) return '$minutes min';
    return '${minutes ~/ 60} h ${minutes % 60} min';
  }

  /// "Dep 06:30 · Arr 11:45 · 310 km · TNSTC · AC · 5h 15m"
  String get summaryLine {
    final parts = <String>[];
    if (departure.isNotEmpty &&
        departure != '--:--' &&
        arrival.isNotEmpty &&
        arrival != '--:--') {
      parts.add('Dep $departure · Arr $arrival');
    }
    if (distanceKm > 0) {
      parts.add('${distanceKm.toStringAsFixed(0)} km');
    }
    if (operator.isNotEmpty) {
      parts.add(operator);
    }
    if (busType.isNotEmpty) {
      parts.add(busType);
    }
    if (durationMin > 0) {
      parts.add(durationLabel);
    }
    return parts.join(' · ');
  }
}

String _resolve(List<String> table, int index) {
  if (index < 0 || index >= table.length) return '';
  return table[index];
}

/// `HH:MM` from minutes since midnight; `--:--` when unparseable.
String hhmm(int minutesSinceMidnight) {
  if (minutesSinceMidnight < 0 || minutesSinceMidnight >= 24 * 60) {
    return '--:--';
  }
  final h = (minutesSinceMidnight ~/ 60).toString().padLeft(2, '0');
  final m = (minutesSinceMidnight % 60).toString().padLeft(2, '0');
  return '$h:$m';
}

/// Minutes since midnight from `HH:MM`; `-1` when unparseable.
int parseHhmm(String? value) {
  if (value == null || value.isEmpty || value == '--:--') return -1;
  final match = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(value);
  if (match == null) return -1;
  final h = int.tryParse(match.group(1)!) ?? -1;
  final m = int.tryParse(match.group(2)!) ?? -1;
  if (h < 0 || h > 23 || m < 0 || m > 59) return -1;
  return h * 60 + m;
}

/// Parses a free-form duration (e.g. "5h 30m", "330 min", "5.5") into minutes.
int parseDurationMinutes(dynamic value) {
  if (value == null) return 0;
  if (value is num) return value.toInt();
  final text = value.toString().trim();
  if (text.isEmpty) return 0;
  final lower = text.toLowerCase();
  int total = 0;
  var hasUnit = false;
  final hours = RegExp(r'(\d+(?:\.\d+)?)\s*h(?:r(?:s)?)?').firstMatch(lower);
  if (hours != null) {
    total += ((double.tryParse(hours.group(1)!) ?? 0) * 60).toInt();
    hasUnit = true;
  }
  final minutes = RegExp(r'(\d+(?:\.\d+)?)\s*m(?:in(?:s)?)?').firstMatch(lower);
  if (minutes != null) {
    total += (double.tryParse(minutes.group(1)!) ?? 0).toInt();
    hasUnit = true;
  }
  if (!hasUnit) {
    // Bare number: treat as minutes; a bare decimal (e.g. "5.5") reads as
    // hours, a common bus-duration shorthand.
    final digits = lower.replaceAll(RegExp(r'[^0-9.]'), '');
    final value = double.tryParse(digits) ?? 0;
    total = digits.contains('.') ? (value * 60).toInt() : value.toInt();
  }
  return total;
}

/// Parses a free-form distance (e.g. "120 km", "120") into kilometres.
double parseDistanceKm(dynamic value) {
  if (value == null) return 0.0;
  if (value is num) return value.toDouble();
  final text = value.toString().trim();
  if (text.isEmpty) return 0.0;
  final match = RegExp(r'([0-9]+(?:[.,][0-9]+)?)').firstMatch(text);
  if (match == null) return 0.0;
  return double.tryParse(match.group(1)!.replaceAll(',', '.')) ?? 0.0;
}
