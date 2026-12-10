import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/domain/usecase/daily_steps_usecase.dart';
import 'package:opennutritracker/features/habits/data/steps_habit_sync.dart';
import 'package:opennutritracker/features/habits/domain/habit.dart';

import 'steps_test_fakes.dart';

Habit stepsHabit({
  Map<Day, HabitEntry> entries = const {},
  bool archived = false,
}) => Habit(
  id: 'h1',
  name: 'Steps',
  type: HabitType.numerical,
  targetValue: 10000,
  unit: 'steps',
  archived: archived,
  entries: entries,
);

void main() {
  final d1 = DateTime(2026, 12, 7);
  final d2 = DateTime(2026, 12, 8);
  final d3 = DateTime(2026, 12, 9);

  late FakeDailyMetricsRepository repo;
  late DailyStepsUsecase steps;
  late FakeStepsConfig config;

  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 10));

  setUp(() {
    repo = FakeDailyMetricsRepository();
    steps = DailyStepsUsecase(repo);
    config = FakeStepsConfig();
  });

  test(
    'linking copies the habit, in steps, and keeps days already set',
    () async {
      final habits = FakeHabitsCubit([
        stepsHabit(
          entries: {
            dayOf(d1): const HabitEntry(8000000),
            dayOf(d2): const HabitEntry(12345000),
            dayOf(d3): const HabitEntry(EntryValue.unknown, 'note only'),
          },
        ),
      ]);
      await steps.setSteps(d2, 3000);
      final sync = StepsHabitSync(habits, steps, config, config);
      await sync.start();

      final copied = await sync.link('h1');
      await settle();

      expect(copied, 1);
      expect(await steps.stepsByDay(), {d1: 8000, d2: 3000});
      expect(config.stepsHabitId, 'h1');
      // The day set before the link goes into the habit too.
      expect(habits.byId('h1')!.entries[dayOf(d2)], const HabitEntry(3000000));
      sync.dispose();
    },
  );

  test('steps set go into the habit, keeping its note', () async {
    final habits = FakeHabitsCubit([
      stepsHabit(entries: {dayOf(d3): const HabitEntry(1000000, 'walked')}),
    ]);
    config.stepsHabitId = 'h1';
    final sync = StepsHabitSync(habits, steps, config, config);
    await sync.start();

    await steps.setSteps(d3, 9500);
    await settle();

    expect(
      habits.byId('h1')!.entries[dayOf(d3)],
      const HabitEntry(9500000, 'walked'),
    );
    expect(habits.setEntryCalls, 1);
    // No echo back into the steps.
    expect(await steps.stepsOn(d3), 9500);
    sync.dispose();
  });

  test('a value entered in the habit goes into the steps, once', () async {
    final habits = FakeHabitsCubit([stepsHabit()]);
    config.stepsHabitId = 'h1';
    final sync = StepsHabitSync(habits, steps, config, config);
    await sync.start();

    habits.userSets('h1', d2, const HabitEntry(7200000));
    await settle();

    expect(await steps.stepsOn(d2), 7200);
    expect(habits.setEntryCalls, 0);
    expect(repo.writes, 1);
    sync.dispose();
  });

  test('clearing works both ways', () async {
    final habits = FakeHabitsCubit([
      stepsHabit(entries: {dayOf(d1): const HabitEntry(5000000)}),
    ]);
    config.stepsHabitId = 'h1';
    await steps.setSteps(d1, 5000);
    await steps.setSteps(d2, 6000);
    final sync = StepsHabitSync(habits, steps, config, config);
    await sync.start();

    habits.userSets('h1', d1, HabitEntry.none);
    await settle();
    expect(await steps.stepsOn(d1), isNull);

    habits.userSets('h1', d2, const HabitEntry(6000000));
    await settle();
    await steps.setSteps(d2, null);
    await settle();
    expect(habits.byId('h1')!.entries.containsKey(dayOf(d2)), isFalse);
    sync.dispose();
  });

  test('an archived or missing habit, or steps off, links nothing', () async {
    final habits = FakeHabitsCubit([stepsHabit(archived: true)]);
    config.stepsHabitId = 'h1';
    final sync = StepsHabitSync(habits, steps, config, config);
    await sync.start();
    await steps.setSteps(d1, 4000);
    await settle();
    expect(habits.setEntryCalls, 0);

    config
      ..stepsHabitId = 'gone'
      ..trackSteps = true;
    await sync.reload();
    await steps.setSteps(d2, 4000);
    await settle();
    expect(habits.setEntryCalls, 0);

    habits.emitHabits([stepsHabit()]);
    config
      ..stepsHabitId = 'h1'
      ..trackSteps = false;
    await sync.reload();
    await steps.setSteps(d3, 4000);
    await settle();
    expect(habits.setEntryCalls, 0);
    sync.dispose();
  });

  test('candidates are measurable and live, steps-like first', () {
    final list = StepsHabitSync.candidates([
      Habit(id: 'a', name: 'Read', type: HabitType.numerical, position: 0),
      Habit(id: 'b', name: 'Gym', position: 1),
      Habit(
        id: 'c',
        name: 'Walk',
        type: HabitType.numerical,
        unit: 'Steps',
        position: 2,
      ),
      Habit(id: 'd', name: 'Old', type: HabitType.numerical, archived: true),
    ]);
    expect(list.map((h) => h.id), ['c', 'a']);
  });
}
