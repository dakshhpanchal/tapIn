import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/data/dbo/config_dbo.dart';
import 'package:opennutritracker/features/settings/domain/goal_settings_backup.dart';

void main() {
  test('the step goal goes into goal settings and back', () {
    final config = ConfigDBO.empty()..dailyStepGoal = 9000;
    final json = GoalSettingsBackup.fromConfigDBO(config).toJson();
    expect(json['dailyStepGoal'], 9000);
    expect(GoalSettingsBackup.fromJson(json)!.dailyStepGoal, 9000);
  });

  test('older files without it, or a bad value, still restore', () {
    final old = GoalSettingsBackup.fromConfigDBO(ConfigDBO.empty()).toJson();
    expect(old.containsKey('dailyStepGoal'), isFalse);
    expect(GoalSettingsBackup.fromJson(old)!.dailyStepGoal, isNull);
    expect(
      GoalSettingsBackup.fromJson({...old, 'dailyStepGoal': 5})!.dailyStepGoal,
      isNull,
    );
  });
}
