// Ported from Loop Habit Tracker 2.3.1 (https://github.com/iSoron/uhabits),
// copyright (C) Alinson Santos Xavier and contributors, GPL-3.0-or-later.

import 'dart:math' as math;

import 'package:opennutritracker/features/habits/domain/habit.dart';

/// A run of days that satisfies the habit's frequency.
class HabitInterval {
  final Day begin;
  final Day center;
  final Day end;

  const HabitInterval(this.begin, this.center, this.end);

  @override
  bool operator ==(Object other) =>
      other is HabitInterval &&
      other.begin == begin &&
      other.center == center &&
      other.end == end;

  @override
  int get hashCode => Object.hash(begin, center, end);

  @override
  String toString() => 'HabitInterval($begin, $center, $end)';
}

class HabitStreak {
  final Day start;
  final Day end;

  const HabitStreak(this.start, this.end);

  int get length => end - start + 1;
}

int _daysInMonth(DateTime date) =>
    DateTime.utc(date.year, date.month + 1, 0).day;

/// The intervals in which the habit was done often enough, newest first.
/// [done] holds the days it was, newest first.
List<HabitInterval> buildIntervals(HabitFrequency frequency, List<Day> done) {
  final intervals = <HabitInterval>[];
  for (var i = frequency.numerator - 1; i < done.length; i++) {
    final begin = done[i];
    final center = done[i - frequency.numerator + 1];
    var size = frequency.denominator;
    if (size == 30 || size == 31) {
      final date = dateOf(begin);
      final length = _daysInMonth(date);
      size = date.day == length ? _daysInMonth(dateOf(begin + 1)) : length;
    }
    if (center - begin < size) {
      intervals.add(HabitInterval(begin, center, begin + size - 1));
    }
  }
  return intervals;
}

/// Slides intervals back in time, where that closes the gap to the next, so
/// streaks come out as long as they can.
void snapIntervalsTogether(List<HabitInterval> intervals) {
  for (var i = 1; i < intervals.length; i++) {
    final current = intervals[i];
    final next = intervals[i - 1];
    final gap = current.end - next.begin;
    if (gap >= 0) {
      final shift = math.min(current.end - current.center, gap + 1);
      intervals[i] = HabitInterval(
        current.begin - shift,
        current.center,
        current.end - shift,
      );
    }
  }
}

/// What every day comes to: what was entered, and the days the frequency
/// covers.
///
/// With [past] goals, each stretch of days is worked out with the frequency
/// it had, and what one stretch covers stops at its end.
Map<Day, HabitEntry> computeEntries(
  Map<Day, HabitEntry> original,
  HabitFrequency frequency, {
  required bool isNumerical,
  List<HabitGoal> past = const [],
}) {
  if (isNumerical) return {...original};
  final days = original.keys.toList()..sort((a, b) => b - a);
  final result = <Day, HabitEntry>{};
  for (final (start, end, f) in goalSpans(past, frequency)) {
    final intervals = buildIntervals(f, [
      for (final d in days)
        if (original[d]!.value == EntryValue.yesManual &&
            (start == null || d >= start) &&
            (end == null || d <= end))
          d,
    ]);
    snapIntervalsTogether(intervals);
    for (final interval in intervals) {
      final from = start == null
          ? interval.begin
          : math.max(start, interval.begin);
      final to = end == null ? interval.end : math.min(end, interval.end);
      for (var d = from; d <= to; d++) {
        result[d] = const HabitEntry(EntryValue.yesAuto);
      }
    }
  }
  for (final d in days) {
    final entry = original[d]!;
    final keeps =
        !result.containsKey(d) ||
        entry.value == EntryValue.skip ||
        entry.value == EntryValue.yesManual;
    result[d] = keeps ? entry : HabitEntry(EntryValue.yesAuto, entry.notes);
  }
  return result..removeWhere((_, entry) => entry.isEmpty);
}

/// The stretches of days and the frequency each had, oldest first: from
/// (null: the beginning) to (null: from then on).
List<(Day?, Day?, HabitFrequency)> goalSpans(
  List<HabitGoal> past,
  HabitFrequency frequency,
) {
  final spans = <(Day?, Day?, HabitFrequency)>[];
  Day? start;
  for (final g in past) {
    spans.add((start, g.until, g.frequency));
    start = g.until + 1;
  }
  spans.add((start, null, frequency));
  return spans;
}

/// The score after a day worth [completed] (0..1), given the one before it.
double nextScore(double frequency, double previous, double completed) {
  final multiplier = math.pow(0.5, math.sqrt(frequency) / 13).toDouble();
  return previous * multiplier + completed * (1 - multiplier);
}

/// The score on every day [from]..[to], oldest first.
List<double> computeScores(
  Habit habit,
  Map<Day, HabitEntry> computed,
  Day from,
  Day to,
) {
  if (habit.pastGoals.isNotEmpty) {
    return _scoresByGoal(habit, computed, from, to);
  }
  final frequency = habit.frequency.perDay;
  var numerator = habit.frequency.numerator;
  var denominator = habit.frequency.denominator;
  final atMost = habit.targetType == TargetType.atMost;
  final target = habit.targetValue;
  // A longer window for habits not done daily, so a weekly one done on
  // different weekdays does not lose score.
  if (!habit.isNumerical && frequency < 1) {
    numerator *= 2;
    denominator *= 2;
  }
  int valueOn(Day day) => computed[day]?.value ?? EntryValue.unknown;

  final scores = <double>[];
  var rolling = 0.0;
  var score = habit.isNumerical && atMost ? 1.0 : 0.0;
  for (var day = from; day <= to; day++) {
    final value = valueOn(day);
    final leaving = day - denominator;
    if (habit.isNumerical) {
      rolling += math.max(0, value);
      if (leaving >= from) rolling -= math.max(0, valueOn(leaving));
      if (value != EntryValue.skip) {
        final sum = rolling / 1000;
        final double completed;
        if (!atMost) {
          completed = target > 0 ? math.min(1, sum / target) : 1;
        } else if (target > 0) {
          completed = (1 - (sum - target) / target).clamp(0, 1).toDouble();
        } else {
          completed = sum > 0 ? 0 : 1;
        }
        score = nextScore(frequency, score, completed);
      }
    } else {
      if (value == EntryValue.yesManual) rolling += 1;
      if (leaving >= from && valueOn(leaving) == EntryValue.yesManual) {
        rolling -= 1;
      }
      if (value != EntryValue.skip) {
        score = nextScore(frequency, score, math.min(1, rolling / numerator));
      }
    }
    scores.add(score);
  }
  return scores;
}

/// [computeScores] when the goal changed over time: each day is scored with
/// the frequency and target it had. The window is summed afresh each day,
/// as its length can change.
List<double> _scoresByGoal(
  Habit habit,
  Map<Day, HabitEntry> computed,
  Day from,
  Day to,
) {
  final atMost = habit.targetType == TargetType.atMost;
  int valueOn(Day day) => computed[day]?.value ?? EntryValue.unknown;
  final scores = <double>[];
  var score = habit.isNumerical && atMost ? 1.0 : 0.0;
  for (var day = from; day <= to; day++) {
    final f = habit.frequencyOn(day);
    var numerator = f.numerator;
    var denominator = f.denominator;
    if (!habit.isNumerical && f.perDay < 1) {
      numerator *= 2;
      denominator *= 2;
    }
    final first = math.max(from, day - denominator + 1);
    final value = valueOn(day);
    if (value != EntryValue.skip) {
      final double completed;
      if (habit.isNumerical) {
        var sum = 0.0;
        for (var d = first; d <= day; d++) {
          sum += math.max(0, valueOn(d));
        }
        sum /= 1000;
        final target = habit.targetOn(day);
        if (!atMost) {
          completed = target > 0 ? math.min(1, sum / target) : 1;
        } else if (target > 0) {
          completed = (1 - (sum - target) / target).clamp(0, 1).toDouble();
        } else {
          completed = sum > 0 ? 0 : 1;
        }
      } else {
        var done = 0;
        for (var d = first; d <= day; d++) {
          if (valueOn(d) == EntryValue.yesManual) done++;
        }
        completed = math.min(1, done / numerator);
      }
      score = nextScore(f.perDay, score, completed);
    }
    scores.add(score);
  }
  return scores;
}

/// Every run of days on which the habit was satisfied, newest first.
List<HabitStreak> computeStreaks(
  Habit habit,
  Map<Day, HabitEntry> computed,
  Day from,
  Day to,
) {
  bool satisfied(Day day) {
    final value = computed[day]?.value ?? EntryValue.unknown;
    if (!habit.isNumerical) return value > 0;
    final target = habit.targetOn(day);
    return habit.targetType == TargetType.atLeast
        ? value / 1000 >= target
        : value != EntryValue.unknown && value / 1000 <= target;
  }

  final streaks = <HabitStreak>[];
  Day? end;
  for (var day = to; day >= from; day--) {
    if (satisfied(day)) {
      end ??= day;
      if (day == from) streaks.add(HabitStreak(day, end));
    } else if (end != null) {
      streaks.add(HabitStreak(day + 1, end));
      end = null;
    }
  }
  return streaks;
}

/// Everything that follows from a habit's entries.
class HabitStats {
  final Day today;
  final Day from;
  final Map<Day, HabitEntry> computed;
  final List<double> _scores;
  final List<HabitStreak> streaks;

  const HabitStats._(
    this.today,
    this.from,
    this.computed,
    this._scores,
    this.streaks,
  );

  factory HabitStats.of(Habit habit, Day today) {
    final computed = computeEntries(
      habit.entries,
      habit.frequency,
      isNumerical: habit.isNumerical,
      past: habit.pastGoals,
    );
    final to = today + 30;
    final oldest = computed.isEmpty
        ? today
        : computed.keys.reduce((a, b) => a < b ? a : b);
    final from = math.min(oldest, to);
    return HabitStats._(
      today,
      from,
      computed,
      computeScores(habit, computed, from, to),
      computeStreaks(habit, computed, from, to),
    );
  }

  /// 0 before the first entry.
  double scoreOn(Day day) {
    final i = day - from;
    return i < 0 || i >= _scores.length ? 0 : _scores[i];
  }

  double get score => scoreOn(today);

  /// The [limit] longest streaks, newest first.
  List<HabitStreak> best(int limit) {
    final longest = [...streaks]
      ..sort((a, b) {
        final byLength = b.length - a.length;
        return byLength != 0 ? byLength : b.end - a.end;
      });
    return longest.take(limit).toList()..sort((a, b) => b.end - a.end);
  }
}
