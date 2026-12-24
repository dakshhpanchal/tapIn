import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:opennutritracker/core/data/data_source/config_data_source.dart';
import 'package:opennutritracker/features/weighing/pending_weighing.dart';

/// The weighings waiting for an after-weight, kept in the active profile's
/// config so they survive the app being closed in between.
class WeighingStore extends ChangeNotifier {
  final ConfigDataSource _config;
  final DateTime Function() _now;

  WeighingStore(this._config, {DateTime Function()? now})
    : _now = now ?? DateTime.now;

  /// The waiting weighings, oldest first; expired ones are left out.
  List<PendingWeighing> get all {
    final now = _now();
    return [
      for (final w in _read())
        if (!w.isExpired(now)) w,
    ]..sort((a, b) => a.weighedAt.compareTo(b.weighedAt));
  }

  PendingWeighing? forKey(String key) =>
      all.where((w) => w.key == key).firstOrNull;

  List<PendingWeighing> _read() {
    final json = _config.getConfigNow().pendingWeighings;
    if (json == null || json.isEmpty) return const [];
    try {
      final list = jsonDecode(json);
      if (list is! List) return const [];
      return [
        for (final item in list) ?PendingWeighing.fromJson(item),
      ];
    } catch (_) {
      return const [];
    }
  }

  Future<void> _write(List<PendingWeighing> list) async {
    await _config.setConfigPendingWeighings(
      list.isEmpty ? null : jsonEncode([for (final w in list) w.toJson()]),
    );
    notifyListeners();
  }

  /// Saves [weighing], replacing a waiting one for the same food.
  Future<void> put(PendingWeighing weighing) =>
      _write([...all.where((w) => w.key != weighing.key), weighing]);

  Future<void> remove(String key) =>
      _write(all.where((w) => w.key != key).toList());
}
