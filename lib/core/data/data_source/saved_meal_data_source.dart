import 'dart:convert';

import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:logging/logging.dart';
import 'package:opennutritracker/core/domain/entity/saved_meal_entity.dart';
import 'package:opennutritracker/core/utils/hive_db_provider.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';

/// Meals saved with a name, one JSON string each, by id.
class SavedMealDataSource {
  final _log = Logger('SavedMealDataSource');
  final HiveDBProvider _db;

  SavedMealDataSource(this._db);

  Box<String> get _box => _db.savedMealBox;

  Future<void> save(SavedMealEntity meal) =>
      _box.put(meal.id, jsonEncode(meal.toJson()));

  List<SavedMealEntity> getAll() => [
    for (final id in _box.keys) ?getById(id as String),
  ];

  SavedMealEntity? getById(String id) {
    final raw = _box.get(id);
    if (raw == null) return null;
    try {
      return SavedMealEntity.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (e, st) {
      // One unreadable meal must not take the whole list with it.
      _log.severe('Could not read saved meal $id', e, st);
      return null;
    }
  }

  Future<void> delete(String id) => _box.delete(id);

  /// Puts [to] where the user's own food [fromKey] is in a meal, when an edit
  /// gave it another barcode and with that another key.
  Future<void> moveFood(String fromKey, MealEntity to) async {
    bool isIt(SavedMealItem item) =>
        item.meal.source == MealSourceEntity.custom &&
        (item.meal.code ?? item.meal.name) == fromKey;
    for (final meal in getAll()) {
      if (!meal.items.any(isIt)) continue;
      await save(
        meal.copyWith(
          items: [
            for (final item in meal.items)
              isIt(item) ? item.withFood(to) : item,
          ],
        ),
      );
    }
  }

  Stream<void> watch() => _box.watch().map((_) {});
}
