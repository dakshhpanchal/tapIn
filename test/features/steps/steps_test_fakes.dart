import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/data/dbo/daily_metrics_dbo.dart';
import 'package:opennutritracker/core/data/repository/daily_metrics_repository.dart';
import 'package:opennutritracker/core/domain/entity/app_theme_entity.dart';
import 'package:opennutritracker/core/domain/entity/config_entity.dart';
import 'package:opennutritracker/core/domain/entity/daily_metrics_entity.dart';
import 'package:opennutritracker/core/domain/usecase/add_config_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_config_usecase.dart';
import 'package:opennutritracker/features/habits/domain/habit.dart';
import 'package:opennutritracker/features/habits/presentation/habits_cubit.dart';

/// Steps kept in memory, as the Hive box keeps them: one row a day.
class FakeDailyMetricsRepository extends Fake
    implements DailyMetricsRepository {
  final rows = <DateTime, DailyMetricsEntity>{};
  int writes = 0;

  @override
  Future<DailyMetricsEntity?> get(DateTime day) async => rows[day];

  @override
  Future<List<DailyMetricsEntity>> getAll() async => rows.values.toList();

  @override
  Future<List<DailyMetricsDBO>> getAllDBO() async =>
      rows.values.map(DailyMetricsDBO.fromEntity).toList();

  @override
  Future<void> save(DailyMetricsEntity e) async {
    writes++;
    if (e.steps == null) {
      rows.remove(e.day);
    } else {
      rows[e.day] = e;
    }
  }
}

/// The steps settings, held in memory.
class FakeStepsConfig extends Fake
    implements GetConfigUsecase, AddConfigUsecase {
  bool trackSteps;
  String? stepsHabitId;

  FakeStepsConfig({this.trackSteps = true, this.stepsHabitId});

  @override
  Future<ConfigEntity> getConfig() async => ConfigEntity(
    true,
    true,
    false,
    AppThemeEntity.system,
    trackSteps: trackSteps,
    stepsHabitId: stepsHabitId,
  );

  @override
  Future<void> setConfigStepsHabitId(String? id) async => stepsHabitId = id;
}

/// The habits list, without Hive: [setEntry] changes it and tells the
/// listeners, as the real one does.
class FakeHabitsCubit extends Fake implements HabitsCubit {
  final _controller = StreamController<HabitsState>.broadcast(sync: true);
  late HabitsState _state;
  int setEntryCalls = 0;

  FakeHabitsCubit(List<Habit> habits) {
    _state = HabitsState(habits: habits, today: dayOf(DateTime(2026, 12, 10)));
  }

  @override
  HabitsState get state => _state;

  @override
  Stream<HabitsState> get stream => _controller.stream;

  @override
  Habit? byId(String id) => _state.habits.where((h) => h.id == id).firstOrNull;

  void emitHabits(List<Habit> habits) {
    _state = _state.copyWith(habits: habits);
    _controller.add(_state);
  }

  /// As if the user changed the habit on its screen.
  void userSets(String id, DateTime date, HabitEntry entry) => emitHabits([
    for (final h in _state.habits)
      h.id == id ? h.withEntry(dayOf(date), entry) : h,
  ]);

  @override
  Future<void> setEntry(String id, Day day, HabitEntry entry) async {
    setEntryCalls++;
    emitHabits([
      for (final h in _state.habits) h.id == id ? h.withEntry(day, entry) : h,
    ]);
  }
}
