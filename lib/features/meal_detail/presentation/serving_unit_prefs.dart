import 'dart:convert';

import 'package:opennutritracker/core/utils/hive_db_provider.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';

/// Remembers the unit each food was last logged in (g, ml, oz, serving...),
/// so it opens on that unit next time. Kept with the app's other small flags.
class ServingUnitPrefs {
  static const _key = 'serving_units';

  /// Foods remembered at most; the oldest are dropped beyond this.
  static const _max = 500;

  static String? _foodKey(MealEntity meal) {
    final code = meal.code;
    if (code != null && code.isNotEmpty) return code;
    final name = meal.name;
    return name == null || name.isEmpty ? null : 'name:$name';
  }

  static Map<String, String> _all() {
    try {
      final raw = locator<HiveDBProvider>().gymMetaBox.get(_key);
      if (raw == null) return {};
      return Map<String, String>.from(jsonDecode(raw) as Map);
    } catch (_) {
      return {};
    }
  }

  /// The unit [meal] was last logged in, or null.
  static String? read(MealEntity meal) {
    final key = _foodKey(meal);
    return key == null ? null : _all()[key];
  }

  static Future<void> save(MealEntity meal, String unit) async {
    final key = _foodKey(meal);
    if (key == null) return;
    try {
      final all = _all()
        ..remove(key)
        ..[key] = unit; // last used goes to the end
      while (all.length > _max) {
        all.remove(all.keys.first);
      }
      await locator<HiveDBProvider>().gymMetaBox.put(_key, jsonEncode(all));
    } catch (_) {
      // Not remembering is harmless.
    }
  }
}
