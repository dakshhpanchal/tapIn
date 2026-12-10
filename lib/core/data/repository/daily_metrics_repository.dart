import 'package:opennutritracker/core/data/data_source/daily_metrics_data_source.dart';
import 'package:opennutritracker/core/data/dbo/daily_metrics_dbo.dart';
import 'package:opennutritracker/core/domain/entity/daily_metrics_entity.dart';

class DailyMetricsRepository {
  final DailyMetricsDataSource _source;

  DailyMetricsRepository(this._source);

  Future<DailyMetricsEntity?> get(DateTime day) async {
    final dbo = await _source.get(day);
    return dbo == null ? null : DailyMetricsEntity.fromDBO(dbo);
  }

  Future<List<DailyMetricsEntity>> getAll() async =>
      (await _source.all()).map(DailyMetricsEntity.fromDBO).toList();

  Future<List<DailyMetricsDBO>> getAllDBO() => _source.all();

  Future<void> save(DailyMetricsEntity e) =>
      _source.put(DailyMetricsDBO.fromEntity(e));

  Future<void> saveAllDBO(Iterable<DailyMetricsDBO> rows) =>
      _source.putAll(rows);
}
