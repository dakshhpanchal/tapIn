import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/features/trends/presentation/trends_calc.dart';

DaySample _d(int day, double kcal, double goal) => (
  day: DateTime(2026, 11, day),
  kcal: kcal,
  goal: goal,
  carbs: 0,
  fat: 0,
  protein: 0,
);

void main() {
  test('each day is held to its own goal', () {
    // The goal dropped from 2600 to 2000 mid-week. Eating 2500 then 2000
    // is on target every day; against the average goal of 2300 it would
    // read as 200 over, then 300 under.
    final samples = [
      _d(23, 2500, 2600),
      _d(24, 2500, 2600),
      _d(25, 2000, 2000),
      _d(26, 2000, 2000),
    ];
    final stats = periodStats(DateTime(2026, 11, 23), samples)!;
    expect(stats.onTarget, 4);
    expect(stats.under + stats.over, 0);
    expect(stats.avgDiff, closeTo(-50, 1e-9));
    expect(adherence(samples), 1.0);
  });

  test('under, on target and over: within 10% of that day', () {
    expect(verdictOf(_d(1, 1790, 2000)), DayVerdict.under);
    expect(verdictOf(_d(1, 1800, 2000)), DayVerdict.onTarget);
    expect(verdictOf(_d(1, 2200, 2000)), DayVerdict.onTarget);
    expect(verdictOf(_d(1, 2201, 2000)), DayVerdict.over);
    expect(verdictOf(_d(1, 0, 2000)), isNull, reason: 'not logged');
    expect(verdictOf(_d(1, 1500, 0)), isNull, reason: 'no goal');
  });

  test('the counts and the share agree', () {
    final samples = [
      _d(1, 1500, 2000),
      _d(2, 2050, 2000),
      _d(3, 2600, 2000),
      _d(4, 0, 2000),
    ];
    final stats = periodStats(DateTime(2026, 11, 1), samples)!;
    expect((stats.under, stats.onTarget, stats.over), (1, 1, 1));
    expect(stats.loggedDays, 3);
    expect(adherence(samples), closeTo(1 / 3, 1e-9));
    expect(stats.avgDiff, closeTo((-500 + 50 + 600) / 3, 1e-9));
  });
}
