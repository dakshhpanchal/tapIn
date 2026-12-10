import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:json_annotation/json_annotation.dart';
import 'package:opennutritracker/core/domain/entity/daily_metrics_entity.dart';

part 'daily_metrics_dbo.g.dart';

/// One row per logical day for numbers measured once a day rather than
/// logged as entries: the day's step count for now. Keyed by
/// `day.toParsedDay()`, like the tracked days.
@HiveType(typeId: 24)
@JsonSerializable()
class DailyMetricsDBO extends HiveObject {
  @HiveField(0)
  DateTime day;

  @HiveField(1)
  int? steps;

  /// Where [steps] came from: 'manual' (typed, or from the linked habit) or
  /// 'health' (Health Connect). A sync never overwrites a manual day.
  @HiveField(2)
  String? stepsSource;

  DailyMetricsDBO({required this.day, this.steps, this.stepsSource});

  factory DailyMetricsDBO.fromEntity(DailyMetricsEntity e) => DailyMetricsDBO(
    day: e.day,
    steps: e.steps,
    stepsSource: e.stepsSource?.name,
  );

  factory DailyMetricsDBO.fromJson(Map<String, dynamic> json) =>
      _$DailyMetricsDBOFromJson(json);

  Map<String, dynamic> toJson() => _$DailyMetricsDBOToJson(this);
}
