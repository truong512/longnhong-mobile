import 'package:health/health.dart';

class HealthService {
  final Health _health = Health();

  Future<bool> requestStepsPermission() async {
    const types = [HealthDataType.STEPS];
    const perms = [HealthDataAccess.READ];
    final has = await _health.hasPermissions(types, permissions: perms) ?? false;
    if (!has) {
      return await _health.requestAuthorization(types, permissions: perms);
    }
    return true;
  }

  Future<bool> requestPermissions() async {
    final types = <HealthDataType>[
      HealthDataType.STEPS,
      HealthDataType.ACTIVE_ENERGY_BURNED,
      HealthDataType.BODY_MASS_INDEX,
      HealthDataType.HEIGHT,
      HealthDataType.WEIGHT,
      HealthDataType.HEART_RATE,
      HealthDataType.DISTANCE_WALKING_RUNNING,
    ];

    final permissions = types.map((t) => HealthDataAccess.READ).toList();

    final has = await _health.hasPermissions(types, permissions: permissions) ?? false;
    if (!has) {
      return await _health.requestAuthorization(types, permissions: permissions);
    }
    return true;
  }

  Future<int> getTodaySteps() async {
    final now = DateTime.now();
    final startOfDay = DateTime(now.year, now.month, now.day);

    // Request only steps permission to reduce chance of denial due to extra types
    if (!(await requestStepsPermission())) {
      throw Exception('Health data access permission denied. Please enable access in system settings.');
      // return 0; // Unreachable but keeps return type consistent
    }

    int total = await _health.getTotalStepsInInterval(startOfDay, now) ?? 0;
    if (total > 0) return total;

    // Fallback: compute via per-day map to ensure consistency and robust de-duplication
    try {
      final Map<DateTime, int> byDay = await getDailyStepsMap(start: startOfDay, end: now);
      return byDay.values.fold<int>(0, (a, b) => a + b);
    } catch (_) {
      return 0;
    }
  }

  Future<int> getStepsForRange({required DateTime start, required DateTime end}) async {
    // Normalize to avoid invalid intervals
    if (end.isBefore(start)) return 0;

    if (!(await requestStepsPermission())) {
      throw Exception('Health data access permission denied. Please enable access in system settings.');
    }

    // Derive from per-day totals to ensure consistency with getDailyStepsMap
    try {
      final Map<DateTime, int> byDay = await getDailyStepsMap(start: start, end: end);
      return byDay.values.fold<int>(0, (a, b) => a + b);
    } catch (_) {
      return 0;
    }
  }

  Future<Map<HealthDataType, List<HealthDataPoint>>> getTodayMetrics() async {
    final now = DateTime.now();
    final startOfDay = DateTime(now.year, now.month, now.day);

    if (!(await requestPermissions())) {
      return {};
    }

    final types = <HealthDataType>[
      HealthDataType.STEPS,
      HealthDataType.ACTIVE_ENERGY_BURNED,
      HealthDataType.DISTANCE_WALKING_RUNNING,
      HealthDataType.HEART_RATE,
      HealthDataType.HEIGHT,
      HealthDataType.WEIGHT,
      HealthDataType.BODY_MASS_INDEX,
    ];

    final List<HealthDataPoint> data = await _health.getHealthDataFromTypes(startTime: startOfDay, endTime: now, types: types);
    final List<HealthDataPoint> deduped = _dedupeHealthPoints(data);

    final Map<HealthDataType, List<HealthDataPoint>> byType = {};
    for (final p in deduped) {
      byType.putIfAbsent(p.type, () => []).add(p);
    }
    return byType;
  }

  /// Returns a map of local-date -> steps for each day overlapping [start, end].
  /// Keys are DateTime at midnight local time. Missing days will be absent (treated as 0).
  Future<Map<DateTime, int>> getDailyStepsMap({required DateTime start, required DateTime end}) async {
    if (end.isBefore(start)) return {};

    if (!(await requestStepsPermission())) {
      throw Exception('Health data access permission denied. Please enable access in system settings.');
    }

    final Map<DateTime, int> stepsByDay = <DateTime, int>{};
    final DateTime firstDay = DateTime(start.year, start.month, start.day);
    final DateTime lastDay = DateTime(end.year, end.month, end.day);

    for (DateTime cursor = firstDay; !cursor.isAfter(lastDay); cursor = DateTime(cursor.year, cursor.month, cursor.day + 1)) {
      final DateTime dayMidnight = DateTime(cursor.year, cursor.month, cursor.day);
      final DateTime dayStart = dayMidnight.isBefore(start) ? start : dayMidnight;
      final DateTime nextMidnight = dayMidnight.add(const Duration(days: 1));
      final DateTime dayEnd = nextMidnight.isAfter(end) ? end : nextMidnight;
      if (!dayEnd.isAfter(dayStart)) continue;

      int dayTotal = 0;
      try {
        dayTotal = await _health.getTotalStepsInInterval(dayStart, dayEnd) ?? 0;
      } catch (_) {
        dayTotal = 0;
      }

      if (dayTotal == 0) {
        // Fallback to manual aggregation for this specific day using minute-wise union across sources
        try {
          final List<HealthDataPoint> points = await _health.getHealthDataFromTypes(
            startTime: dayStart,
            endTime: dayEnd,
            types: const [HealthDataType.STEPS],
          );
          dayTotal = _computeStepsForDayFromPointsUsingMinuteMax(points, dayStart, dayEnd);
        } catch (_) {
          dayTotal = 0;
        }
      }

      if (dayTotal > 0) {
        stepsByDay[dayMidnight] = dayTotal;
      }
    }

    return stepsByDay;
  }

  /// Coerces the `health` package value types to an integer step count.
  /// Supports both legacy numeric values and the newer `NumericHealthValue` in v12+.
  int? _coerceHealthValueToInt(dynamic value) {
    if (value == null) return null;
    if (value is num) return value.toInt();
    // Newer health versions wrap numeric values in `NumericHealthValue`.
    // Use duck-typing to avoid hard dependency on specific class symbols.
    try {
      // Many `NumericHealthValue` implementations expose `numericValue`.
      final dynamic numeric = (value as dynamic).numericValue;
      if (numeric is num) return numeric.toInt();
    } catch (_) {}
    // Fallback: some implementations expose `toJson()` with a `numericValue` or plain number.
    try {
      final dynamic json = (value as dynamic).toJson();
      if (json is Map && json['numericValue'] is num) {
        return (json['numericValue'] as num).toInt();
      }
      if (json is num) return json.toInt();
    } catch (_) {}
    return null;
  }

  String _composeSourceKey(HealthDataPoint p) {
    final String id = p.sourceId.trim();
    final String name = p.sourceName.trim();
    return id.isNotEmpty ? id : (name.isNotEmpty ? name : 'unknown');
  }

  // Removed _aggregateDailyStepsAvoidingDuplicates and its helper in favor of
  // minute-wise union across sources within a day.

  /// Dedupe health datapoints across sources and identical events.
  /// Uses a stable key built from type, time range, normalized value and source identity.
  List<HealthDataPoint> _dedupeHealthPoints(List<HealthDataPoint> points) {
    final Set<String> seen = <String>{};
    final List<HealthDataPoint> result = <HealthDataPoint>[];
    for (final HealthDataPoint p in points) {
      final String sourceKey = _composeSourceKey(p);
      final String key = _composeGenericDedupeKey(p, sourceKey);
      if (seen.add(key)) {
        result.add(p);
      }
    }
    return result;
  }

  String _composeGenericDedupeKey(HealthDataPoint p, String sourceKey) {
    final int from = p.dateFrom.millisecondsSinceEpoch;
    final int to = p.dateTo.millisecondsSinceEpoch;
    final String type = p.type.toString();
    final String valueKey = _valueKey(p.value);
    return '$type|$from|$to|$valueKey|$sourceKey';
  }

  String _valueKey(dynamic value) {
    if (value == null) return 'null';
    if (value is num) return 'n:${value.toString()}';
    try {
      final dynamic numeric = (value as dynamic).numericValue;
      if (numeric is num) return 'n:${numeric.toString()}';
    } catch (_) {}
    try {
      final dynamic json = (value as dynamic).toJson();
      return 'j:${json.toString()}';
    } catch (_) {}
    return 's:${value.toString()}';
  }

  /// Distributes steps across minutes for each point per source and takes max across sources
  /// per minute, summing for the day's total. This approximates Apple's/Google's union logic
  /// for overlapping contributions from multiple devices.
  int _computeStepsForDayFromPointsUsingMinuteMax(List<HealthDataPoint> points, DateTime dayStart, DateTime dayEnd) {
    // Build per-source per-minute arrays
    final Map<String, Map<int, double>> sourceToMinuteSteps = <String, Map<int, double>>{};
    for (final HealthDataPoint p in points) {
      if (p.type != HealthDataType.STEPS) continue;
      final int? steps = _coerceHealthValueToInt(p.value);
      if (steps == null || steps <= 0) continue;

      final String source = _composeSourceKey(p);
      final DateTime start = p.dateFrom.isBefore(dayStart) ? dayStart : p.dateFrom;
      final DateTime end = p.dateTo.isAfter(dayEnd) ? dayEnd : p.dateTo;
      if (!end.isAfter(start)) continue;

      // Distribute steps evenly across minutes in interval
      final int startMinute = (start.millisecondsSinceEpoch ~/ 60000);
      final int endMinute = (end.millisecondsSinceEpoch ~/ 60000);
      final int minutes = (endMinute - startMinute).clamp(1, 24 * 60);
      final double perMinute = steps / minutes;
      final Map<int, double> minuteMap = sourceToMinuteSteps.putIfAbsent(source, () => <int, double>{});
      for (int m = startMinute; m < startMinute + minutes; m++) {
        final double current = minuteMap[m] ?? 0.0;
        if (perMinute > current) {
          minuteMap[m] = perMinute;
        }
      }
    }

    if (sourceToMinuteSteps.isEmpty) return 0;

    // For each minute, take max among sources
    final int dayStartMinute = (dayStart.millisecondsSinceEpoch ~/ 60000);
    final int dayEndMinute = (dayEnd.millisecondsSinceEpoch ~/ 60000);
    int minutesInDay = (dayEndMinute - dayStartMinute).clamp(0, 24 * 60);
    if (minutesInDay <= 0) return 0;

    double total = 0.0;
    for (int m = dayStartMinute; m < dayStartMinute + minutesInDay; m++) {
      double maxAtMinute = 0.0;
      for (final Map<int, double> minuteMap in sourceToMinuteSteps.values) {
        final double v = minuteMap[m] ?? 0.0;
        if (v > maxAtMinute) maxAtMinute = v;
      }
      total += maxAtMinute;
    }

    return total.round();
  }

  /// Debug utility: dumps raw points and computed totals for a specific day.
  /// Intended for on-device logging to verify deduplication.
  Future<String> debugDailyStepsBreakdown(DateTime day) async {
    final DateTime dayStart = DateTime(day.year, day.month, day.day);
    final DateTime dayEnd = dayStart.add(const Duration(days: 1));

    if (!(await requestStepsPermission())) {
      return 'Permission denied';
    }

    final StringBuffer buf = StringBuffer();
    buf.writeln('--- Steps Debug ${dayStart.toIso8601String().substring(0, 10)} ---');

    int platformTotal = 0;
    try {
      platformTotal = await _health.getTotalStepsInInterval(dayStart, dayEnd) ?? 0;
    } catch (_) {}
    buf.writeln('Platform total: $platformTotal');

    List<HealthDataPoint> points = const [];
    try {
      points = await _health.getHealthDataFromTypes(startTime: dayStart, endTime: dayEnd, types: const [HealthDataType.STEPS]);
    } catch (_) {}
    buf.writeln('Raw points: ${points.length}');

    final Map<String, List<HealthDataPoint>> bySource = <String, List<HealthDataPoint>>{};
    for (final p in points) {
      if (p.type != HealthDataType.STEPS) continue;
      final String s = _composeSourceKey(p);
      bySource.putIfAbsent(s, () => <HealthDataPoint>[]).add(p);
    }
    bySource.forEach((s, list) {
      int sum = 0;
      for (final p in list) {
        sum += _coerceHealthValueToInt(p.value) ?? 0;
      }
      buf.writeln('Source $s: ${list.length} points, sum=${sum}');
      for (final p in list.take(20)) {
        final int v = _coerceHealthValueToInt(p.value) ?? 0;
        buf.writeln('  ${p.dateFrom.toIso8601String()}..${p.dateTo.toIso8601String()} -> $v');
      }
      if (list.length > 20) buf.writeln('  ...');
    });

    final int unionTotal = _computeStepsForDayFromPointsUsingMinuteMax(points, dayStart, dayEnd);
    buf.writeln('Union total (minute-wise max): $unionTotal');

    return buf.toString();
  }
}
