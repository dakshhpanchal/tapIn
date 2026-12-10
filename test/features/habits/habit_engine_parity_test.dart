import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/features/habits/domain/habit.dart';
import 'package:opennutritracker/features/habits/domain/habit_summary.dart';

/// The widgets work the same sums out in Kotlin. This writes down what Dart
/// makes of a few hundred habits; HabitEngineTest.kt reads it and must agree.
/// After a change to the engine: `WRITE_PARITY=1 flutter test <this file>`.
void main() {
  test('what Kotlin is held to is what Dart says', () {
    final file = File('android/app/src/test/resources/habit_engine.txt');
    final random = math.Random(7);
    // Its own stream, so adding earlier goals left the other cases as they
    // were.
    final goals = math.Random(11);
    final out = StringBuffer();
    for (var n = 0; n < 300; n++) {
      final numerical = n.isOdd;
      final today = 20000 + random.nextInt(800);
      final frequency = numerical
          ? HabitFrequency(1, [1, 7, 30][random.nextInt(3)])
          : [
              HabitFrequency.daily,
              HabitFrequency.weekly,
              HabitFrequency(3, 7),
              HabitFrequency(1, 3),
              HabitFrequency(10, 30),
              HabitFrequency(1, 30),
              HabitFrequency(2, 14),
            ][random.nextInt(7)];
      List<HabitFrequency> choices() => numerical
          ? [HabitFrequency.daily, HabitFrequency.weekly, HabitFrequency(1, 30)]
          : [
              HabitFrequency.daily,
              HabitFrequency.weekly,
              HabitFrequency(3, 7),
              HabitFrequency(1, 3),
              HabitFrequency(6, 7),
              HabitFrequency(3, 4),
              HabitFrequency(10, 30),
            ];
      // A third of them changed goal once or twice along the way.
      final past = <HabitGoal>[
        if (n % 3 == 0)
          for (var k = 0; k < 1 + goals.nextInt(2); k++)
            HabitGoal(
              today - goals.nextInt(400),
              choices()[goals.nextInt(choices().length)],
              numerical ? goals.nextInt(6).toDouble() : 0,
            ),
      ];
      final density = random.nextDouble();
      final entries = <Day, HabitEntry>{};
      for (var d = today - random.nextInt(500); d <= today; d++) {
        if (random.nextDouble() > density) continue;
        final value = numerical
            ? (random.nextInt(8) == 0 ? 3 : random.nextInt(20) * 500)
            : const [0, 2, 2, 2, 3][random.nextInt(5)];
        entries[d] = HabitEntry(value);
      }
      final h = Habit(
        id: '$n',
        name: 'n',
        type: numerical ? HabitType.numerical : HabitType.yesNo,
        targetType: TargetType.values[random.nextInt(2)],
        targetValue: numerical ? random.nextInt(6).toDouble() : 0,
        frequency: frequency,
        entries: entries,
        pastGoals: past,
      );
      final first = const [1, 6, 7][random.nextInt(3)];
      final stats = h.stats(today);
      String list(Iterable<Object> x) => x.join(',');
      final days = stats.computed.keys.where((d) => d <= today + 40).toList()
        ..sort();
      out.writeln(
        [
          today,
          first,
          numerical ? 1 : 0,
          frequency.numerator,
          frequency.denominator,
          h.targetType.index,
          h.targetValue,
          list(entries.entries.map((e) => '${e.key}:${e.value.value}')),
          list(days.map((d) => '$d:${stats.computed[d]!.value}')),
          list([
            for (var d = today - 5; d <= today; d++)
              stats.scoreOn(d).toStringAsFixed(9),
          ]),
          list(stats.best(10).map((s) => '${s.start}:${s.end}')),
          list([
            for (final b in Bucket.values)
              if (scoresBy(h, b, today, first).last case final v)
                '${v.start}:${v.value.toStringAsFixed(9)}',
          ]),
          list(
            targetsOf(h, today, first).map(
              (t) =>
                  '${t.bucket.index}:${t.value.toStringAsFixed(6)}:'
                  '${t.target.toStringAsFixed(6)}',
            ),
          ),
          list([
            for (final e in weekdayFrequency(
              h,
            ).entries.toList()..sort((a, b) => a.key - b.key))
              '${e.key}:${e.value.map((v) => v.toStringAsFixed(3)).join('/')}',
          ]),
          h.isCompletedOn(today) ? 1 : 0,
          list(
            h.pastGoals.map(
              (g) =>
                  '${g.until}:${g.frequency.numerator}:'
                  '${g.frequency.denominator}:${g.target}',
            ),
          ),
        ].join('|'),
      );
    }
    if (Platform.environment['WRITE_PARITY'] == '1') {
      file.writeAsStringSync('$out');
    }
    expect(file.readAsStringSync(), '$out');
  });
}
