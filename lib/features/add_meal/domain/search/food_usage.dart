import 'dart:math' as math;

import 'package:opennutritracker/core/data/repository/intake_repository.dart';
import 'package:opennutritracker/core/utils/hidden_recents.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';

/// What the diary says about the foods the user eats: which ones, and how
/// much a habit each is. Foods taken off Recents are left out.
class FoodUsage {
  /// After this many days a log counts half as much.
  static const halfLifeDays = 14;

  final IntakeRepository _intakes;
  final HiddenRecents? _hidden;

  FoodUsage(this._intakes, [this._hidden]);

  static String keyOf(MealEntity meal) => HiddenRecents.keyOf(meal);

  /// Whether the user took [meal] off Recents and has not logged it since.
  bool isHidden(MealEntity meal) =>
      _hidden?.isHidden(meal, DateTime.fromMillisecondsSinceEpoch(0)) ?? false;

  /// Every food in the diary as last logged, with a habit score in 0..1: many
  /// recent logs near 1, one log long ago near 0.
  Future<Map<String, ({MealEntity meal, double habit})>> load({
    DateTime? now,
  }) async {
    final today = now ?? DateTime.now();
    final weight = <String, double>{};
    final latest = <String, dynamic>{};
    for (final intake in await _intakes.getAllIntakesDBO()) {
      final key = intake.meal.code ?? intake.meal.name ?? '';
      if (key.isEmpty) continue;
      final days = math.max(0, today.difference(intake.dateTime).inHours / 24);
      weight[key] = (weight[key] ?? 0) + math.pow(0.5, days / halfLifeDays);
      final seen = latest[key];
      if (seen == null || intake.dateTime.isAfter(seen.dateTime as DateTime)) {
        latest[key] = intake;
      }
    }
    final usage = <String, ({MealEntity meal, double habit})>{};
    for (final MapEntry(:key, :value) in latest.entries) {
      final meal = MealEntity.fromMealDBO(value.meal);
      if (_hidden?.isHidden(meal, value.dateTime as DateTime) ?? false) continue;
      usage[key] = (meal: meal, habit: 1 - math.exp(-weight[key]! / 2));
    }
    return usage;
  }
}
