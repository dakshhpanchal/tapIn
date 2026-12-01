import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:opennutritracker/core/styles/app_palette.dart';
import 'package:opennutritracker/core/styles/app_theme.dart';
import 'package:opennutritracker/core/utils/hive_db_provider.dart';
import 'package:opennutritracker/features/habits/data/habit_link.dart';
import 'package:opennutritracker/features/habits/data/habit_repository.dart';
import 'package:opennutritracker/features/habits/domain/habit.dart';
import 'package:opennutritracker/features/habits/domain/habit_list_prefs.dart';
import 'package:opennutritracker/features/habits/presentation/edit_habit_screen.dart';
import 'package:opennutritracker/features/habits/presentation/habit_cell.dart';
import 'package:opennutritracker/features/habits/presentation/habit_charts.dart';
import 'package:opennutritracker/features/habits/presentation/habit_files.dart';
import 'package:opennutritracker/features/habits/presentation/habit_screen.dart';
import 'package:opennutritracker/features/habits/presentation/habit_settings_screen.dart';
import 'package:opennutritracker/features/habits/presentation/habits_cubit.dart';
import 'package:opennutritracker/features/habits/presentation/habits_home_card.dart';
import 'package:opennutritracker/generated/l10n.dart';

class _Db extends Fake implements HiveDBProvider {
  _Db(this.box);
  final Box<String> box;
  String profile = 'p1';
  @override
  Box<String>? get habitBox => box;
  @override
  String get activeProfileId => profile;
  @override
  void addListener(VoidCallback listener) {}
  @override
  void removeListener(VoidCallback listener) {}
}

var _n = 0;

void main() {
  final today = dayOf(DateTime.now());
  late _Db db;
  late HabitsCubit cubit;

  Future<void> start() async {
    db = _Db(await Hive.openBox('hs_${_n++}', bytes: Uint8List(0)));
    cubit = HabitsCubit(HabitRepository(db), db)..load();
  }

  Future<void> show(
    WidgetTester tester,
    Widget child, {
    bool dark = false,
    double scale = 1,
  }) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      BlocProvider<HabitsCubit>.value(
        value: cubit,
        child: MaterialApp(
          theme: buildAppTheme(AppPalette.light),
          darkTheme: buildAppTheme(AppPalette.dark),
          themeMode: dark ? ThemeMode.dark : ThemeMode.light,
          localizationsDelegates: const [
            S.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
          ],
          builder: (context, inner) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(scale)),
            child: inner!,
          ),
          home: child,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Habit habit(HabitType type) => Habit(
    id: type.name,
    name: 'Read',
    question: 'Did you read today?',
    description: 'A chapter counts.',
    type: type,
    targetValue: type == HabitType.numerical ? 10 : 0,
    unit: type == HabitType.numerical ? 'pages' : '',
    reminder: const HabitReminder(8, 30, 124),
    entries: {
      for (var i = 0; i < 200; i++)
        if (i % 4 != 3)
          today - i: HabitEntry(
            type == HabitType.numerical ? (i % 15) * 1000 : 2,
            i == 1 ? 'A good one' : '',
          ),
    },
  );

  for (final type in HabitType.values) {
    for (final (dark, scale) in [(false, 1.0), (true, 2.0)]) {
      testWidgets('${type.name} page fits, dark $dark, text x$scale', (
        tester,
      ) async {
        await tester.runAsync(start);
        await tester.runAsync(() => cubit.importHabits([habit(type)]));
        await show(
          tester,
          HabitScreen(habitId: type.name),
          dark: dark,
          scale: scale,
        );
        for (final title in [
          'Overview',
          if (type == HabitType.numerical) 'Target',
          'Score',
          'History',
          'Calendar',
          'Best Streaks',
          'Frequency',
        ]) {
          await tester.scrollUntilVisible(
            find.bySemanticsIdentifier(
              'habit-card-${title.toLowerCase().replaceAll(' ', '-')}',
            ),
            300,
            scrollable: find.byType(Scrollable).first,
          );
        }
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('a habit nothing is logged for', (tester) async {
    await tester.runAsync(start);
    await tester.runAsync(
      () => cubit.importHabits([Habit(id: 'e', name: 'Empty')]),
    );
    await show(tester, const HabitScreen(habitId: 'e'));
    expect(find.text('0%'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the calendar edits days', (tester) async {
    await tester.runAsync(start);
    await tester.runAsync(
      () => cubit.importHabits([Habit(id: 'e', name: 'Empty')]),
    );
    await tester.runAsync(
      () => cubit.setPrefs(const HabitListPrefs(shortToggle: true)),
    );
    await show(tester, const HabitScreen(habitId: 'e'));
    await tester.scrollUntilVisible(
      find.text('EDIT'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('EDIT'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('EDIT'));
    await tester.pumpAndSettle();
    // Today's square: the last column, in this weekday's row.
    final box = tester.getRect(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.byType(HabitCalendar),
      ),
    );
    final row = (dateOf(today).weekday - 1) % 7 + 1;
    for (var x = box.right - 5; x > box.right - 160; x -= 10) {
      if (cubit.state.habits.single.entries.containsKey(today)) break;
      await tester.tapAt(Offset(x, box.top + 10 + 41 * (row + 0.5)));
      await tester.pumpAndSettle();
    }
    expect(cubit.state.habits.single.entries[today]?.value, 2);
  });

  testWidgets('deleting from the page can be undone', (tester) async {
    await tester.runAsync(start);
    await tester.runAsync(() => cubit.importHabits([habit(HabitType.yesNo)]));
    await show(
      tester,
      Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => openHabit(context, 'yesNo'),
            child: const Text('go'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete').last);
    await tester.pumpAndSettle();
    expect(cubit.state.habits, isEmpty);
    await tester.tap(find.text('Undo'));
    await tester.pump();
    expect(cubit.state.habits.single.entries, isNotEmpty);
  });

  testWidgets('a reminder is set, its days shown, and turned off', (
    tester,
  ) async {
    await tester.runAsync(start);
    await tester.runAsync(
      () => cubit.importHabits([Habit(id: 'e', name: 'Empty')]),
    );
    Future<void> open() async {
      await show(
        tester,
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => EditHabitScreen(
                    type: HabitType.yesNo,
                    existing: cubit.byId('e'),
                  ),
                ),
              ),
              child: const Text('go'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('go'));
      await tester.pumpAndSettle();
    }

    await open();
    await tester.ensureVisible(find.text('Reminder'));
    await tester.tap(find.text('Off'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Every Day').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Saturday'));
    await tester.tap(find.text('Sunday'));
    await tester.tap(find.widgetWithText(FilledButton, 'Save').last);
    await tester.pumpAndSettle();
    expect(find.text('Weekdays'), findsOneWidget);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    final reminder = cubit.byId('e')!.reminder!;
    expect((reminder.hour, reminder.minute, reminder.days), (8, 0, 124));
    await open();
    await tester.tap(find.byTooltip('Turn Off'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(cubit.byId('e')!.reminder, isNull);
  });

  group('import', () {
    Widget button(Uint8List? bytes) => Builder(
      builder: (context) => Scaffold(
        body: TextButton(
          onPressed: () => importLoopBackup(context, pick: () async => bytes),
          child: const Text('go'),
        ),
      ),
    );

    testWidgets('shows what is there before taking it in', (tester) async {
      await tester.runAsync(start);
      final bytes = File(
        'test/features/habits/fixtures/loop25.db',
      ).readAsBytesSync();
      await show(tester, button(bytes));
      await tester.tap(find.text('go'));
      await tester.pumpAndSettle();
      expect(find.text('3 habits, 1 archived'), findsOneWidget);
      expect(find.text('5 logged days'), findsOneWidget);
      expect(cubit.state.habits, isEmpty);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(cubit.state.habits, isEmpty);
      await tester.tap(find.text('go'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Import'));
      await tester.pumpAndSettle();
      expect(cubit.state.habits, hasLength(3));
      expect(find.text('3 habits imported.'), findsOneWidget);
      await tester.tap(find.text('go'));
      await tester.pumpAndSettle();
      expect(find.textContaining('3 habits are here already'), findsOneWidget);
    });

    testWidgets('says so when it is another file', (tester) async {
      await tester.runAsync(start);
      await show(tester, button(Uint8List.fromList([1, 2, 3])));
      await tester.tap(find.text('go'));
      await tester.pumpAndSettle();
      expect(find.textContaining('not a Loop backup'), findsOneWidget);
    });
  });

  testWidgets('settings fit large text', (tester) async {
    await tester.runAsync(start);
    await show(tester, const HabitSettingsScreen(), scale: 2);
    await tester.scrollUntilVisible(find.textContaining('Based on Loop'), 300);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Home card ticks today', (tester) async {
    await tester.runAsync(start);
    await show(tester, Scaffold(body: HabitsHomeCard(cubit: cubit)));
    expect(find.textContaining('Habits Done'), findsNothing);
    await tester.runAsync(
      () => cubit.importHabits([Habit(id: 'e', name: 'Walk')]),
    );
    await tester.runAsync(
      () => cubit.setPrefs(const HabitListPrefs(shortToggle: true)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('0 of 1 Habits Done'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(HabitCell));
    await tester.pumpAndSettle();
    expect(find.text('All Habits Done'), findsOneWidget);
  });

  group('link to reminders and widgets', () {
    late List<MethodCall> calls;
    late List<Map<String, Object?>> queue;
    late HabitLink link;

    Future<void> attach() async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      calls = [];
      queue = [];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(HabitLink.channel, (call) async {
            calls.add(call);
            if (call.method == 'take') {
              final p = call.arguments;
              return jsonEncode([
                for (final t in queue)
                  if (t['profile'] == p) t,
              ]);
            }
            if (call.method == 'push') {
              final ack = (call.arguments as Map)['ack'] as int;
              queue.removeWhere(
                (t) =>
                    (t['seq']! as int) <= ack &&
                    t['profile'] == db.activeProfileId,
              );
            }
            return null;
          });
      link = HabitLink(cubit);
      await link.start();
    }

    Map<String, dynamic> lastSnapshot() =>
        jsonDecode(
              (calls.lastWhere((c) => c.method == 'push').arguments
                      as Map)['snapshot']
                  as String,
            )
            as Map<String, dynamic>;

    testWidgets('taps are taken in once, with the day\'s note kept', (
      tester,
    ) async {
      await tester.runAsync(() async {
        await start();
        await cubit.importHabits([
          habit(HabitType.yesNo),
          Habit(id: 'old', name: 'Old', archived: true),
        ]);
        await attach();
        expect((lastSnapshot()['habits'] as List).length, 1);
        expect(jsonEncode(lastSnapshot()), isNot(contains('A good one')));
        queue.addAll([
          {
            'seq': 1,
            'profile': 'p1',
            'habit': 'yesNo',
            'day': today - 1,
            'value': 0,
          },
          {
            'seq': 2,
            'profile': 'p2',
            'habit': 'yesNo',
            'day': today,
            'value': 0,
          },
          {
            'seq': 3,
            'profile': 'p1',
            'habit': 'gone',
            'day': today,
            'value': 2,
          },
        ]);
        await link.takeTaps();
        expect(
          cubit.byId('yesNo')!.entries[today - 1],
          const HabitEntry(0, 'A good one'),
        );
        expect(cubit.byId('yesNo')!.entries[today]!.value, 2);
        // The other profile's waits.
        expect(queue.single['profile'], 'p2');
        final pushes = calls.where((c) => c.method == 'push').length;
        await link.push();
        expect(calls.where((c) => c.method == 'push').length, pushes);
        await cubit.setEntry('yesNo', today, const HabitEntry(3));
        await link.push();
        final h = (lastSnapshot()['habits'] as List).single as Map;
        expect((h['entries'] as Map)['$today'], 3);
        link.dispose();
      });
      debugDefaultTargetPlatformOverride = null;
    });
  });
}
