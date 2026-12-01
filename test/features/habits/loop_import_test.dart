import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:opennutritracker/core/utils/hive_db_provider.dart';
import 'package:opennutritracker/features/habits/data/habit_repository.dart';
import 'package:opennutritracker/features/habits/data/loop_importer.dart';
import 'package:opennutritracker/features/habits/domain/habit.dart';
import 'package:opennutritracker/features/habits/domain/habit_list_prefs.dart';

// The fixtures were made by SQLite itself, with Loop's own schema migrations.
Uint8List _file(String name) =>
    File('test/features/habits/fixtures/$name').readAsBytesSync();

class _Db extends Fake implements HiveDBProvider {
  _Db(this.habitBox);
  @override
  final Box<String>? habitBox;
}

void main() {
  final d21 = dayOf(DateTime(2015, 1, 21));

  test('a full backup', () {
    final backup = readLoopBackup(_file('loop25.db'));
    expect(backup.habits.map((h) => h.name), [
      'Run 🏃',
      'Wake up early',
      'Long',
    ]);
    final [run, wake, long] = backup.habits;
    expect(wake.id, 'aaaa');
    expect(wake.question, 'Did you wake up early?');
    expect(wake.description, 'Läuft');
    expect(wake.color, 3);
    expect(wake.reminder!.hour, 8);
    expect(wake.reminder!.minute, 30);
    expect(wake.reminder!.days, 62);
    expect(wake.entries, {
      d21: const HabitEntry(EntryValue.yesManual),
      d21 + 1: const HabitEntry(EntryValue.skip, 'a note, ünïcode'),
    });
    expect(run.isNumerical, isTrue);
    expect(run.archived, isTrue);
    expect(run.targetType, TargetType.atMost);
    expect(run.targetValue, 2.5);
    expect(run.unit, 'km');
    expect(run.frequency, HabitFrequency.weekly);
    expect(run.reminder, isNull);
    expect(run.entries, {
      d21 + 1: const HabitEntry(12345678),
      d21 + 2: const HabitEntry(EntryValue.unknown, 'only a note'),
    });
    // Longer than a page, and before 1970.
    expect(long.description, 'x' * 9000);
    expect(long.entries[-1]!.notes.length, 5000);
    expect(long.frequency.label, '10 Times per Month');
    expect(backup.entryCount, 5);
    expect(backup.archivedCount, 1);
  });

  test('a big one in small pages', () {
    final backup = readLoopBackup(_file('loop25_small_pages.db'));
    expect(backup.habits[2].entries, hasLength(3001));
    expect(backup.habits[2].description, 'x' * 9000);
    expect(backup.span!.$1, -1);
  });

  test('a backup of the schema before', () {
    final wake = readLoopBackup(_file('loop24.db')).habits[1];
    expect(wake.entries, {d21: const HabitEntry(EntryValue.yesManual)});
  });

  test('anything else is refused, whatever it is', () {
    void refused(List<int> bytes) => expect(
      () => readLoopBackup(Uint8List.fromList(bytes)),
      throwsA(isA<LoopImportException>()),
    );
    refused([]);
    refused('PK zip'.codeUnits);
    refused(List.filled(5000, 7));
    final good = _file('loop25.db');
    refused(good.sublist(0, 6000));
    refused([...good]..[63] = 99);
    refused([...good]..[63] = 9);
    // Damage anywhere is an error or a smaller backup, never a crash.
    for (var i = 0; i < good.length; i += 37) {
      final bad = Uint8List.fromList(good)..[i] ^= 0xff;
      try {
        readLoopBackup(bad);
      } on LoopImportException catch (_) {}
    }
  });

  test('importing twice changes nothing, and days of one\'s own stay', () {
    final incoming = readLoopBackup(_file('loop25.db')).habits;
    final own = Habit(id: 'own', name: 'Own', position: 0);
    final once = mergeHabits([own], incoming);
    expect(once.map((h) => h.name), ['Own', 'Run 🏃', 'Wake up early', 'Long']);
    expect(once.map((h) => h.position), [0, 1, 2, 3]);
    final twice = mergeHabits(once, incoming);
    expect(twice.map((h) => h.encode()), once.map((h) => h.encode()));
    final ticked = [
      for (final h in once)
        h.id == 'aaaa' ? h.withEntry(d21 + 9, const HabitEntry(2)) : h,
    ];
    final again = mergeHabits(ticked, incoming);
    expect(again[2].entries.containsKey(d21 + 9), isTrue);
    expect(again[2].entries, hasLength(3));
  });

  test('tapIn\'s own backup', () {
    final habits = readLoopBackup(_file('loop25.db')).habits;
    final raw =
        '{"version":1,"prefs":{"skipDays":true},"habits":'
        '[${habits.map((h) => h.encode()).join(',')}]}';
    final back = HabitRepository.parseBackup(raw);
    expect(back.habits.map((h) => h.encode()), habits.map((h) => h.encode()));
    expect(back.prefs.skipDays, isTrue);
    expect(() => HabitRepository.parseBackup('[]'), throwsA(anything));
  });

  test(
    'a backup is restored over what is there, and nothing is lost',
    () async {
      final box = await Hive.openBox<String>('backup', bytes: Uint8List(0));
      final repo = HabitRepository(_Db(box));
      await repo.saveAll(readLoopBackup(_file('loop25.db')).habits);
      await repo.savePrefs(
        const HabitListPrefs(extendDay: true, laterMinutes: 15),
      );
      final before = [for (final h in repo.getHabits()) h.encode()];
      final backup = HabitRepository.parseBackup(repo.exportJson());
      await box.clear();
      await repo.save(Habit(id: 'mine', name: 'Mine'));
      await repo.restore(backup);
      final after = repo.getHabits();
      expect(after.first.id, 'mine');
      expect(after.skip(1).map((h) => h.entries.length), [2, 2, 1]);
      expect(
        after.skip(1).map((h) => h.copyWith(position: h.position - 1).encode()),
        before,
      );
      expect(repo.getPrefs().extendDay, isTrue);
      expect(repo.getPrefs().laterMinutes, 15);
    },
  );

  test('the day can last past midnight', () {
    const plain = HabitListPrefs();
    const extended = HabitListPrefs(extendDay: true);
    final late = DateTime(2026, 12, 2, 2, 30);
    expect(plain.dayAt(late), dayOf(DateTime(2026, 12, 2)));
    expect(extended.dayAt(late), dayOf(DateTime(2026, 12, 1)));
    expect(
      extended.dayAt(DateTime(2026, 12, 2, 3)),
      dayOf(DateTime(2026, 12, 2)),
    );
    expect(plain.nextDayAfter(late), DateTime(2026, 12, 3));
    expect(extended.nextDayAfter(late), DateTime(2026, 12, 2, 3));
    expect(
      extended.nextDayAfter(DateTime(2026, 12, 31, 3)),
      DateTime(2027, 1, 1, 3),
    );
  });
}
