import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:opennutritracker/core/utils/hive_db_provider.dart';
import 'package:opennutritracker/features/habits/data/habit_repository.dart';
import 'package:opennutritracker/features/habits/domain/habit.dart';
import 'package:opennutritracker/features/habits/domain/habit_summary.dart';
import 'package:opennutritracker/features/habits/presentation/edit_habit_screen.dart';
import 'package:opennutritracker/features/habits/presentation/habits_cubit.dart';
import 'package:opennutritracker/generated/l10n.dart';

class _Db extends Fake implements HiveDBProvider {
  Box<String>? box;
  @override
  Box<String>? get habitBox => box;
  @override
  String get activeProfileId => 'p1';
  @override
  void addListener(VoidCallback listener) {}
  @override
  void removeListener(VoidCallback listener) {}
}

var _n = 0;

/// Gym: six times a week until a day, then three times in four days.
/// [done] are offsets from [start].
Habit _gym(Day start, Iterable<int> done, {List<HabitGoal> past = const []}) =>
    Habit(
      id: 'gym',
      name: 'gym',
      frequency: HabitFrequency(3, 4),
      pastGoals: past,
      entries: {
        for (final d in done) start + d: const HabitEntry(EntryValue.yesManual),
      },
    );

void main() {
  group('a change of goal leaves the days before it alone', () {
    const start = 20000;
    const changed = start + 60; // the first day of the new goal
    // Six a week before the change, then three in every four days.
    final done = [
      for (var d = 0; d < 60; d++)
        if (d % 7 != 6) d,
      for (var d = 60; d < 100; d++)
        if (d % 4 != 3) d,
    ];
    final today = start + 99;
    final withHistory = _gym(
      start,
      done,
      past: [HabitGoal(changed - 1, HabitFrequency(6, 7))],
    );
    // What the days before the change were worth when that was the goal.
    final before = Habit(
      id: 'gym',
      name: 'gym',
      frequency: HabitFrequency(6, 7),
      entries: {
        for (final d in done)
          if (start + d < changed)
            start + d: const HabitEntry(EntryValue.yesManual),
      },
    );

    test('scores before the change are those of the old goal', () {
      for (var d = start; d < changed; d++) {
        expect(
          withHistory.stats(today).scoreOn(d),
          closeTo(before.stats(changed - 1).scoreOn(d), 1e-12),
          reason: 'day ${d - start}',
        );
      }
    });

    test('without the history, a weekly past is judged as daily', () {
      final weekly = [for (var d = 0; d < 60; d += 7) d];
      final kept = Habit(
        id: 'h',
        name: 'h',
        pastGoals: [HabitGoal(changed - 1, HabitFrequency.weekly)],
        entries: {
          for (final d in weekly)
            start + d: const HabitEntry(EntryValue.yesManual),
        },
      );
      final rewritten = kept.copyWith(pastGoals: const []);
      final day = changed - 1;
      expect(kept.stats(day).scoreOn(day), greaterThan(0.5));
      expect(rewritten.stats(day).scoreOn(day), lessThan(0.3));
    });

    test('a rest day covered by the old goal stays covered', () {
      final restDay = start + 6; // a 7th day, under six a week
      expect(withHistory.entryOn(restDay, today).value, EntryValue.yesAuto);
    });

    test('what the old goal covers stops at the change', () {
      final h = _gym(
        start,
        [55, 56, 57, 58, 59, 54],
        past: [HabitGoal(changed - 1, HabitFrequency(6, 7))],
      );
      // Six in the last week of the old goal would cover the days after
      // it; the new goal decides those.
      expect(h.entryOn(changed, start + 70).value, EntryValue.unknown);
    });

    test('streaks and today are worked out too', () {
      expect(withHistory.stats(today).streaks, isNotEmpty);
      expect(withHistory.isCompletedOn(today), isTrue);
    });
  });

  group('the model', () {
    test('withGoalFrom keeps the old goal up to the day before', () {
      final h = Habit(id: 'h', name: 'h', frequency: HabitFrequency(6, 7));
      final next = h.withGoalFrom(
        100,
        frequency: HabitFrequency(3, 4),
        target: 0,
      );
      expect(next.frequency, HabitFrequency(3, 4));
      expect(next.pastGoals, [HabitGoal(99, HabitFrequency(6, 7))]);
      expect(next.frequencyOn(99), HabitFrequency(6, 7));
      expect(next.frequencyOn(100), HabitFrequency(3, 4));
    });

    test('a second change keeps the first, and All Days clears them', () {
      final h = Habit(id: 'h', name: 'h', frequency: HabitFrequency(6, 7))
          .withGoalFrom(100, frequency: HabitFrequency(3, 4), target: 0)
          .withGoalFrom(200, frequency: HabitFrequency.daily, target: 0);
      expect(h.pastGoals, [
        HabitGoal(99, HabitFrequency(6, 7)),
        HabitGoal(199, HabitFrequency(3, 4)),
      ]);
      expect(
        h
            .withGoalFrom(null, frequency: HabitFrequency.weekly, target: 0)
            .pastGoals,
        isEmpty,
      );
    });

    test('a change back to the same goal leaves nothing to remember', () {
      final h = Habit(
        id: 'h',
        name: 'h',
        frequency: HabitFrequency(6, 7),
      ).withGoalFrom(100, frequency: HabitFrequency(6, 7), target: 0);
      expect(h.pastGoals, isEmpty);
    });

    test('a measurable habit keeps its old target too', () {
      final h = Habit(
        id: 's',
        name: 'steps',
        type: HabitType.numerical,
        targetValue: 8000,
        entries: {
          50: const HabitEntry(9000 * 1000),
          150: const HabitEntry(9000 * 1000),
        },
      ).withGoalFrom(100, frequency: HabitFrequency.daily, target: 10000);
      expect(h.targetOn(50), 8000);
      expect(h.targetOn(150), 10000);
      expect(squareOf(h, h.entries[50], 50), Square.on);
      expect(squareOf(h, h.entries[150], 150), Square.grey);
      expect(h.stats(150).streaks.map((s) => (s.start, s.end)), [(50, 50)]);
    });

    test('earlier goals are saved and read back; old saves have none', () {
      final h = Habit(
        id: 'h',
        name: 'h',
        frequency: HabitFrequency(3, 4),
        pastGoals: [HabitGoal(99, HabitFrequency(6, 7))],
      );
      expect(Habit.decode(h.encode()).pastGoals, h.pastGoals);
      expect(
        Habit.decode('{"id":"x","name":"x","num":1,"den":1}').pastGoals,
        isEmpty,
      );
    });
  });

  group('editing', () {
    late HabitsCubit cubit;
    final today = dayOf(DateTime.now());

    Future<Habit> setUpGym(WidgetTester tester) async {
      final habit = await tester.runAsync(() async {
        final db = _Db()
          ..box = await Hive.openBox<String>(
            'goal_history_${_n++}',
            bytes: Uint8List(0),
          );
        cubit = HabitsCubit(HabitRepository(db), db)..load();
        await cubit.create(
          Habit(id: '', name: 'gym', frequency: HabitFrequency(6, 7)),
        );
        final h = cubit.state.habits.single;
        await cubit.setEntry(
          h.id,
          today - 10,
          const HabitEntry(EntryValue.yesManual),
        );
        return cubit.byId(h.id)!;
      });
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        await cubit.close();
      });
      tester.view.physicalSize = const Size(400, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        BlocProvider<HabitsCubit>.value(
          value: cubit,
          child: MaterialApp(
            localizationsDelegates: const [
              S.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            supportedLocales: S.supportedLocales,
            home: EditHabitScreen(type: HabitType.yesNo, existing: habit!),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return habit;
    }

    Future<void> changeToDaily(WidgetTester tester) async {
      await tester.tap(find.text('6 Times per Week'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Every Day'));
      await tester.pump();
      await tester.tap(find.text('Save').last);
      await tester.pumpAndSettle();
    }

    testWidgets('a new frequency starts today unless told otherwise', (
      tester,
    ) async {
      final habit = await setUpGym(tester);
      await changeToDaily(tester);
      await tester.tap(find.bySemanticsIdentifier('habit-save'));
      await tester.pumpAndSettle();
      expect(find.text('When Does the New Goal Start?'), findsOneWidget);
      await tester.tap(find.text('Today'));
      await tester.pumpAndSettle();
      final saved = cubit.byId(habit.id)!;
      expect(saved.frequency, HabitFrequency.daily);
      expect(saved.pastGoals, [HabitGoal(today - 1, HabitFrequency(6, 7))]);
    });

    testWidgets('All Days changes every day, as before', (tester) async {
      final habit = await setUpGym(tester);
      await changeToDaily(tester);
      await tester.tap(find.bySemanticsIdentifier('habit-save'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('All Days'));
      await tester.pumpAndSettle();
      final saved = cubit.byId(habit.id)!;
      expect(saved.frequency, HabitFrequency.daily);
      expect(saved.pastGoals, isEmpty);
    });

    testWidgets('dismissing the question saves nothing', (tester) async {
      final habit = await setUpGym(tester);
      await changeToDaily(tester);
      await tester.tap(find.bySemanticsIdentifier('habit-save'));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(cubit.byId(habit.id)!.frequency, HabitFrequency(6, 7));
      expect(find.byType(EditHabitScreen), findsOneWidget);
    });

    testWidgets('an unchanged goal saves without asking', (tester) async {
      await setUpGym(tester);
      expect(find.text('Earlier Goals'), findsOneWidget);
      await tester.tap(find.bySemanticsIdentifier('habit-save'));
      await tester.pumpAndSettle();
      expect(find.text('When Does the New Goal Start?'), findsNothing);
      expect(find.byType(EditHabitScreen), findsNothing);
    });
  });
}
