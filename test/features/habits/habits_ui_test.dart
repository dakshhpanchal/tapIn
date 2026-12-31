import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:opennutritracker/core/utils/hive_db_provider.dart';
import 'package:opennutritracker/features/habits/data/habit_repository.dart';
import 'package:opennutritracker/features/habits/domain/habit.dart';
import 'package:opennutritracker/features/habits/domain/habit_list_prefs.dart';
import 'package:opennutritracker/features/habits/presentation/habits_cubit.dart';
import 'package:opennutritracker/features/habits/presentation/habit_cell.dart';
import 'package:opennutritracker/features/habits/presentation/habits_page.dart';
import 'package:opennutritracker/generated/l10n.dart';

class _Db extends Fake implements HiveDBProvider {
  Box<String>? box;
  final listeners = <VoidCallback>[];
  @override
  Box<String>? get habitBox => box;
  @override
  String get activeProfileId => 'p1';
  @override
  void addListener(VoidCallback listener) => listeners.add(listener);
  @override
  void removeListener(VoidCallback listener) => listeners.remove(listener);
}

var _n = 0;

void main() {
  final today = dayOf(DateTime.now());
  late _Db db;
  late HabitRepository repo;
  late HabitsCubit cubit;

  Future<Box<String>> openBox() =>
      Hive.openBox<String>('habits_${_n++}', bytes: Uint8List(0));

  Future<void> start() async {
    db = _Db()..box = await openBox();
    repo = HabitRepository(db);
    cubit = HabitsCubit(repo, db)..load();
  }

  Future<Habit> add(
    String name, {
    HabitType type = HabitType.yesNo,
    int color = 8,
    double target = 0,
    String unit = '',
    HabitFrequency? every,
  }) async {
    await cubit.create(
      Habit(
        id: '',
        name: name,
        type: type,
        color: color,
        targetValue: target,
        unit: unit,
        frequency: every ?? HabitFrequency.daily,
      ),
    );
    return cubit.state.habits.last;
  }

  List<String> names() => [for (final h in cubit.state.visible) h.name];

  group('state', () {
    setUp(start);
    tearDown(() => cubit.close());

    test('habits and entries are still there after a restart', () async {
      final h = await add('Read');
      await cubit.setEntry(h.id, today, const HabitEntry(2, 'note'));
      await cubit.setPrefs(const HabitListPrefs(skipDays: true));
      final again = HabitsCubit(repo, db)..load();
      expect(
        again.state.habits.single.entries[today],
        const HabitEntry(2, 'note'),
      );
      expect(again.state.prefs.skipDays, isTrue);
      await again.close();
    });

    test('toggling follows the settings, and keeps the note', () async {
      final h = await add('Read');
      await cubit.setEntry(h.id, today, const HabitEntry(-1, 'n'));
      expect(await cubit.toggle(h.id, today), EntryValue.yesManual);
      expect(await cubit.toggle(h.id, today), EntryValue.no);
      await cubit.setPrefs(
        const HabitListPrefs(skipDays: true, questionMarks: true),
      );
      expect(await cubit.toggle(h.id, today), EntryValue.unknown);
      expect(await cubit.toggle(h.id, today), EntryValue.yesManual);
      expect(await cubit.toggle(h.id, today), EntryValue.skip);
      expect(cubit.byId(h.id)!.entries[today]!.notes, 'n');
    });

    test('whoever has habits already keeps the taps they know', () async {
      await repo.save(Habit(id: 'old', name: 'Old'));
      cubit.load();
      await add('Read');
      expect(cubit.state.prefs.shortToggle, isFalse);
    });

    test('only a past day of a kept habit counts as missed', () async {
      final h = await add('Read');
      expect(h.missedOn(today - 1, today), isFalse);
      await cubit.setEntry(h.id, today - 3, const HabitEntry(2));
      final kept = cubit.byId(h.id)!;
      expect(kept.missedOn(today - 4, today), isFalse);
      expect(kept.missedOn(today - 1, today), isTrue);
      expect(kept.missedOn(today, today), isFalse);
    });

    test('sorting, and turning it round', () async {
      await add('B', color: 1);
      await add('A', color: 3);
      await add('c', color: 2);
      await cubit.sortBy(HabitOrder.nameAsc);
      expect(names(), ['A', 'B', 'c']);
      await cubit.sortBy(HabitOrder.nameAsc);
      expect(names(), ['c', 'B', 'A']);
      await cubit.sortBy(HabitOrder.colorAsc);
      expect(names(), ['B', 'c', 'A']);
      await cubit.setEntry(
        cubit.state.habits[1].id,
        today,
        const HabitEntry(2),
      );
      await cubit.sortBy(HabitOrder.statusDesc);
      expect(names().first, 'A');
      await cubit.sortBy(HabitOrder.position);
      expect(names(), ['B', 'A', 'c']);
    });

    test('dragging keeps hidden habits in their place', () async {
      for (final n in ['A', 'B', 'C', 'D']) {
        await add(n);
      }
      cubit.toggleSelected(cubit.state.habits[1].id);
      await cubit.archiveSelected(true);
      expect(names(), ['A', 'C', 'D']);
      await cubit.reorder(0, 2);
      expect(names(), ['C', 'D', 'A']);
      expect(
        [for (final h in cubit.state.habits) h.name],
        ['C', 'B', 'D', 'A'],
      );
      final again = HabitsCubit(repo, db)..load();
      expect(
        [for (final h in again.state.habits) h.name],
        ['C', 'B', 'D', 'A'],
      );
      await again.close();
    });

    test('hiding what is done', () async {
      final a = await add('A');
      await add('B');
      await cubit.setPrefs(const HabitListPrefs(showCompleted: false));
      await cubit.toggle(a.id, today);
      expect(names(), ['B']);
      await cubit.toggle(a.id, today); // a no
      expect(names(), ['A', 'B']);
      await cubit.setPrefs(
        const HabitListPrefs(showCompleted: false, questionMarks: true),
      );
      expect(names(), ['B'], reason: 'a no is entered');
    });

    test('deleting can be undone, with everything logged', () async {
      final a = await add('A');
      await add('B');
      await cubit.toggle(a.id, today);
      cubit.toggleSelected(a.id);
      final gone = await cubit.deleteSelected();
      expect(names(), ['B']);
      expect(db.box!.containsKey(a.id), isFalse);
      await cubit.restore(gone);
      expect(names(), ['A', 'B']);
      expect(cubit.byId(a.id)!.entries, isNotEmpty);
    });

    test('profiles do not see each other\'s habits', () async {
      await add('Mine');
      final mine = db.box;
      db.box = await openBox();
      for (final l in [...db.listeners]) {
        l();
      }
      expect(names(), isEmpty);
      await add('Theirs');
      db.box = mine;
      for (final l in [...db.listeners]) {
        l();
      }
      expect(names(), ['Mine']);
    });

    test('one unreadable habit does not take the others', () async {
      await add('Good');
      await db.box!.put('bad', 'not json');
      cubit.load();
      expect(names(), ['Good']);
      expect(db.box!.get('bad'), 'not json', reason: 'and it is not deleted');
    });
  });

  group('screens', () {
    Future<void> pump(
      WidgetTester tester, {
      double width = 390,
      double scale = 1,
      Brightness brightness = Brightness.light,
    }) async {
      tester.view.physicalSize = Size(width, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        BlocProvider<HabitsCubit>.value(
          value: cubit,
          child: MaterialApp(
            theme: ThemeData(brightness: brightness),
            localizationsDelegates: const [
              S.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            supportedLocales: S.supportedLocales,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: const Scaffold(appBar: HabitsAppbar(), body: HabitsPage()),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<void> ready(WidgetTester tester) => tester.runAsync(start).then((_) {
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        await cubit.close();
      });
    });

    Finder cells() => find.byType(HabitCell);

    testWidgets('creating a yes/no habit from the empty screen', (
      tester,
    ) async {
      await ready(tester);
      await pump(tester);
      await tester.tap(find.text('Add Habit'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Yes or No'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text("Can't be blank"), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, 'Meditate');
      await tester.tap(find.text('Every Day'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Times per Week'));
      await tester.pump();
      await tester.tap(find.text('Save').last);
      await tester.pumpAndSettle();
      expect(find.text('3 Times per Week'), findsOneWidget);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('Meditate'), findsOneWidget);
      expect(cubit.state.habits.single.frequency, HabitFrequency(3, 7));
    });

    testWidgets('creating a measurable habit and entering a value', (
      tester,
    ) async {
      await ready(tester);
      await pump(tester);
      await tester.tap(find.text('Add Habit'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Measurable'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).at(0), 'Run');
      await tester.enterText(find.byType(TextField).at(2), 'km');
      await tester.enterText(find.byType(TextField).at(3), '5');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      await tester.tap(cells().first);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, '7,25');
      await tester.tap(find.text('SAVE'));
      await tester.pumpAndSettle();
      expect(cubit.state.habits.single.entries[today]!.value, 7250);
      expect(tester.widget<HabitCell>(cells().first).spoken, '7.25 km');
    });

    testWidgets('holding toggles and a tap opens, or the other way round', (
      tester,
    ) async {
      await ready(tester);
      await tester.runAsync(() => add('Read'));
      await pump(tester);
      int? value() => cubit.state.habits.single.entries[today]?.value;
      // Someone new ticks with a tap; the other way round is a setting.
      expect(cubit.state.prefs.shortToggle, isTrue);
      await tester.runAsync(() => cubit.setPrefs(const HabitListPrefs()));
      await tester.pumpAndSettle();
      await tester.longPress(cells().first);
      await tester.pumpAndSettle();
      expect(value(), EntryValue.yesManual);
      await tester.tap(cells().first);
      await tester.pumpAndSettle();
      expect(find.text('Add a Note'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(Dialog),
          matching: find.text('Read'),
        ),
        findsOneWidget,
      );
      await tester.enterText(find.byType(TextField), 'chapter 3');
      await tester.tap(find.bySemanticsIdentifier('habit-entry-no'));
      await tester.pumpAndSettle();
      expect(
        cubit.state.habits.single.entries[today],
        const HabitEntry(EntryValue.no, 'chapter 3'),
      );
      await tester.runAsync(
        () => cubit.setPrefs(const HabitListPrefs(shortToggle: true)),
      );
      await tester.pumpAndSettle();
      await tester.tap(cells().first);
      await tester.pumpAndSettle();
      expect(value(), EntryValue.yesManual);
    });

    testWidgets('swiping goes to past days and Today comes back', (
      tester,
    ) async {
      await ready(tester);
      await tester.runAsync(() => add('Read'));
      await pump(tester);
      Day newest() => tester.widgetList<HabitCell>(cells()).first.day;
      expect(newest(), today);
      await tester.drag(cells().first, const Offset(-250, 0));
      await tester.pumpAndSettle();
      expect(newest(), lessThan(today));
      await tester.tap(cells().first);
      await tester.pumpAndSettle();
      expect(cubit.state.habits.single.entries.keys.single, newest());
      await tester.drag(cells().first, const Offset(900, 0));
      await tester.pumpAndSettle();
      expect(newest(), today, reason: 'never past today');
      await tester.drag(cells().first, const Offset(-250, 0));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Today'));
      await tester.pumpAndSettle();
      expect(newest(), today);
      await tester.runAsync(
        () => cubit.setPrefs(const HabitListPrefs(reverseDays: true)),
      );
      await tester.pumpAndSettle();
      Day last() => tester.widgetList<HabitCell>(cells()).last.day;
      expect(last(), today);
      await tester.drag(cells().first, const Offset(250, 0));
      await tester.pumpAndSettle();
      expect(last(), lessThan(today));
    });

    testWidgets('holding a name selects it, dragging moves it', (tester) async {
      await ready(tester);
      await tester.runAsync(() async {
        await add('A');
        await add('B');
        await add('C');
      });
      await pump(tester);
      await tester.longPress(find.text('A'));
      await tester.pumpAndSettle();
      expect(cubit.state.selected, {cubit.state.habits[0].id});
      expect(find.byTooltip('Archive'), findsOneWidget);
      await tester.tap(find.byTooltip('Cancel'));
      await tester.pumpAndSettle();

      final g = await tester.startGesture(tester.getCenter(find.text('A')));
      await tester.pump(const Duration(milliseconds: 700));
      for (var i = 0; i < 12; i++) {
        await g.moveBy(const Offset(0, 10));
        await tester.pump(const Duration(milliseconds: 30));
      }
      await g.up();
      await tester.pumpAndSettle();
      expect(names().first, 'B');
      expect(cubit.state.selected, isEmpty);
    });

    testWidgets('color, archive, and delete with undo', (tester) async {
      await ready(tester);
      await tester.runAsync(() => add('A'));
      await tester.runAsync(() => add('B'));
      await pump(tester);
      await tester.longPress(find.text('A'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Change Colour'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(CircleAvatar).at(3));
      await tester.pumpAndSettle();
      expect(cubit.state.habits.first.color, 3);

      await tester.longPress(find.text('A'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Delete'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(find.text('A'), findsNothing);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(find.text('A'), findsOneWidget);

      await tester.longPress(find.text('B'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Archive'));
      await tester.pumpAndSettle();
      expect(find.text('B'), findsNothing);
    });

    for (final (width, scale) in [
      (320.0, 1.0),
      (320.0, 2.0),
      (390.0, 1.3),
      (900.0, 1.0),
    ]) {
      testWidgets('fits $width wide at $scale x', (tester) async {
        await ready(tester);
        await tester.runAsync(() async {
          final long = await add('A habit with quite a long name to it');
          await cubit.setEntry(long.id, today, const HabitEntry(2, 'n'));
          final run = await add(
            'Run',
            type: HabitType.numerical,
            target: 5,
            unit: 'kilometres',
          );
          await cubit.setEntry(run.id, today, const HabitEntry(12345678));
          await add('Weekly', every: HabitFrequency.weekly);
        });
        await pump(tester, width: width, scale: scale);
        expect(tester.takeException(), isNull);
        await tester.tap(cells().first);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.tapAt(const Offset(4, 400));
        await tester.pumpAndSettle();
        await tester.tap(cells().at(cells().evaluate().length ~/ 3));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.tapAt(const Offset(4, 400));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Habit Settings'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.pageBack();
        await tester.pumpAndSettle();
        await tester.tap(find.text('Run'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.tap(find.byTooltip('Edit'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.ensureVisible(find.text('Every Day').last);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Every Day').last);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('a screen reader hears the habit, day and state', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await ready(tester);
      final h = await tester.runAsync(() => add('Read'));
      await tester.runAsync(
        () => cubit.setEntry(h!.id, today, const HabitEntry(2)),
      );
      await pump(tester);
      expect(
        tester.getSemantics(cells().first),
        isSemantics(value: 'Yes', hasTapAction: true, isButton: true),
      );
      handle.dispose();
    });
  });
}
