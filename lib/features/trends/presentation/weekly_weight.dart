import 'package:opennutritracker/core/domain/entity/weight_log_entity.dart';

/// One week's average weight, Monday to Sunday.
class WeeklyWeight {
  /// The Monday the week starts on.
  final DateTime start;
  final double averageKg;

  /// Days weighed in that week.
  final int loggedDays;

  const WeeklyWeight({
    required this.start,
    required this.averageKg,
    required this.loggedDays,
  });
}

/// The average of the weights logged in each week, newest first. Days without
/// a weighing are left out; a week without any is not listed.
List<WeeklyWeight> weeklyWeights(
  List<WeightLogEntity> entries,
  DateTime today,
) {
  final end = DateTime(today.year, today.month, today.day);
  final byDay = <DateTime, double>{};
  for (final e in entries) {
    final day = DateTime(e.date.year, e.date.month, e.date.day);
    if (!day.isAfter(end)) byDay[day] = e.weightKg;
  }
  final byWeek = <DateTime, List<double>>{};
  for (final MapEntry(key: day, value: kg) in byDay.entries) {
    (byWeek[_mondayOf(day)] ??= []).add(kg);
  }
  final starts = byWeek.keys.toList()..sort((a, b) => b.compareTo(a));
  return [
    for (final start in starts)
      WeeklyWeight(
        start: start,
        averageKg:
            byWeek[start]!.reduce((a, b) => a + b) / byWeek[start]!.length,
        loggedDays: byWeek[start]!.length,
      ),
  ];
}

// By date, not by subtracting hours: a clock change would land on the wrong
// day.
DateTime _mondayOf(DateTime d) =>
    DateTime(d.year, d.month, d.day - (d.weekday - 1));
