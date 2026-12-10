// Ported from Loop Habit Tracker 2.3.1 (https://github.com/iSoron/uhabits),
// copyright (C) Alinson Santos Xavier and contributors, GPL-3.0-or-later.

import 'dart:math' as math;

import 'package:opennutritracker/features/habits/domain/habit.dart';

enum Bucket { day, week, month, quarter, year }

/// The first day of the [bucket] that [day] is in. [firstWeekday] is 1 for
/// Monday.
Day startOf(Bucket bucket, Day day, int firstWeekday) {
  final date = dateOf(day);
  return switch (bucket) {
    Bucket.day => day,
    Bucket.week => day - (date.weekday - firstWeekday + 7) % 7,
    Bucket.month => dayOf(DateTime(date.year, date.month)),
    Bucket.quarter => dayOf(DateTime(date.year, (date.month - 1) ~/ 3 * 3 + 1)),
    Bucket.year => dayOf(DateTime(date.year)),
  };
}

class BucketValue {
  final Day start;
  final double value;

  const BucketValue(this.start, this.value);
}

/// The days that have something, up to today: entries in the future are not
/// part of the charts.
Day _oldest(Habit habit, Day today) =>
    habit.stats(today).computed.keys.fold(today, (a, b) => b < a ? b : a);

/// The average score in each [bucket], newest first.
List<BucketValue> scoresBy(
  Habit habit,
  Bucket bucket,
  Day today,
  int firstWeekday,
) {
  final stats = habit.stats(today);
  final sums = <Day, (double, int)>{};
  final oldest = _oldest(habit, today);
  for (var day = today; day >= oldest; day--) {
    final key = startOf(bucket, day, firstWeekday);
    final (sum, count) = sums[key] ?? (0.0, 0);
    sums[key] = (sum + stats.scoreOn(day), count + 1);
  }
  return [
    for (final e in sums.entries) BucketValue(e.key, e.value.$1 / e.value.$2),
  ];
}

double _worth(Habit habit, HabitEntry? entry) {
  final value = entry?.value ?? EntryValue.unknown;
  if (!habit.isNumerical) return value == EntryValue.yesManual ? 1 : 0;
  return value == EntryValue.skip ? 0 : math.max(0, value) / 1000;
}

/// What each [bucket] adds up to (the days done, for yes or no), newest first.
List<BucketValue> totalsBy(
  Habit habit,
  Bucket bucket,
  Day today,
  int firstWeekday,
) {
  final computed = habit.stats(today).computed;
  final sums = <Day, double>{};
  final oldest = _oldest(habit, today);
  for (var day = today; day >= oldest; day--) {
    final key = startOf(bucket, day, firstWeekday);
    sums[key] = (sums[key] ?? 0) + _worth(habit, computed[day]);
  }
  return [for (final e in sums.entries) BucketValue(e.key, e.value)];
}

class TargetProgress {
  final Bucket bucket;
  final double value;
  final double target;

  const TargetProgress(this.bucket, this.value, this.target);
}

/// How far along a measurable habit is today, this week and so on.
List<TargetProgress> targetsOf(Habit habit, Day today, int firstWeekday) {
  final computed = habit.stats(today).computed;
  final denominator = habit.frequency.denominator;
  final daily = habit.targetValue / denominator;
  final date = dateOf(today);
  final daysInMonth = DateTime.utc(date.year, date.month + 1, 0).day;
  final daysInYear =
      dayOf(DateTime(date.year + 1)) - dayOf(DateTime(date.year));
  final monthly = denominator == 30 || denominator == 31;
  final result = <TargetProgress>[];
  for (final (bucket, days, weeks, months) in [
    (Bucket.day, 1, 0, 0),
    (Bucket.week, 7, 1, 0),
    (Bucket.month, daysInMonth, daysInMonth ~/ 7, 1),
    (Bucket.quarter, 91, 13, 3),
    (Bucket.year, daysInYear, 52, 12),
  ]) {
    if (bucket == Bucket.day && denominator > 1) continue;
    if (bucket == Bucket.week && denominator > 7) continue;
    final start = startOf(bucket, today, firstWeekday);
    // A goal that changed inside this period: each day counts at its own.
    final changed =
        habit.pastGoals.isNotEmpty && habit.pastGoals.last.until >= start;
    double dailyOn(Day d) => changed
        ? habit.targetOn(d) / habit.frequencyOn(d).denominator
        : daily;
    var target = changed
        ? [for (var d = start; d < start + days; d++) dailyOn(d)].fold(
            0.0,
            (a, b) => a + b,
          )
        : switch (denominator) {
            7 when weeks > 0 => habit.targetValue * weeks,
            _ when monthly && months > 0 => habit.targetValue * months,
            _ => daily * days,
          };
    var value = 0.0;
    for (var d = start; d <= today; d++) {
      value += _worth(habit, computed[d]);
      if (computed[d]?.value == EntryValue.skip) target -= dailyOn(d);
    }
    result.add(TargetProgress(bucket, value, math.max(0, target)));
  }
  return result;
}

/// For each month (by its first day), what was entered on each weekday, Monday
/// first.
Map<Day, List<double>> weekdayFrequency(Habit habit) {
  final result = <Day, List<double>>{};
  for (final e in habit.entries.entries) {
    final worth = _worth(habit, e.value);
    if (worth == 0) continue;
    final month = startOf(Bucket.month, e.key, 1);
    (result[month] ??= List.filled(7, 0))[dateOf(e.key).weekday - 1] += worth;
  }
  return result;
}

/// How many times each weekday falls in the month starting on [month], Monday
/// first.
List<int> weekdaysIn(Day month) {
  final counts = List.filled(7, 0);
  final date = dateOf(month);
  final next = dayOf(DateTime(date.year, date.month + 1));
  for (var d = month; d < next; d++) {
    counts[dateOf(d).weekday - 1]++;
  }
  return counts;
}

/// How often the habit was done, in all.
int totalCount(Habit habit) =>
    habit.entries.values.where((e) => _worth(habit, e) > 0).length;

enum Square { off, on, dimmed, hatched, grey }

/// [day] picks the target it had then; without one, today's.
Square squareOf(Habit habit, HabitEntry? entry, [Day? day]) {
  final value = entry?.value ?? EntryValue.unknown;
  if (value == EntryValue.skip) return Square.hatched;
  if (!habit.isNumerical) {
    return switch (value) {
      EntryValue.yesManual => Square.on,
      EntryValue.yesAuto => Square.dimmed,
      _ => Square.off,
    };
  }
  if (value == EntryValue.unknown) return Square.off;
  final amount = value / 1000;
  final target = day == null ? habit.targetValue : habit.targetOn(day);
  final met = habit.targetType == TargetType.atLeast
      ? amount >= target
      : amount <= target;
  return met ? Square.on : Square.grey;
}

/// Every habit as one CSV: a row for each day that has something.
String habitsToCsv(List<Habit> habits) {
  String quoted(String s) {
    // A leading =, + or @ would be run as a formula by a spreadsheet.
    final safe = RegExp(r'^[=+\-@\t\r]').hasMatch(s) ? "'$s" : s;
    return '"${safe.replaceAll('"', '""')}"';
  }

  final out = StringBuffer('Habit,Date,Value,Unit,Notes\r\n');
  for (final h in habits) {
    for (final day in h.entries.keys.toList()..sort()) {
      final e = h.entries[day]!;
      final value = switch (e.value) {
        EntryValue.unknown => '',
        EntryValue.skip => 'Skip',
        final v when h.isNumerical => '${v / 1000}',
        EntryValue.yesManual => 'Yes',
        _ => 'No',
      };
      final date = dateOf(day).toIso8601String().substring(0, 10);
      out.write(
        '${quoted(h.name)},$date,$value,${quoted(h.unit)},'
        '${quoted(e.notes)}\r\n',
      );
    }
  }
  return out.toString();
}
