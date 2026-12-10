import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:logging/logging.dart';
import 'package:opennutritracker/core/data/dbo/daily_metrics_dbo.dart';
import 'package:opennutritracker/core/utils/extensions.dart';
import 'package:opennutritracker/core/utils/hive_db_provider.dart';

class DailyMetricsDataSource {
  final log = Logger('DailyMetricsDataSource');
  final HiveDBProvider _db;

  DailyMetricsDataSource(this._db);

  Box<DailyMetricsDBO> get _box => _db.dailyMetricsBox;

  static DateTime _dayOf(DateTime d) => DateTime(d.year, d.month, d.day);

  Future<DailyMetricsDBO?> get(DateTime day) async =>
      _box.get(_dayOf(day).toParsedDay());

  Future<List<DailyMetricsDBO>> all() async => _box.values.toList();

  Future<void> put(DailyMetricsDBO dbo) async {
    dbo.day = _dayOf(dbo.day);
    // An empty row says nothing: dropping it keeps the box to real days.
    if (dbo.steps == null) {
      await _box.delete(dbo.day.toParsedDay());
      return;
    }
    await _box.put(dbo.day.toParsedDay(), dbo);
  }

  Future<void> putAll(Iterable<DailyMetricsDBO> rows) async {
    log.fine('Saving ${rows.length} daily metric rows');
    await _box.putAll({
      for (final r in rows)
        if (r.steps != null)
          _dayOf(r.day).toParsedDay(): r..day = _dayOf(r.day),
    });
  }
}
