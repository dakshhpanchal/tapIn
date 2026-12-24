import 'dart:convert';

import 'package:opennutritracker/core/data/dbo/meal_dbo.dart';
import 'package:opennutritracker/core/domain/entity/intake_type_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';

/// A food container weighed before use, waiting for its weight after. The
/// difference is what was taken, so a bottle someone else also uses is only
/// counted for the time between the two weighings.
class PendingWeighing {
  /// How long a before-weight waits for its after-weight.
  static const maxAge = Duration(hours: 12);

  final MealEntity meal;
  final IntakeTypeEntity type;

  /// The day the intake is filed under: the one the food was opened for.
  final DateTime day;
  final double beforeGrams;
  final DateTime weighedAt;

  const PendingWeighing({
    required this.meal,
    required this.type,
    required this.day,
    required this.beforeGrams,
    required this.weighedAt,
  });

  /// One waiting weighing per food.
  static String keyOf(MealEntity meal) {
    final code = meal.code;
    return code != null && code.isNotEmpty ? code : 'name:${meal.name ?? ''}';
  }

  String get key => keyOf(meal);

  bool isExpired(DateTime now) => now.difference(weighedAt) > maxAge;

  Map<String, dynamic> toJson() => {
    // Through JSON text, so the nested nutriments become plain maps too.
    'meal': jsonDecode(jsonEncode(MealDBO.fromMealEntity(meal))),
    'type': type.name,
    'day': day.toIso8601String(),
    'before': beforeGrams,
    'at': weighedAt.toIso8601String(),
  };

  /// Null for an entry that cannot be read back.
  static PendingWeighing? fromJson(Object? json) {
    if (json is! Map) return null;
    try {
      final type = IntakeTypeEntity.values
          .where((t) => t.name == json['type'])
          .firstOrNull;
      final day = DateTime.tryParse('${json['day']}');
      final at = DateTime.tryParse('${json['at']}');
      final before = json['before'];
      if (type == null || day == null || at == null || before is! num) {
        return null;
      }
      return PendingWeighing(
        meal: MealEntity.fromMealDBO(
          MealDBO.fromJson(Map<String, dynamic>.from(json['meal'] as Map)),
        ),
        type: type,
        day: day,
        beforeGrams: before.toDouble(),
        weighedAt: at,
      );
    } catch (_) {
      return null;
    }
  }
}
