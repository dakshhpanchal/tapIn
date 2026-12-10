import 'package:equatable/equatable.dart';
import 'package:opennutritracker/core/data/dbo/daily_metrics_dbo.dart';

enum StepsSource { manual, health }

/// A day's once-a-day numbers. [day] is the logical day at midnight.
class DailyMetricsEntity extends Equatable {
  final DateTime day;
  final int? steps;
  final StepsSource? stepsSource;

  const DailyMetricsEntity({required this.day, this.steps, this.stepsSource});

  factory DailyMetricsEntity.fromDBO(DailyMetricsDBO dbo) => DailyMetricsEntity(
    day: DateTime(dbo.day.year, dbo.day.month, dbo.day.day),
    steps: dbo.steps,
    stepsSource: StepsSource.values
        .where((s) => s.name == dbo.stepsSource)
        .firstOrNull,
  );

  @override
  List<Object?> get props => [day, steps, stepsSource];
}
