import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:opennutritracker/core/utils/id_generator.dart';
import 'package:opennutritracker/features/habits/data/habit_repository.dart';
import 'package:opennutritracker/features/habits/data/loop_importer.dart';
import 'package:opennutritracker/features/habits/domain/habit.dart';
import 'package:opennutritracker/features/habits/domain/habit_list_prefs.dart';

@immutable
class HabitsState {
  /// Every habit, in the order the user put them.
  final List<Habit> habits;
  final HabitListPrefs prefs;
  final Set<String> selected;
  final Day today;

  /// Whose habits these are.
  final String profileId;

  /// What the list shows.
  late final List<Habit> visible = prefs.apply(habits, today);

  HabitsState({
    this.habits = const [],
    this.prefs = const HabitListPrefs(),
    this.selected = const {},
    required this.today,
    this.profileId = '',
  });

  List<Habit> get selection => [
    for (final h in habits)
      if (selected.contains(h.id)) h,
  ];

  HabitsState copyWith({
    List<Habit>? habits,
    HabitListPrefs? prefs,
    Set<String>? selected,
    Day? today,
  }) => HabitsState(
    habits: habits ?? this.habits,
    prefs: prefs ?? this.prefs,
    selected: selected ?? this.selected,
    today: today ?? this.today,
    profileId: profileId,
  );
}

class HabitsCubit extends Cubit<HabitsState> {
  final HabitRepository _repository;
  final Listenable? _profileChanges;
  final DateTime Function() _now;

  HabitsCubit(
    this._repository,
    this._profileChanges, {
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now,
       super(HabitsState(today: dayOf((now ?? DateTime.now)()))) {
    _profileChanges?.addListener(load);
  }

  @override
  Future<void> close() {
    _profileChanges?.removeListener(load);
    return super.close();
  }

  /// The active profile's habits, after start-up or a switch.
  void load() {
    final prefs = _repository.getPrefs();
    emit(
      HabitsState(
        habits: _repository.getHabits(),
        prefs: prefs,
        today: prefs.dayAt(_now()),
        profileId: _repository.profileId,
      ),
    );
  }

  /// Takes in [incoming], from a backup; see [mergeHabits].
  Future<void> importHabits(List<Habit> incoming) async {
    final merged = mergeHabits(state.habits, incoming);
    final before = {for (final h in state.habits) h.id: h};
    emit(state.copyWith(habits: merged, selected: const {}));
    await _repository.saveAll(merged.where((h) => !identical(before[h.id], h)));
  }

  /// Moves on to the new day when midnight has passed.
  void refreshDay() {
    final today = state.prefs.dayAt(_now());
    if (today != state.today) emit(state.copyWith(today: today));
  }

  Habit? byId(String id) => state.habits.where((h) => h.id == id).firstOrNull;

  Future<void> create(Habit draft) async {
    // Someone new: a tap ticks. Whoever already has habits keeps the taps
    // they are used to.
    if (state.habits.isEmpty && !_repository.hasPrefs) {
      await setPrefs(state.prefs.copyWith(shortToggle: true));
    }
    final last = state.habits.fold(
      -1,
      (m, h) => h.position > m ? h.position : m,
    );
    final habit = Habit(
      id: IdGenerator.getUniqueID(),
      name: draft.name,
      question: draft.question,
      description: draft.description,
      color: draft.color,
      type: draft.type,
      frequency: draft.frequency,
      targetType: draft.targetType,
      targetValue: draft.targetValue,
      unit: draft.unit,
      reminder: draft.reminder,
      position: last + 1,
    );
    emit(state.copyWith(habits: [...state.habits, habit]));
    await _repository.save(habit);
  }

  Future<void> update(Habit habit) => _replace([habit]);

  Future<void> _replace(List<Habit> changed) async {
    final byId = {for (final h in changed) h.id: h};
    emit(
      state.copyWith(habits: [for (final h in state.habits) byId[h.id] ?? h]),
    );
    await _repository.saveAll(changed);
  }

  Future<void> setEntry(String id, Day day, HabitEntry entry) async {
    final habit = byId(id);
    if (habit != null) await _replace([habit.withEntry(day, entry)]);
  }

  /// The next value for [day]; returns it.
  Future<int?> toggle(String id, Day day) async {
    final habit = byId(id);
    if (habit == null) return null;
    final entry = habit.entryOn(day, state.today);
    final next = EntryValue.nextToggle(
      entry.value,
      skipDays: state.prefs.skipDays,
      questionMarks: state.prefs.questionMarks,
    );
    await setEntry(id, day, HabitEntry(next, entry.notes));
    return next;
  }

  // Selection -----------------------------------------------------------

  void toggleSelected(String id) => emit(
    state.copyWith(
      selected: state.selected.contains(id)
          ? ({...state.selected}..remove(id))
          : {...state.selected, id},
    ),
  );

  void clearSelection() {
    if (state.selected.isNotEmpty) emit(state.copyWith(selected: const {}));
  }

  Future<void> archiveSelected(bool archived) async {
    final changed = [
      for (final h in state.selection) h.copyWith(archived: archived),
    ];
    clearSelection();
    await _replace(changed);
  }

  Future<void> colorSelected(int color) async {
    final changed = [for (final h in state.selection) h.copyWith(color: color)];
    clearSelection();
    await _replace(changed);
  }

  /// Deletes the selected habits and returns them, for Undo.
  Future<List<Habit>> deleteSelected() => delete(state.selected);

  Future<List<Habit>> delete(Set<String> ids) async {
    final gone = [
      for (final h in state.habits)
        if (ids.contains(h.id)) h,
    ];
    emit(
      state.copyWith(
        selected: const {},
        habits: [
          for (final h in state.habits)
            if (!ids.contains(h.id)) h,
        ],
      ),
    );
    await _repository.delete(ids);
    return gone;
  }

  Future<void> restore(List<Habit> habits) async {
    final ids = {for (final h in habits) h.id};
    emit(
      state.copyWith(
        habits: [
          for (final h in state.habits)
            if (!ids.contains(h.id)) h,
          ...habits,
        ]..sort((a, b) => a.position - b.position),
      ),
    );
    await _repository.saveAll(habits);
  }

  /// Moves a row of the visible list, when the order is the user's own.
  Future<void> reorder(int from, int to) async {
    if (state.prefs.primary != HabitOrder.position || from == to) return;
    final visible = [...state.visible];
    final moved = visible.removeAt(from);
    visible.insert(to, moved);
    // Hidden habits keep their places among the rest.
    final shown = {for (final h in visible) h.id};
    final next = visible.iterator;
    final ordered = [
      for (final h in state.habits)
        if (shown.contains(h.id)) (next..moveNext()).current else h,
    ];
    final changed = <Habit>[];
    final habits = <Habit>[];
    for (var i = 0; i < ordered.length; i++) {
      final h = ordered[i].position == i
          ? ordered[i]
          : ordered[i].copyWith(position: i);
      if (!identical(h, ordered[i])) changed.add(h);
      habits.add(h);
    }
    emit(state.copyWith(habits: habits, selected: const {}));
    await _repository.saveAll(changed);
  }

  // View ----------------------------------------------------------------

  Future<void> setPrefs(HabitListPrefs prefs) async {
    emit(state.copyWith(prefs: prefs, today: prefs.dayAt(_now())));
    await _repository.savePrefs(prefs);
  }

  Future<void> sortBy(HabitOrder order) =>
      setPrefs(state.prefs.sortedBy(order));
}
