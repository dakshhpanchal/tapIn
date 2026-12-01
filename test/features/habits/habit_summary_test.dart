import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/features/habits/domain/habit.dart';
import 'package:opennutritracker/features/habits/domain/habit_list_prefs.dart';
import 'package:opennutritracker/features/habits/domain/habit_summary.dart';

void main() {
  Day d(int y, int m, int day) => dayOf(DateTime(y, m, day));
  final today = d(2026, 12, 2); // a Wednesday

  Habit yesNo(Map<Day, int> e) => Habit(
    id: 'h',
    name: 'H',
    entries: {for (final x in e.entries) x.key: HabitEntry(x.value)},
  );
  Habit number(Map<Day, int> e, {int den = 1, double target = 10}) => Habit(
    id: 'n',
    name: 'N',
    type: HabitType.numerical,
    targetValue: target,
    frequency: HabitFrequency(1, den),
    entries: {for (final x in e.entries) x.key: HabitEntry(x.value)},
  );

  test('buckets start where they should', () {
    expect(startOf(Bucket.week, today, 1), d(2026, 11, 30));
    expect(startOf(Bucket.week, today, 7), d(2026, 11, 29));
    expect(startOf(Bucket.week, today, 6), d(2026, 11, 28));
    expect(startOf(Bucket.week, d(2026, 11, 30), 1), d(2026, 11, 30));
    expect(startOf(Bucket.month, today, 1), d(2026, 12, 1));
    expect(startOf(Bucket.quarter, today, 1), d(2026, 10, 1));
    expect(startOf(Bucket.quarter, d(2026, 3, 31), 1), d(2026, 1, 1));
    expect(startOf(Bucket.year, today, 1), d(2026, 1, 1));
  });

  test('totals count only what was really done, with empty weeks as zero', () {
    final h = yesNo({today: 2, today - 1: 2, today - 2: 3, today - 14: 2});
    final weeks = totalsBy(h, Bucket.week, today, 1);
    expect(weeks.map((w) => w.value), [2, 0, 1]);
    expect(weeks.first.start, d(2026, 11, 30));
    final n = number({today: 2500, today - 1: 3});
    expect(totalsBy(n, Bucket.day, today, 1).map((v) => v.value), [2.5, 0]);
  });

  test('the score of a bucket is its average', () {
    final h = yesNo({today: 2, today - 1: 2});
    final s = h.stats(today);
    expect(
      scoresBy(h, Bucket.week, today, 1).single.value,
      closeTo((s.score + s.scoreOn(today - 1)) / 2, 1e-9),
    );
  });

  test('targets, and skipped days asking for less', () {
    final h = number({today: 4000, today - 1: 3, today - 2: 8000});
    final rows = {for (final r in targetsOf(h, today, 1)) r.bucket: r};
    expect(rows[Bucket.day]!.value, 4);
    expect(rows[Bucket.day]!.target, 10);
    expect(rows[Bucket.week]!.value, 12);
    expect(rows[Bucket.week]!.target, 60);
    expect(rows[Bucket.month]!.value, 4);
    expect(rows[Bucket.month]!.target, 300);
    expect(rows[Bucket.year]!.target, 3640);
    final weekly = targetsOf(number({}, den: 7), today, 1);
    expect(weekly.map((r) => r.bucket).first, Bucket.week);
    expect(weekly.map((r) => r.target), [10, 40, 130, 520]);
    final monthly = targetsOf(number({}, den: 30), today, 1);
    expect(monthly.map((r) => r.target), [10, 30, 120]);
  });

  test('weekday frequency', () {
    final h = yesNo({today: 2, today - 1: 2, today - 7: 2, today - 2: 3});
    final f = weekdayFrequency(h);
    expect(f[d(2026, 12, 1)], [0, 1, 1, 0, 0, 0, 0]);
    expect(f[d(2026, 11, 1)], [0, 0, 1, 0, 0, 0, 0]);
    expect(weekdaysIn(d(2026, 2, 1)), List.filled(7, 4));
    expect(totalCount(h), 3);
  });

  test('squares', () {
    expect(squareOf(yesNo({}), null), Square.off);
    expect(squareOf(yesNo({}), const HabitEntry(1)), Square.dimmed);
    expect(squareOf(yesNo({}), const HabitEntry(3)), Square.hatched);
    expect(squareOf(number({}), const HabitEntry(9999)), Square.grey);
    expect(squareOf(number({}), const HabitEntry(10000)), Square.on);
  });

  test('weekdays of a reminder start at Saturday', () {
    expect(describeWeekdays(127), 'Every Day');
    expect(describeWeekdays(124), 'Weekdays');
    expect(describeWeekdays(3), 'Weekends');
    expect(describeWeekdays(1 | 16), 'Wed, Sat');
    // today is a Wednesday, the fifth bit
    expect(remindsOn(const HabitReminder(8, 0, 16), today), isTrue);
    expect(remindsOn(const HabitReminder(8, 0, 111), today), isFalse);
  });

  test('CSV quotes, and leaves nothing for a spreadsheet to run', () {
    final h = Habit(
      id: 'x',
      name: 'Say "hi", daily',
      entries: {
        today: const HabitEntry(2, '=HYPERLINK(1)'),
        today - 1: const HabitEntry(3, 'two\nlines'),
      },
    );
    expect(
      habitsToCsv([h]),
      'Habit,Date,Value,Unit,Notes\r\n'
      '"Say ""hi"", daily",2026-12-01,Skip,"","two\nlines"\r\n'
      '"Say ""hi"", daily",2026-12-02,Yes,"","\'=HYPERLINK(1)"\r\n',
    );
  });
}
