import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/domain/entity/weight_log_entity.dart';
import 'package:opennutritracker/features/trends/presentation/trends_calc.dart';
import 'package:opennutritracker/features/trends/presentation/weekly_checkin.dart';

DaySample day(
  DateTime d,
  double kcal, {
  double goal = 2000,
  double protein = 150,
}) => (day: d, kcal: kcal, goal: goal, carbs: 0, fat: 0, protein: protein);

WeightLogEntity w(DateTime d, double kg) =>
    WeightLogEntity(date: d, weightKg: kg);

void main() {
  // Wednesday 9 Dec 2026; last finished day Tuesday 8 Dec.
  final today = DateTime(2026, 12, 9);
  final lastDay = DateTime(2026, 12, 8);
  final thisMonday = DateTime(2026, 12, 7);
  final lastMonday = DateTime(2026, 11, 30);

  group('checkinRows', () {
    test('weeks newest first, with averages, change and counts', () {
      final rows = checkinRows(
        days: [
          for (var i = 0; i < 7; i++)
            day(DateTime(2026, 11, 30 + i), 2000 + i * 100.0),
          day(DateTime(2026, 12, 7), 1800),
          // Today is still being logged: left out.
          day(DateTime(2026, 12, 9), 500),
        ],
        weights: [
          w(DateTime(2026, 11, 30), 80),
          w(DateTime(2026, 12, 2), 80),
          w(DateTime(2026, 12, 4), 79),
          w(DateTime(2026, 12, 7), 79),
          // Two on one day: the last counts.
          w(DateTime(2026, 12, 9, 7), 78.4),
          w(DateTime(2026, 12, 9, 8), 78.6),
        ],
        stepsByDay: {
          DateTime(2026, 12, 1): 8000,
          DateTime(2026, 12, 2): 10000,
          DateTime(2026, 12, 9): 3000,
        },
        monthly: false,
        lastDay: lastDay,
        today: today,
      );
      expect(rows.map((r) => r.start), [thisMonday, lastMonday]);

      final last = rows[1];
      expect(last.partial, isFalse);
      expect(last.avgWeightKg, closeTo(79.667, 0.001));
      expect(last.weighedDays, 3);
      expect(last.changeKg, isNull);
      expect(last.avgKcal, 2300);
      expect(last.loggedDays, 7);
      expect(last.avgSteps, 9000);
      expect(last.stepDays, 2);
      expect(last.countedDays, 7);
      expect(last.proteinPerKg, closeTo(150 / 79.667, 0.001));

      final now = rows[0];
      expect(now.partial, isTrue);
      expect(now.countedDays, 2);
      // Weighed today too: 2 of the 3 days so far, not 2 of 2.
      expect(now.weighDays, 3);
      expect(now.avgWeightKg, closeTo(78.8, 0.001));
      expect(now.changeKg, closeTo(78.8 - 79.667, 0.001));
      expect(now.changePct, closeTo((78.8 - 79.667) / 79.667 * 100, 0.01));
      expect(now.avgKcal, 1800);
      expect(now.kcalThin, isTrue);
      expect(now.weightThin, isTrue);
      expect(now.stepDays, 0);
    });

    test('food weight averages the days that have any, to the last day', () {
      final rows = checkinRows(
        days: [
          for (var i = 0; i < 7; i++) day(DateTime(2026, 11, 30 + i), 2000),
        ],
        weights: const [],
        foodGramsByDay: {
          DateTime(2026, 11, 30): 1500,
          DateTime(2026, 12, 1): 2100,
          // Today is still being logged: left out.
          DateTime(2026, 12, 9): 400,
        },
        monthly: false,
        lastDay: lastDay,
        today: today,
      );
      expect(rows.single.start, lastMonday);
      expect(rows.single.avgFoodGrams, 1800);
    });

    test('change skips a week without a weight', () {
      final rows = checkinRows(
        days: [day(DateTime(2026, 11, 24), 2000)],
        weights: [w(DateTime(2026, 11, 17), 80), w(DateTime(2026, 12, 1), 79)],
        monthly: false,
        lastDay: lastDay,
        today: today,
      );
      // Weeks of 30 Nov, 23 Nov (food only), 16 Nov.
      expect(rows, hasLength(3));
      expect(rows[1].avgWeightKg, isNull);
      expect(rows[0].changeKg, closeTo(-1, 1e-9));
      // Protein uses the last weight before it.
      expect(rows[1].proteinPerKg, closeTo(150 / 80, 1e-9));
    });

    test('months', () {
      final rows = checkinRows(
        days: [
          day(DateTime(2026, 11, 3), 2000),
          day(DateTime(2026, 12, 1), 2200),
        ],
        weights: [w(DateTime(2026, 11, 5), 80), w(DateTime(2026, 12, 2), 78)],
        monthly: true,
        lastDay: lastDay,
        today: today,
      );
      expect(rows.map((r) => r.start), [
        DateTime(2026, 12),
        DateTime(2026, 11),
      ]);
      expect(rows[0].end, DateTime(2026, 12, 31));
      expect(rows[0].partial, isTrue);
      expect(rows[0].countedDays, 8);
      expect(rows[1].countedDays, 30);
      expect(rows[0].changePct, closeTo(-2.5, 1e-9));
    });

    test('nothing logged, no rows', () {
      expect(
        checkinRows(
          days: const [],
          weights: const [],
          monthly: false,
          lastDay: lastDay,
          today: today,
        ),
        isEmpty,
      );
    });
  });

  group('weightRate', () {
    test('null below 6 weigh-ins or 14 days', () {
      final five = [
        for (var i = 0; i < 5; i++) w(DateTime(2026, 11, 20 + i * 4), 80),
      ];
      expect(weightRate(five, today), isNull);
      final short = [
        for (var i = 0; i < 8; i++) w(DateTime(2026, 12, 1 + i), 80),
      ];
      expect(weightRate(short, today), isNull);
    });

    test('a steady loss reads as that loss a week', () {
      // 0.1 kg a day for 4 weeks: 0.7 kg a week.
      final entries = [
        for (var i = 0; i < 28; i++)
          w(DateTime(2026, 11, 12 + i), 80 - 0.1 * i),
      ];
      final rate = weightRate(entries, today)!;
      expect(rate.kgPerWeek, closeTo(-0.7, 0.05));
      expect(
        rate.pctPerWeek,
        closeTo(rate.kgPerWeek / rate.trendKg * 100, 1e-9),
      );
      expect(rate.pctPerWeek, lessThan(0));
    });
  });

  group('estimateMaintenance', () {
    test('intake less the stored or burned weight', () {
      // 2,000 kcal a day for 28 days and 1 kg lost over 21 days of trend:
      // 2,000 + 7,700 / 21 ≈ 2,367.
      final days = [
        for (var i = 0; i < 28; i++) day(DateTime(2026, 11, 11 + i), 2000),
      ];
      final weights = [
        for (var i = 0; i < 29; i++) w(DateTime(2026, 11, 11 + i), 81 - i / 21),
      ];
      final r = estimateMaintenance(
        days: days,
        weights: weights,
        lastDay: lastDay,
      );
      final e = r.estimate!;
      expect(e.loggedDays, 28);
      expect(e.avgIntake, 2000);
      expect(
        e.kcal,
        closeTo(2000 - kcalPerKg * e.weightChangeKg / e.spanDays, 10),
      );
      expect(e.kcal, greaterThan(2300));
      expect(e.kcal % 10, 0);
    });

    test('a start day leaves out the food and weigh-ins before it', () {
      // The gym scale read 1 kg heavier until Nov 24, then the home scale
      // held at 80: no real change, so maintenance is the intake.
      final days = [
        for (var i = 0; i < 28; i++) day(DateTime(2026, 11, 11 + i), 2000),
      ];
      final weights = [
        for (var i = 0; i < 28; i++)
          w(DateTime(2026, 11, 11 + i), i < 13 ? 81 : 80),
      ];
      final all = estimateMaintenance(
        days: days,
        weights: weights,
        lastDay: lastDay,
      );
      expect(all.estimate!.kcal, greaterThan(2100));
      final r = estimateMaintenance(
        days: days,
        weights: weights,
        lastDay: lastDay,
        from: DateTime(2026, 11, 24),
      );
      expect(r.estimate!.loggedDays, 15);
      expect(r.estimate!.weightChangeKg, 0);
      expect(r.estimate!.kcal, 2000);
    });

    test('a start day under 2 weeks back is not enough yet', () {
      final days = [
        for (var i = 0; i < 28; i++) day(DateTime(2026, 11, 11 + i), 2000),
      ];
      final weights = [
        for (var i = 0; i < 28; i++) w(DateTime(2026, 11, 11 + i), 80),
      ];
      final r = estimateMaintenance(
        days: days,
        weights: weights,
        lastDay: lastDay,
        from: DateTime(2026, 11, 30),
      );
      expect(r.estimate, isNull);
    });

    test('a start day before the 4 weeks changes nothing', () {
      final days = [
        for (var i = 0; i < 28; i++) day(DateTime(2026, 11, 10 + i), 2000),
      ];
      final weights = [
        for (var i = 0; i < 28; i++) w(DateTime(2026, 11, 10 + i), 81 - i / 28),
      ];
      final a = estimateMaintenance(
        days: days,
        weights: weights,
        lastDay: lastDay,
      );
      final b = estimateMaintenance(
        days: days,
        weights: weights,
        lastDay: lastDay,
        from: DateTime(2026, 10, 1),
      );
      expect(b.estimate!.kcal, a.estimate!.kcal);
    });

    test('thin logs say what is missing', () {
      final days = [
        for (var i = 0; i < 10; i++) day(DateTime(2026, 12, 1 - i), 2000),
      ];
      final r = estimateMaintenance(
        days: days,
        weights: const [],
        lastDay: lastDay,
      );
      expect(r.estimate, isNull);
      expect(r.shortfall.moreLoggedDays, 4);
      expect(r.shortfall.needsWeights, isTrue);
    });

    test('days under 1,000 kcal do not count', () {
      final days = [
        for (var i = 0; i < 28; i++)
          day(DateTime(2026, 11, 11 + i), i.isEven ? 2000 : 400),
      ];
      final r = estimateMaintenance(
        days: days,
        weights: const [],
        lastDay: lastDay,
      );
      expect(r.shortfall.moreLoggedDays, 0);
    });
  });

  group('suggestKcalChange', () {
    final estimate = (
      kcal: 2600.0,
      loggedDays: 20,
      avgIntake: 2100.0,
      avgGoal: 2200.0,
      weightChangeKg: -1.0,
      spanDays: 21,
    );

    test('measured from the goal as it is now, capped and rounded', () {
      // Planned -500: needs 2,100; the goal is 2,200 now → -100.
      expect(
        suggestKcalChange(
          estimate: estimate,
          plannedDailyChange: -500,
          currentGoal: 2200,
          now: today,
        ),
        -100,
      );
      // Planned 0: needs 2,600 → +400, capped to +150.
      expect(
        suggestKcalChange(
          estimate: estimate,
          plannedDailyChange: 0,
          currentGoal: 2200,
          now: today,
        ),
        150,
      );
    });

    test('the goals of the weeks behind do not count, only today\'s', () {
      // Maintenance 2,640 from the logs, the plan 183 under: 2,457 needed.
      // The goal averaged 2,311 but is 2,400 now: 57 off, not worth it.
      final mine = (
        kcal: 2640.0,
        loggedDays: 28,
        avgIntake: 2310.0,
        avgGoal: 2311.0,
        weightChangeKg: -1.2,
        spanDays: 28,
      );
      expect(
        suggestKcalChange(
          estimate: mine,
          plannedDailyChange: -183,
          currentGoal: 2400,
          now: today,
        ),
        isNull,
      );
    });

    test('nothing when close, or applied in the last 7 days', () {
      expect(
        suggestKcalChange(
          estimate: estimate,
          plannedDailyChange: -450,
          currentGoal: 2200,
          now: today,
        ),
        isNull,
      );
      expect(
        suggestKcalChange(
          estimate: estimate,
          plannedDailyChange: 0,
          currentGoal: 2200,
          now: today,
          lastApplied: today.subtract(const Duration(days: 3)),
        ),
        isNull,
      );
    });
  });
}
