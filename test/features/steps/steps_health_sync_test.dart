import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/data/data_source/health/health_service.dart';
import 'package:opennutritracker/core/domain/usecase/daily_steps_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_config_usecase.dart';
import 'package:opennutritracker/core/domain/entity/app_theme_entity.dart';
import 'package:opennutritracker/core/domain/entity/config_entity.dart';
import 'package:opennutritracker/features/steps/data/steps_health_sync.dart';

import 'steps_test_fakes.dart';

class _Health extends Fake implements HealthService {
  Map<DateTime, int> steps = {};
  int reads = 0;
  bool fail = false;

  @override
  Future<Map<DateTime, int>> readStepsByDay({
    required DateTime from,
    required DateTime to,
    int dayStartMinutes = 0,
  }) async {
    reads++;
    if (fail) throw StateError('permission_denied');
    return steps;
  }
}

class _Config extends Fake implements GetConfigUsecase {
  bool trackSteps = true;
  bool sync = true;

  @override
  Future<ConfigEntity> getConfig() async => ConfigEntity(
    true,
    true,
    false,
    AppThemeEntity.system,
    trackSteps: trackSteps,
    stepsHealthSync: sync,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final now = DateTime.now();
  final yesterday = DateTime(now.year, now.month, now.day - 1);
  final before = DateTime(now.year, now.month, now.day - 2);

  late _Health health;
  late _Config config;
  late DailyStepsUsecase steps;
  late StepsHealthSync sync;

  setUp(() {
    health = _Health();
    config = _Config();
    steps = DailyStepsUsecase(FakeDailyMetricsRepository());
    sync = StepsHealthSync(health, steps, config);
  });

  test('fills the days, and never a typed one', () async {
    await steps.setSteps(before, 4000);
    health.steps = {yesterday: 9100, before: 12000};
    expect(await sync.sync(force: true), 1);
    expect(await steps.stepsByDay(), {yesterday: 9100, before: 4000});
  });

  test('a later read moves a synced day', () async {
    health.steps = {yesterday: 5000};
    await sync.sync(force: true);
    health.steps = {yesterday: 8000};
    await sync.sync(force: true);
    expect(await steps.stepsOn(yesterday), 8000);
  });

  test('off unless steps and the sync are both on', () async {
    health.steps = {yesterday: 5000};
    config.sync = false;
    expect(await sync.sync(force: true), 0);
    config
      ..sync = true
      ..trackSteps = false;
    expect(await sync.sync(force: true), 0);
    expect(health.reads, 0);
  });

  test('not again within a minute, unless forced', () async {
    await sync.sync(force: true);
    await sync.sync();
    expect(health.reads, 1);
    await sync.sync(force: true);
    expect(health.reads, 2);
  });

  test('a refused read is logged, not thrown', () async {
    health.fail = true;
    expect(await sync.sync(force: true), 0);
  });
}
