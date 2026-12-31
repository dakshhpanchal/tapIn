import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/utils/demo/demo_training.dart';
import 'package:opennutritracker/features/gym/domain/gym_transfer.dart';
import 'package:opennutritracker/features/habits/domain/habit.dart';

void main() {
  final today = DateTime(2026, 12, 31);

  test('the demo workouts import without a warning, none dated today', () {
    var n = 0;
    final plan = parseGymImport(
      demoWorkoutsJson(today, 28),
      exercises: const [],
      routines: const [],
      sessions: const [],
      newId: () => '${n++}',
    );
    expect(plan.warnings, isEmpty);
    expect(plan.workouts, hasLength(3));
    expect(plan.newExercises, hasLength(9));
    expect(plan.sessions, hasLength(14));
  });

  test('the demo habits have a past and leave today to tap', () {
    final habits = demoHabits(today, 28);
    expect(habits, hasLength(3));
    for (final habit in habits) {
      expect(habit.entries.containsKey(dayOf(today)), isFalse);
      expect(habit.entries.length, 27);
    }
  });
}
