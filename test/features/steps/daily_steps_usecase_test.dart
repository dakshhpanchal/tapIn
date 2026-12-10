import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/domain/entity/daily_metrics_entity.dart';
import 'package:opennutritracker/core/domain/usecase/daily_steps_usecase.dart';

import 'steps_test_fakes.dart';

void main() {
  late FakeDailyMetricsRepository repo;
  late DailyStepsUsecase steps;
  final day = DateTime(2026, 12, 9);

  setUp(() {
    repo = FakeDailyMetricsRepository();
    steps = DailyStepsUsecase(repo);
  });

  test('sets the day, does not add to it', () async {
    await steps.setSteps(day, 4000);
    await steps.setSteps(day, 6500);
    expect(await steps.stepsOn(day), 6500);
  });

  test('a time of day lands on that day', () async {
    await steps.setSteps(DateTime(2026, 12, 9, 18, 30), 7000);
    expect(await steps.stepsByDay(), {day: 7000});
  });

  test('null clears the day', () async {
    await steps.setSteps(day, 4000);
    await steps.setSteps(day, null);
    expect(await steps.stepsOn(day), isNull);
    expect(await steps.stepsByDay(), isEmpty);
  });

  test('a health value never replaces a typed one', () async {
    await steps.setSteps(day, 5000);
    final changed = await steps.setSteps(day, 9000, source: StepsSource.health);
    expect(changed, isFalse);
    expect(await steps.stepsOn(day), 5000);
  });

  test('a typed value replaces a health one', () async {
    await steps.setSteps(day, 9000, source: StepsSource.health);
    await steps.setSteps(day, 5000);
    expect(await steps.stepsOn(day), 5000);
  });

  test('the same value again writes and tells nothing', () async {
    final heard = [];
    steps.changes.listen(heard.add);
    await steps.setSteps(day, 4000);
    final writes = repo.writes;
    expect(await steps.setSteps(day, 4000), isFalse);
    await Future<void>.delayed(Duration.zero);
    expect(repo.writes, writes);
    expect(heard, hasLength(1));
  });
}
