import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:logging/logging.dart';
import 'package:opennutritracker/core/data/data_source/health/health_service.dart';
import 'package:opennutritracker/core/domain/entity/daily_metrics_entity.dart';
import 'package:opennutritracker/core/domain/usecase/daily_steps_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_config_usecase.dart';
import 'package:opennutritracker/core/utils/calc/day_boundary_calc.dart';

/// True in a build made with `--dart-define=NO_HEALTH_STEPS=true`, whose
/// manifest leaves out the Health Connect steps permission: the sync is
/// hidden and never runs.
const bool kNoHealthSteps = bool.fromEnvironment('NO_HEALTH_STEPS');

/// Whether this build can offer the Health Connect steps sync at all.
bool get healthStepsSupported =>
    !kNoHealthSteps &&
    !kIsWeb &&
    defaultTargetPlatform == TargetPlatform.android;

/// Fills the day's steps from Health Connect when the app starts and comes
/// back to the front, for the last [days] days. A typed value is never
/// replaced (see [DailyStepsUsecase.setSteps]).
class StepsHealthSync with WidgetsBindingObserver {
  static final _log = Logger('StepsHealthSync');
  static const days = 30;

  final HealthService _health;
  final DailyStepsUsecase _steps;
  final GetConfigUsecase _getConfig;

  bool _started = false;
  Future<int>? _running;
  DateTime? _lastRun;

  StepsHealthSync(this._health, this._steps, this._getConfig);

  Future<void> start() async {
    if (_started || !healthStepsSupported) return;
    _started = true;
    WidgetsBinding.instance.addObserver(this);
    await sync();
  }

  void dispose() {
    if (_started) WidgetsBinding.instance.removeObserver(this);
    _started = false;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(sync());
  }

  /// Reads and stores the steps; returns how many days changed. A run in
  /// the last minute is not repeated unless [force]d. Never throws.
  Future<int> sync({bool force = false}) {
    final last = _lastRun;
    if (!force &&
        last != null &&
        DateTime.now().difference(last) < const Duration(minutes: 1)) {
      return Future.value(0);
    }
    return _running ??= _sync().whenComplete(() => _running = null);
  }

  Future<int> _sync() async {
    try {
      final config = await _getConfig.getConfig();
      if (!healthStepsSupported ||
          !config.trackSteps ||
          !config.stepsHealthSync) {
        return 0;
      }
      _lastRun = DateTime.now();
      final offset = config.dayStartOffsetTotalMinutes;
      final today = DayBoundaryCalc.currentLogicalDayMinutes(offset);
      final from = DateTime(today.year, today.month, today.day - (days - 1));
      final byDay = await _health.readStepsByDay(
        from: from,
        to: today,
        dayStartMinutes: offset,
      );
      var changed = 0;
      for (final MapEntry(key: day, value: n) in byDay.entries) {
        if (await _steps.setSteps(day, n, source: StepsSource.health)) {
          changed++;
        }
      }
      _log.fine('Synced steps for $changed of ${byDay.length} days');
      return changed;
    } catch (e, s) {
      _log.warning('Could not sync steps from Health Connect', e, s);
      return 0;
    }
  }
}
