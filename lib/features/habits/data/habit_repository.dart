import 'dart:convert';

import 'package:logging/logging.dart';
import 'package:opennutritracker/core/utils/hive_db_provider.dart';
import 'package:opennutritracker/features/habits/data/loop_importer.dart';
import 'package:opennutritracker/features/habits/domain/habit.dart';
import 'package:opennutritracker/features/habits/domain/habit_list_prefs.dart';

/// Reads and writes the active profile's habits, as JSON strings in its
/// encrypted box.
class HabitRepository {
  static const _prefsKey = '_prefs';
  static final _log = Logger('HabitRepository');

  final HiveDBProvider _db;

  HabitRepository(this._db);

  String get profileId => _db.activeProfileId;

  List<Habit> getHabits() {
    final box = _db.habitBox;
    if (box == null) return const [];
    final habits = <Habit>[];
    for (final key in box.keys) {
      if (key == _prefsKey) continue;
      try {
        habits.add(Habit.decode(box.get(key)!));
      } catch (e) {
        // One unreadable habit must not take the others with it. It is left
        // where it is.
        _log.severe('Could not read habit $key: $e');
      }
    }
    return habits..sort((a, b) => a.position - b.position);
  }

  Future<void> save(Habit habit) async =>
      _db.habitBox?.put(habit.id, habit.encode());

  Future<void> saveAll(Iterable<Habit> habits) async =>
      _db.habitBox?.putAll({for (final h in habits) h.id: h.encode()});

  Future<void> delete(Iterable<String> ids) async =>
      _db.habitBox?.deleteAll(ids);

  // Backup --------------------------------------------------------------

  static const backupFileName = 'user_habits.json';

  String exportJson() => jsonEncode({
    'version': 1,
    'prefs': getPrefs().toJson(),
    'habits': [for (final h in getHabits()) jsonDecode(h.encode())],
  });

  /// Throws when [raw] is not a habits backup.
  static ({List<Habit> habits, HabitListPrefs prefs}) parseBackup(String raw) {
    final json = jsonDecode(raw) as Map<String, dynamic>;
    return (
      habits: [
        for (final h in json['habits'] as List) Habit.decode(jsonEncode(h)),
      ],
      prefs: HabitListPrefs.fromJson(
        (json['prefs'] as Map<String, dynamic>?) ?? const {},
      ),
    );
  }

  /// Lays a backup over what is there; nothing is removed.
  Future<void> restore(
    ({List<Habit> habits, HabitListPrefs prefs}) backup,
  ) async {
    await saveAll(mergeHabits(getHabits(), backup.habits));
    await savePrefs(backup.prefs);
  }

  bool get hasPrefs => _db.habitBox?.get(_prefsKey) != null;

  HabitListPrefs getPrefs() {
    final raw = _db.habitBox?.get(_prefsKey);
    if (raw == null) return const HabitListPrefs();
    try {
      return HabitListPrefs.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return const HabitListPrefs();
    }
  }

  Future<void> savePrefs(HabitListPrefs prefs) async =>
      _db.habitBox?.put(_prefsKey, jsonEncode(prefs.toJson()));
}
