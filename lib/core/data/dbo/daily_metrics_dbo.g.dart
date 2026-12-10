// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'daily_metrics_dbo.dart';

// **************************************************************************
// TypeAdapterGenerator
// **************************************************************************

class DailyMetricsDBOAdapter extends TypeAdapter<DailyMetricsDBO> {
  @override
  final typeId = 24;

  @override
  DailyMetricsDBO read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return DailyMetricsDBO(
      day: fields[0] as DateTime,
      steps: (fields[1] as num?)?.toInt(),
      stepsSource: fields[2] as String?,
    );
  }

  @override
  void write(BinaryWriter writer, DailyMetricsDBO obj) {
    writer
      ..writeByte(3)
      ..writeByte(0)
      ..write(obj.day)
      ..writeByte(1)
      ..write(obj.steps)
      ..writeByte(2)
      ..write(obj.stepsSource);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DailyMetricsDBOAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

DailyMetricsDBO _$DailyMetricsDBOFromJson(Map<String, dynamic> json) =>
    DailyMetricsDBO(
      day: DateTime.parse(json['day'] as String),
      steps: (json['steps'] as num?)?.toInt(),
      stepsSource: json['stepsSource'] as String?,
    );

Map<String, dynamic> _$DailyMetricsDBOToJson(DailyMetricsDBO instance) =>
    <String, dynamic>{
      'day': instance.day.toIso8601String(),
      'steps': instance.steps,
      'stepsSource': instance.stepsSource,
    };
