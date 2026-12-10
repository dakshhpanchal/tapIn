import 'dart:async';

import 'package:opennutritracker/core/data/repository/daily_metrics_repository.dart';
import 'package:opennutritracker/core/domain/entity/daily_metrics_entity.dart';

/// One change to a day's steps, as [DailyStepsUsecase.changes] reports it.
typedef StepsChange = ({DateTime day, int? steps, StepsSource source});

/// Reads and writes the day's step count. Every write goes through here so
/// the linked habit, Home and Trends hear about it on [changes].
class DailyStepsUsecase {
  final DailyMetricsRepository _repository;
  final _changes = StreamController<StepsChange>.broadcast();

  DailyStepsUsecase(this._repository);

  Stream<StepsChange> get changes => _changes.stream;

  static DateTime _dayOf(DateTime d) => DateTime(d.year, d.month, d.day);

  Future<int?> stepsOn(DateTime day) async =>
      (await _repository.get(_dayOf(day)))?.steps;

  /// Steps by logical day (midnight), days without a count left out.
  Future<Map<DateTime, int>> stepsByDay() async => {
    for (final m in await _repository.getAll())
      if (m.steps != null) m.day: m.steps!,
  };

  /// Sets (not adds) the day's steps; null clears the day. A
  /// [StepsSource.health] value never replaces a manual one. Returns whether
  /// anything changed.
  Future<bool> setSteps(
    DateTime day,
    int? steps, {
    StepsSource source = StepsSource.manual,
  }) async {
    final d = _dayOf(day);
    final old = await _repository.get(d);
    if (source == StepsSource.health &&
        old?.stepsSource == StepsSource.manual &&
        old?.steps != null) {
      return false;
    }
    final value = steps == null || steps < 0 ? null : steps;
    if (old?.steps == value &&
        (value == null || old?.stepsSource == source)) {
      return false;
    }
    await _repository.save(
      DailyMetricsEntity(day: d, steps: value, stepsSource: source),
    );
    _changes.add((day: d, steps: value, source: source));
    return true;
  }
}
