// The expected values are those of Loop Habit Tracker 2.3.1's own tests
// (ScoreListTest, EntryListTest, StreakListTest), GPL-3.0-or-later.

import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/features/habits/domain/habit.dart';
import 'package:opennutritracker/features/habits/domain/habit_engine.dart';

const _yesNo = <double>[
  0.655747,
  0.636894,
  0.617008,
  0.596033,
  0.57391,
  0.550574,
  0.525961,
  0.5,
  0.472617,
  0.443734,
  0.41327,
  0.381137,
  0.347244,
  0.311495,
  0.273788,
  0.234017,
  0.192067,
  0.14782,
  0.101149,
  0.051922,
  0.0,
  0.0,
  0.0,
];
const _yesNoSkips = <double>[
  0.596033,
  0.57391,
  0.550574,
  0.525961,
  0.5,
  0.472617,
  0.472617,
  0.443734,
  0.41327,
  0.381137,
  0.347244,
  0.347244,
  0.347244,
  0.311495,
  0.273788,
  0.234017,
  0.192067,
  0.14782,
  0.101149,
  0.051922,
  0.0,
  0.0,
  0.0,
];
const _yesNoSkips2 = <double>[
  0.041949,
  0.044247,
  0.04667,
  0.049226,
  0.051922,
  0.051922,
  0.0,
];
const _atLeast = <double>[
  0.655747,
  0.636894,
  0.617008,
  0.596033,
  0.57391,
  0.550574,
  0.525961,
  0.5,
  0.472617,
  0.443734,
  0.41327,
  0.381137,
  0.347244,
  0.311495,
  0.273788,
  0.234017,
  0.192067,
  0.14782,
  0.101149,
  0.051922,
  0.0,
  0.0,
  0.0,
];
const _atLeastSkips = <double>[
  0.617008,
  0.596033,
  0.57391,
  0.550574,
  0.525961,
  0.5,
  0.472617,
  0.443734,
  0.41327,
  0.381137,
  0.347244,
  0.347244,
  0.311495,
  0.273788,
  0.234017,
  0.192067,
  0.192067,
  0.14782,
  0.101149,
  0.051922,
  0.0,
  0.0,
  0.0,
];
const _atMost = <double>[
  0.344253,
  0.363106,
  0.382992,
  0.403967,
  0.42609,
  0.449426,
  0.474039,
  0.5,
  0.527383,
  0.556266,
  0.58673,
  0.618863,
  0.652756,
  0.688505,
  0.726212,
  0.765983,
  0.807933,
  0.85218,
  0.898851,
  0.948078,
  1.0,
  0.0,
  0.0,
];

final Day today = dayOf(DateTime(2015, 1, 25));
Day ago(int days) => today - days;

const yes = EntryValue.yesManual;
const no = EntryValue.no;
const auto = EntryValue.yesAuto;
const skip = EntryValue.skip;

Habit yesNo(
  Iterable<int> done, {
  HabitFrequency? every,
  Iterable<int> skips = const [],
}) => Habit(
  id: 'h',
  name: 'h',
  frequency: every ?? HabitFrequency.daily,
  entries: {
    for (final d in done) ago(d): const HabitEntry(yes),
    for (final d in skips) ago(d): const HabitEntry(skip),
  },
);

Habit number(
  Map<int, int> values, {
  TargetType type = TargetType.atLeast,
  double target = 2,
  HabitFrequency? every,
}) => Habit(
  id: 'h',
  name: 'h',
  type: HabitType.numerical,
  targetType: type,
  targetValue: target,
  frequency: every ?? HabitFrequency.daily,
  entries: {for (final e in values.entries) ago(e.key): HabitEntry(e.value)},
);

Iterable<int> range(int from, int to, [int step = 1]) sync* {
  for (var i = from; i < to; i += step) {
    yield i;
  }
}

Map<int, int> fill(int from, int to, int value) => {
  for (final i in range(from, to)) i: value,
};

double score(Habit h, [int daysAgo = 0]) =>
    h.stats(today).scoreOn(ago(daysAgo));

void expectScores(Habit habit, List<double> expected) {
  for (var i = 0; i < expected.length; i++) {
    expect(score(habit, i), closeTo(expected[i], 1e-6), reason: '$i days ago');
  }
}

void main() {
  group('yes/no scores', () {
    test('values', () => expectScores(yesNo(range(0, 20)), _yesNo));
    test(
      'skipped days',
      () => expectScores(yesNo(range(0, 20), skips: [5, 10, 11]), _yesNoSkips),
    );
    test(
      'a skip right after',
      () => expectScores(yesNo([5], skips: [4]), _yesNoSkips2),
    );
    test('doing part of it converges to that part', () {
      final done = [
        for (final w in range(0, 100)) ...[7 * w, 7 * w + 1],
      ];
      expect(
        score(yesNo(done, every: HabitFrequency(3, 7))),
        closeTo(2 / 3, 1e-6),
      );
      expect(
        score(yesNo(done, every: HabitFrequency(4, 7))),
        closeTo(0.5, 1e-6),
      );
    });
    test('weekly on different weekdays is still perfect', () {
      final done = [
        for (final w in range(0, 100)) ...[14 * w, 14 * w + 13],
      ];
      expect(
        score(yesNo(done, every: HabitFrequency.weekly)),
        closeTo(1, 1e-3),
      );
    });
    test('reaches 99% in reasonable time', () {
      expect(score(yesNo(range(0, 90))), greaterThan(0.99));
      expect(
        score(yesNo(range(0, 273, 7), every: HabitFrequency.weekly)),
        greaterThan(0.99),
      );
      expect(
        score(
          yesNo({
            ...range(0, 273, 7),
            ...range(0, 540, 30),
          }, every: HabitFrequency(1, 30)),
        ),
        greaterThan(0.99),
      );
    });
    test('changing the frequency changes the score', () {
      expect(score(yesNo([])), 0);
      expect(score(yesNo([0, 1])), closeTo(0.101149, 1e-6));
      expect(
        score(yesNo([0, 1], every: HabitFrequency(1, 2))),
        closeTo(0.054816, 1e-6),
      );
    });
    test('adding then removing', () {
      var h = yesNo([]);
      h = h.withEntry(today, const HabitEntry(yes));
      expect(score(h), closeTo(0.051922, 1e-6));
      h = h.withEntry(today, HabitEntry.none);
      expect(score(h), 0);
      expect(h.entries, isEmpty);
    });
  });

  group('measurable scores', () {
    test('at least', () => expectScores(number(fill(0, 20, 2000)), _atLeast));
    test(
      'at least, with skips',
      () => expectScores(
        number({
          ...fill(0, 10, 2000),
          10: skip,
          ...fill(11, 15, 2000),
          15: skip,
          ...fill(16, 20, 2000),
        }),
        _atLeastSkips,
      ),
    );
    test(
      'at most',
      () => expectScores(
        number({20: 1000, ...fill(0, 20, 5000)}, type: TargetType.atMost),
        _atMost,
      ),
    );
    test('at most, empty and changed', () {
      const most = TargetType.atMost;
      expect(score(number({}, type: most)), closeTo(1, 1e-6));
      expect(
        score(number(fill(0, 2, 5000), type: most)),
        closeTo(0.898850, 1e-6),
      );
      expect(
        score(
          number(fill(0, 2, 5000), type: most, every: HabitFrequency(1, 2)),
        ),
        closeTo(0.927369, 1e-6),
      );
      expect(score(number(fill(0, 500, 3000), type: most)), closeTo(0.5, 1e-6));
      expect(
        score(number(fill(0, 500, 3500), type: most)),
        closeTo(0.25, 1e-6),
      );
      expect(score(number({1: 10000000}, type: most)), closeTo(0.950773, 1e-6));
    });
    test('at least, in proportion', () {
      expect(score(number(fill(0, 500, 1000))), closeTo(0.5, 1e-6));
      expect(score(number(fill(0, 500, 500))), closeTo(0.25, 1e-6));
      expect(score(number({0: 10000000})), closeTo(0.051922, 1e-6));
      expect(
        score(number(fill(0, 2, 2000), every: HabitFrequency(1, 2))),
        closeTo(0.072631, 1e-6),
      );
    });
    test('skips are as if they were never there', () {
      final first = score(number(fill(0, 500, 1000)));
      expect(
        score(
          number({
            ...fill(0, 300, 1000),
            ...fill(300, 500, skip),
            ...fill(500, 700, 1000),
          }),
        ),
        closeTo(first, 1e-6),
      );
    });
    test('a target of zero', () {
      for (final type in TargetType.values) {
        expect(
          score(number({0: 1000}, target: 0, type: type)).isFinite,
          isTrue,
        );
      }
    });
  });

  group('days the frequency covers', () {
    test('computed entries', () {
      final computed = yesNo([
        4,
        9,
        10,
      ], every: HabitFrequency(1, 3)).stats(today).computed;
      expect(computed, {
        for (final d in [2, 3, 7, 8, 11, 12]) ago(d): const HabitEntry(auto),
        for (final d in [4, 9, 10]) ago(d): const HabitEntry(yes),
      });
    });
    test('measurable entries are copied', () {
      final h = number({4: 100, 9: 200, 10: 300});
      expect(h.stats(today).computed, h.entries);
    });
    HabitInterval i(int a, int b, int c) =>
        HabitInterval(ago(a), ago(b), ago(c));
    List<HabitInterval> built(List<int> d, HabitFrequency f) =>
        buildIntervals(f, d.map(ago).toList());
    test('intervals', () {
      expect(built([8, 18, 23], HabitFrequency.weekly), [
        i(8, 8, 2),
        i(18, 18, 12),
        i(23, 23, 17),
      ]);
      expect(built([8, 18, 23], HabitFrequency.daily), [
        i(8, 8, 8),
        i(18, 18, 18),
        i(23, 23, 23),
      ]);
      expect(built([8, 15, 18, 22, 23], HabitFrequency(2, 7)), [
        i(18, 15, 12),
        i(22, 18, 16),
        i(23, 22, 17),
      ]);
      expect(built([10, 30], HabitFrequency(1, 3)), [
        i(10, 10, 8),
        i(30, 30, 28),
      ]);
    });
    test('monthly follows the calendar', () {
      final jan31 = dayOf(DateTime(2015, 1, 31));
      final feb1 = dayOf(DateTime(2015, 2, 1));
      expect(
        buildIntervals(HabitFrequency(1, 30), [feb1]).single.end - feb1 + 1,
        28,
      );
      expect(
        buildIntervals(HabitFrequency(1, 30), [jan31]).single.end - jan31 + 1,
        28,
      );
    });
    test('intervals snap together', () {
      final a = [i(8, 8, 2), i(12, 12, 6), i(20, 20, 14), i(27, 27, 21)];
      snapIntervalsTogether(a);
      expect(a, [i(8, 8, 2), i(15, 12, 9), i(22, 20, 16), i(29, 27, 23)]);
      final b = [i(6, 4, 0), i(11, 8, 5)];
      snapIntervalsTogether(b);
      expect(b, [i(6, 4, 0), i(13, 8, 7)]);
    });
    test('a no inside an interval is covered, and keeps its note', () {
      final computed = computeEntries(
        {ago(1): const HabitEntry(no, 'Test'), ago(3): const HabitEntry(yes)},
        HabitFrequency(1, 3),
        isNumerical: false,
      );
      expect(computed[ago(1)], const HabitEntry(auto, 'Test'));
    });
  });

  group('streaks', () {
    const marks = [
      0,
      1,
      3,
      5,
      7,
      8,
      9,
      10,
      12,
      14,
      15,
      17,
      19,
      20,
      26,
      27,
      28,
      50,
      51,
      52, //
      53, 54, 58, 60, 63, 65, 70, 71, 72, 73, 74, 75, 80, 81, 83, 89, 90, 91, //
      95, 102, 103, 108, 109, 120,
    ];
    test('the best ones, newest first', () {
      final stats = yesNo(marks).stats(today);
      expect(stats.best(4).map((s) => s.length), [4, 3, 5, 6]);
      expect(stats.best(2).map((s) => s.length), [5, 6]);
    });
    test('unknown days', () {
      final h = yesNo([0]).withEntry(ago(5), const HabitEntry(no));
      expect(h.stats(today).best(5).single.length, 1);
    });
  });

  test('a habit survives being stored', () {
    final h = number({0: 1500, 3: skip})
        .copyWith(
          name: 'Läufe "quoted"',
          reminder: const HabitReminder(8, 30, 5),
          archived: true,
          unit: 'km',
        )
        .withEntry(ago(1), const HabitEntry(2500, 'felt good'));
    final back = Habit.decode(h.encode());
    expect(back.encode(), h.encode());
    expect(back.entries, h.entries);
    expect(score(back), score(h));
    expect(back.reminder!.days, 5);
  });

  test('toggling', () {
    int next(int v, {bool s = false, bool q = false}) =>
        EntryValue.nextToggle(v, skipDays: s, questionMarks: q);
    expect(next(EntryValue.unknown), yes);
    expect(next(yes), no);
    expect(next(yes, s: true), skip);
    expect(next(skip, s: true), no);
    expect(next(no), yes);
    expect(next(no, q: true), EntryValue.unknown);
    expect(next(auto), yes);
  });

  test('days do not shift with the clocks', () {
    final day = dayOf(DateTime(2026, 3, 29, 23, 59));
    expect(day, dayOf(DateTime(2026, 3, 29)));
    expect(dayOf(DateTime(2026, 3, 30)) - day, 1);
    expect(dateOf(day).day, 29);
  });

  test('ten years of a habit are quick', () {
    final h = yesNo(range(0, 3650, 2), every: HabitFrequency(3, 7));
    final watch = Stopwatch()..start();
    h.stats(today);
    expect(watch.elapsedMilliseconds, lessThan(150));
  });
}
