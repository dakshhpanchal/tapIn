// The format is that of Loop Habit Tracker 2.3.1
// (https://github.com/iSoron/uhabits), GPL-3.0-or-later.

import 'dart:typed_data';

import 'package:opennutritracker/features/habits/data/sqlite_reader.dart';
import 'package:opennutritracker/features/habits/domain/habit.dart';

class LoopImportException implements Exception {
  final String message;
  const LoopImportException(this.message);
  @override
  String toString() => message;
}

/// What a Loop backup holds, for the user to look at before it is taken in.
class LoopBackup {
  final List<Habit> habits;

  const LoopBackup(this.habits);

  int get entryCount => habits.fold(0, (n, h) => n + h.entries.length);
  int get archivedCount => habits.where((h) => h.archived).length;

  (Day, Day)? get span {
    final days = [for (final h in habits) ...h.entries.keys];
    if (days.isEmpty) return null;
    return (
      days.reduce((a, b) => a < b ? a : b),
      days.reduce((a, b) => a > b ? a : b),
    );
  }

  /// How many of the habits are there already, and will be brought up to date.
  int known(List<Habit> existing) {
    final ids = {for (final h in existing) h.id};
    return habits.where((h) => ids.contains(h.id)).length;
  }
}

/// Reads Loop's "Export full backup" file.
LoopBackup readLoopBackup(Uint8List bytes) {
  const wrongFile = LoopImportException(
    'This is not a Loop backup. In Loop, use Settings > Export Full Backup.',
  );
  final SqliteReader db;
  final List<Map<String, Object?>>? habitRows;
  final List<Map<String, Object?>>? entryRows;
  try {
    db = SqliteReader(bytes);
    habitRows = db.rows('Habits');
    entryRows = db.rows('Repetitions');
  } on FormatException {
    throw wrongFile;
  } on RangeError {
    throw const LoopImportException('The backup is damaged or incomplete.');
  }
  if (habitRows == null || entryRows == null) throw wrongFile;
  if (db.userVersion < 21) {
    throw const LoopImportException(
      'This backup is from a very old Loop. Update Loop and export it again.',
    );
  }
  if (db.userVersion > 25) {
    throw const LoopImportException(
      'This backup is from a newer Loop than tapIn knows.',
    );
  }

  int? whole(Object? v) => v is num ? v.toInt() : null;
  String text(Object? v) => v is String ? v : '';

  final entries = <int, Map<Day, HabitEntry>>{};
  for (final r in entryRows) {
    final habit = whole(r['habit']);
    final at = whole(r['timestamp']);
    if (habit == null || at == null) continue;
    final entry = HabitEntry(
      whole(r['value']) ?? EntryValue.yesManual,
      text(r['notes']),
    );
    if (entry.isEmpty) continue;
    (entries[habit] ??= {})[at ~/ Duration.millisecondsPerDay] = entry;
  }

  habitRows.sort(
    (a, b) => (whole(a['position']) ?? 0) - (whole(b['position']) ?? 0),
  );
  final habits = <Habit>[];
  for (final r in habitRows) {
    final id = whole(r['id']);
    if (id == null) continue;
    final uuid = text(r['uuid']);
    final hour = whole(r['reminder_hour']);
    final minute = whole(r['reminder_min']);
    final numerator = whole(r['freq_num']) ?? 1;
    final denominator = whole(r['freq_den']) ?? 1;
    final days = whole(r['reminder_days']) ?? 127;
    habits.add(
      Habit(
        id: uuid.isNotEmpty ? uuid : 'loop-$id',
        name: text(r['name']),
        // Before version 23 the question was kept as the description.
        question: r.containsKey('question') || db.userVersion >= 23
            ? text(r['question'])
            : text(r['description']),
        description: r.containsKey('question') || db.userVersion >= 23
            ? text(r['description'])
            : '',
        color: (whole(r['color']) ?? 8).clamp(0, 19),
        archived: (whole(r['archived']) ?? 0) != 0,
        position: habits.length,
        frequency: numerator < 1 || denominator < 1
            ? HabitFrequency.daily
            : HabitFrequency(numerator, denominator),
        type: whole(r['type']) == 1 ? HabitType.numerical : HabitType.yesNo,
        targetType: whole(r['target_type']) == 1
            ? TargetType.atMost
            : TargetType.atLeast,
        targetValue: switch (r['target_value']) {
          final num v => v.toDouble(),
          _ => 0,
        },
        unit: text(r['unit']),
        reminder: hour == null || minute == null
            ? null
            : HabitReminder(
                hour.clamp(0, 23),
                minute.clamp(0, 59),
                days == 0 ? 127 : days,
              ),
        entries: entries[id] ?? const {},
      ),
    );
  }
  return LoopBackup(habits);
}

/// [incoming] laid over [existing]: a habit already there takes the imported
/// settings and days, and keeps the days the import does not have. New ones go
/// to the end.
List<Habit> mergeHabits(List<Habit> existing, List<Habit> incoming) {
  final byId = {for (final h in incoming) h.id: h};
  final known = {for (final h in existing) h.id};
  final merged = [
    for (final h in existing)
      switch (byId[h.id]) {
        null => h,
        final i => i.copyWith(
          position: h.position,
          entries: {...h.entries, ...i.entries},
        ),
      },
  ];
  var position = existing.fold(-1, (m, h) => h.position > m ? h.position : m);
  for (final h in incoming) {
    if (!known.contains(h.id)) merged.add(h.copyWith(position: ++position));
  }
  return merged;
}
