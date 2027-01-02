import 'dart:async';

import 'package:opennutritracker/core/data/data_source/config_data_source.dart';
import 'package:opennutritracker/core/data/data_source/custom_meal_data_source.dart';
import 'package:opennutritracker/core/data/data_source/saved_meal_data_source.dart';
import 'package:opennutritracker/core/data/repository/recipe_repository.dart';
import 'package:opennutritracker/core/domain/entity/saved_meal_entity.dart';
import 'package:opennutritracker/core/utils/id_generator.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:stream_transform/stream_transform.dart';

/// Meals the user saved with a name.
class SavedMeals {
  final SavedMealDataSource _dataSource;
  final CustomMealDataSource _customMeals;
  final RecipeRepository _recipes;
  final ConfigDataSource _config;
  final _starred = StreamController<void>.broadcast();

  SavedMeals(this._dataSource, this._customMeals, this._recipes, this._config);

  /// With each food as it is now: an edit to one of the user's own foods or
  /// recipes counts for the meals it is in.
  List<SavedMealEntity> getAll() =>
      _dataSource.getAll().map(_withCurrentFoods).toList();

  SavedMealEntity? getById(String id) {
    final meal = _dataSource.getById(id);
    return meal == null ? null : _withCurrentFoods(meal);
  }

  /// Keeps [items] as a new meal called [name].
  Future<SavedMealEntity> create(String name, List<SavedMealItem> items) async {
    final now = DateTime.now();
    final meal = SavedMealEntity(
      id: IdGenerator.getUniqueID(),
      name: name.trim(),
      items: items,
      createdAt: now,
      updatedAt: now,
    );
    await _dataSource.save(meal);
    return meal;
  }

  Future<void> update(SavedMealEntity meal) =>
      _dataSource.save(meal.copyWith(updatedAt: DateTime.now()));

  Future<void> delete(String id) async {
    await _dataSource.delete(id);
    if (isFavourite(id)) await toggleFavourite(id);
  }

  /// Notes that it was added to the Diary, for the sort orders.
  Future<void> markLogged(String id) async {
    final meal = _dataSource.getById(id);
    if (meal == null) return;
    await _dataSource.save(
      meal.copyWith(
        lastLoggedAt: DateTime.now(),
        timesLogged: meal.timesLogged + 1,
      ),
    );
  }

  List<String> get _favourites =>
      _config.getConfigNow().favouriteSavedMeals ?? const [];

  bool isFavourite(String id) => _favourites.contains(id);

  List<SavedMealEntity> getFavourites() {
    final ids = _favourites.toSet();
    return getAll().where((m) => ids.contains(m.id)).toList();
  }

  Future<void> toggleFavourite(String id) async {
    final ids = [..._favourites];
    if (!ids.remove(id)) ids.add(id);
    await _config.setConfigFavouriteSavedMeals(ids);
    _starred.add(null);
  }

  /// Fires when a saved meal or its star, or a food or recipe that may be in
  /// one, changed.
  Stream<void> watch() => _dataSource
      .watch()
      .merge(_customMeals.watch())
      .merge(_recipes.watch())
      .merge(_starred.stream);

  SavedMealEntity _withCurrentFoods(SavedMealEntity meal) =>
      meal.copyWith(items: meal.items.map(_withCurrentFood).toList());

  SavedMealItem _withCurrentFood(SavedMealItem item) {
    // Its own ingredients were changed for that entry: not the recipe's food.
    if (item.ingredients != null) return item;
    final key = item.meal.code ?? item.meal.name;
    if (key == null) return item;
    final MealEntity? now;
    switch (item.meal.source) {
      case MealSourceEntity.recipe:
        now = _recipes.getRecipeById(key)?.toMealEntity();
      case MealSourceEntity.custom || MealSourceEntity.off:
        final own = _customMeals.getCustomMeal(key);
        now = own == null ? null : MealEntity.fromMealDBO(own);
      case MealSourceEntity.fdc || MealSourceEntity.unknown:
        now = null;
    }
    return now == null ? item : item.withFood(now);
  }
}
