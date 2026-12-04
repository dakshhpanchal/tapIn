import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/domain/entity/kcal_goal_breakdown_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_gender_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_pal_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_weight_goal_entity.dart';
import 'package:opennutritracker/core/utils/calc/calorie_goal_calc.dart';

void main() {
  UserEntity user(double kg) => UserEntity(
    birthday: DateTime(1998, 5, 1),
    heightCM: 178,
    weightKG: kg,
    gender: UserGenderEntity.male,
    goal: UserWeightGoalEntity.loseWeight,
    pal: UserPALEntity.active,
  );

  test('a locked total does not follow the weight; activities still add', () {
    final light = CalorieGoalCalc.getTotalKcalGoal(user(70), 0);
    final heavy = CalorieGoalCalc.getTotalKcalGoal(user(80), 0);
    expect(heavy, greaterThan(light), reason: 'unlocked, it follows');
    for (final kg in [60.0, 70.0, 80.25]) {
      expect(
        CalorieGoalCalc.getTotalKcalGoal(user(kg), 0, lockedKcalGoal: 2300),
        2300,
      );
    }
    expect(
      CalorieGoalCalc.getTotalKcalGoal(
        user(70),
        250,
        kcalUserAdjustment: -400,
        lockedKcalGoal: 2300,
      ),
      2550,
    );
  });

  test('a typed total is the base plus the adjustment', () {
    final u = user(72.45);
    final base = CalorieGoalCalc.getBaseKcalGoal(u);
    expect(
      CalorieGoalCalc.getTotalKcalGoal(u, 0, kcalUserAdjustment: 2100 - base),
      closeTo(2100, 1e-9),
    );
  });

  test('locked, the breakdown still adds up to the total', () {
    final b = KcalGoalBreakdownEntity.compute(
      user: user(81.3),
      userKcalAdjustment: 100,
      lockedKcalGoal: 2300,
      totalKcalActivities: 150,
    );
    expect(b.totalKcalGoal, 2450);
    expect(
      b.tdeeKcal +
          b.effectiveAdjustmentKcal +
          b.manualKcalAdjustment +
          b.activityKcal,
      closeTo(2450, 1e-9),
    );
  });
}
