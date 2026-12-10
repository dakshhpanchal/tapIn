import 'dart:async';

import 'package:logging/logging.dart';
import 'package:opennutritracker/core/domain/usecase/add_config_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/daily_steps_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_config_usecase.dart';
import 'package:opennutritracker/features/habits/domain/habit.dart';
import 'package:opennutritracker/features/habits/presentation/habits_cubit.dart';

/// Keeps the day's steps and a measurable habit the same, both ways: steps
/// set on Home or synced from Health Connect go into the habit, and a value
/// entered in the habit (on screen, from its widget or its reminder) goes
/// into the steps. The habit keeps its streak, score and reminder.
class StepsHabitSync {
  static final _log = Logger('StepsHabitSync');

  final HabitsCubit _habits;
  final DailyStepsUsecase _steps;
  final GetConfigUsecase _getConfig;
  final AddConfigUsecase _addConfig;

  StreamSubscription<HabitsState>? _habitChanges;
  StreamSubscription<StepsChange>? _stepChanges;

  /// The linked habit, while steps are tracked.
  String? _habitId;
  String _profileId = '';

  /// The linked habit's entries as last seen, in steps. A change to the
  /// habit is what differs from this; a write from here updates it first,
  /// so it does not come back.
  Map<Day, int> _seen = const {};

  /// One write at a time, in order.
  Future<void> _queue = Future.value();

  StepsHabitSync(this._habits, this._steps, this._getConfig, this._addConfig);

  /// Steps in a habit entry, or null when the day holds nothing.
  static int? stepsOf(HabitEntry? entry) {
    if (entry == null) return null;
    final v = entry.value;
    if (v == EntryValue.unknown || v == EntryValue.skip || v < 0) return null;
    return (v / 1000).round();
  }

  static Map<Day, int> _stepsIn(Habit habit) => {
    for (final e in habit.entries.entries)
      if (stepsOf(e.value) != null) e.key: stepsOf(e.value)!,
  };

  /// Measurable habits that could hold steps, those that look like steps
  /// first.
  static List<Habit> candidates(Iterable<Habit> habits) {
    final list = [
      for (final h in habits)
        if (h.isNumerical && !h.archived) h,
    ];
    list.sort((a, b) {
      final sa = looksLikeSteps(a) ? 0 : 1;
      final sb = looksLikeSteps(b) ? 0 : 1;
      return sa != sb ? sa - sb : a.position - b.position;
    });
    return list;
  }

  static bool looksLikeSteps(Habit h) =>
      h.name.toLowerCase().contains('step') ||
      h.unit.toLowerCase().contains('step');

  Habit? get _linked {
    final id = _habitId;
    if (id == null) return null;
    final habit = _habits.byId(id);
    return habit == null || habit.archived || !habit.isNumerical
        ? null
        : habit;
  }

  Future<void> start() async {
    await reload();
    _habitChanges ??= _habits.stream.listen(_onHabits);
    _stepChanges ??= _steps.changes.listen(_onSteps);
  }

  /// Reads which habit is linked again, after a setting or profile changed.
  Future<void> reload() async {
    final config = await _getConfig.getConfig();
    _habitId = config.trackSteps ? config.stepsHabitId : null;
    _profileId = _habits.state.profileId;
    final habit = _linked;
    _seen = habit == null ? const {} : _stepsIn(habit);
  }

  void dispose() {
    _habitChanges?.cancel();
    _stepChanges?.cancel();
    _habitChanges = null;
    _stepChanges = null;
  }

  /// Links [habitId] and copies its days into the steps where a day has
  /// none yet. Returns how many days were copied.
  Future<int> link(String habitId) async {
    await _addConfig.setConfigStepsHabitId(habitId);
    await reload();
    final habit = _linked;
    if (habit == null) return 0;
    var copied = 0;
    final existing = await _steps.stepsByDay();
    for (final MapEntry(key: day, value: steps) in _stepsIn(habit).entries) {
      final date = dateOf(day);
      final local = DateTime(date.year, date.month, date.day);
      if (existing.containsKey(local)) continue;
      if (await _steps.setSteps(local, steps)) copied++;
    }
    // Days that had steps before the link go into the habit too.
    for (final MapEntry(key: date, value: steps) in existing.entries) {
      await _write(date, steps);
    }
    return copied;
  }

  Future<void> unlink() async {
    await _addConfig.setConfigStepsHabitId(null);
    await reload();
  }

  void _onHabits(HabitsState state) {
    if (state.profileId != _profileId) {
      // Another profile's habits: its own link, nothing to copy.
      _queue = _queue.then((_) => reload());
      return;
    }
    final habit = _linked;
    if (habit == null) return;
    final now = _stepsIn(habit);
    final before = _seen;
    _seen = now;
    for (final day in {...before.keys, ...now.keys}) {
      final value = now[day];
      if (value == before[day]) continue;
      final date = dateOf(day);
      final local = DateTime(date.year, date.month, date.day);
      _queue = _queue.then((_) async {
        try {
          await _steps.setSteps(local, value);
        } catch (e, s) {
          _log.warning('Could not copy the habit into steps', e, s);
        }
      });
    }
  }

  void _onSteps(StepsChange change) {
    if (_linked == null) return;
    _queue = _queue.then((_) => _write(change.day, change.steps));
  }

  Future<void> _write(DateTime date, int? steps) async {
    final habit = _linked;
    if (habit == null) return;
    final day = dayOf(date);
    if (_seen[day] == steps) return;
    _seen = {..._seen};
    if (steps == null) {
      _seen.remove(day);
    } else {
      _seen[day] = steps;
    }
    final old = habit.entries[day];
    final entry = steps == null
        ? HabitEntry(EntryValue.unknown, old?.notes ?? '')
        : HabitEntry(steps * 1000, old?.notes ?? '');
    try {
      await _habits.setEntry(habit.id, day, entry);
    } catch (e, s) {
      _log.warning('Could not copy the steps into the habit', e, s);
    }
  }
}
