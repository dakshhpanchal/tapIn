import 'dart:convert';

import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:opennutritracker/core/data/dbo/favourite_meal_dbo.dart';
import 'package:opennutritracker/core/data/dbo/intake_dbo.dart';
import 'package:opennutritracker/core/data/dbo/meal_dbo.dart';
import 'package:opennutritracker/core/data/dbo/recipe_dbo.dart';
import 'package:opennutritracker/core/data/dbo/recipe_ingredient_dbo.dart';
import 'package:opennutritracker/core/domain/entity/recipe_ingredient_entity.dart';
import 'package:opennutritracker/core/domain/usecase/compute_recipe_nutrition_usecase.dart';
import 'package:opennutritracker/core/data/dbo/meal_nutriments_dbo.dart';

/// Corrects one nutrient of one food everywhere it is stored: the logged
/// entries, the saved product (cache and own foods), favourites and recipes
/// that use it, and the entries logged from those recipes.
///
/// [key] is a `MealNutrimentsDBO` JSON field ("sodium100"); [value] is in app
/// units per 100 g/ml (mg for minerals).
class FoodNutrientFix {
  final String code;
  final String key;
  final double value;

  const FoodNutrientFix({
    required this.code,
    required this.key,
    required this.value,
  });

  static final _compute = ComputeRecipeNutritionUseCase();

  /// [dbo] as plain JSON maps all the way down (`toJson` leaves nested
  /// objects as they are).
  static Map<String, dynamic> _plain(Object dbo) =>
      jsonDecode(jsonEncode(dbo)) as Map<String, dynamic>;

  /// [meal] with the nutrient set, or null when it is another food or already
  /// right.
  MealDBO? fixMeal(MealDBO meal) {
    if (meal.code != code) return null;
    final json = _plain(meal);
    final n = json['nutriments'] as Map<String, dynamic>;
    if (n[key] == value) return null;
    n[key] = value;
    json['nutriments'] = n;
    return MealDBO.fromJson(json);
  }

  /// The recipe with the food's snapshots fixed and the totals worked out
  /// again; null when the recipe does not use it.
  RecipeDBO? fixRecipe(RecipeDBO recipe) {
    var changed = false;
    final ingredients = [
      for (final i in recipe.ingredients)
        if (fixMeal(i.snapshotMeal) case final fixed?)
          (() {
            changed = true;
            return RecipeIngredientDBO(
              snapshotMeal: fixed,
              amount: i.amount,
              unit: i.unit,
              convertedAmountG: i.convertedAmountG,
            );
          })()
        else
          i,
    ];
    if (!changed) return null;
    final aggregate = _compute.compute(
      ingredients.map(RecipeIngredientEntity.fromDBO).toList(),
      totalWeightOverride: recipe.totalWeightG,
    );
    return RecipeDBO(
      id: recipe.id,
      name: recipe.name,
      description: recipe.description,
      ingredients: ingredients,
      totalWeightG: recipe.totalWeightG,
      aggregatedNutrimentsPer100: MealNutrimentsDBO.fromProductNutrimentsEntity(
        aggregate.perHundredG,
      ),
      createdAt: recipe.createdAt,
      updatedAt: recipe.updatedAt,
      servingsCount: recipe.servingsCount,
      tags: recipe.tags,
      imagePath: recipe.imagePath,
    );
  }

  static double? _nutrient(MealNutrimentsDBO n, String key) =>
      (_plain(n)[key] as num?)?.toDouble();

  /// How a recipe's value of the nutrient changes, as a factor, when the food
  /// is fixed: [before] and [after] are the recipe's totals per 100 g. Entries
  /// logged from the recipe (perhaps when it weighed something else) are
  /// scaled by it rather than rebuilt, so the rest of what was logged stays.
  static double? recipeFactor(RecipeDBO before, RecipeDBO after, String key) {
    final b = _nutrient(before.aggregatedNutrimentsPer100, key);
    final a = _nutrient(after.aggregatedNutrimentsPer100, key);
    if (b == null || a == null || b <= 0) return null;
    return a / b;
  }

  IntakeDBO _withMeal(
    IntakeDBO i,
    MealDBO meal, [
    List<RecipeIngredientDBO>? ingredients,
  ]) => IntakeDBO(
    id: i.id,
    unit: i.unit,
    amount: i.amount,
    type: i.type,
    meal: meal,
    dateTime: i.dateTime,
    ingredients: ingredients ?? i.ingredients,
  );

  /// An entry's own ingredients with the food fixed; null when none changed.
  List<RecipeIngredientDBO>? _fixIngredients(List<RecipeIngredientDBO>? list) {
    if (list == null) return null;
    var changed = false;
    final out = [
      for (final i in list)
        if (fixMeal(i.snapshotMeal) case final fixed?)
          (() {
            changed = true;
            return RecipeIngredientDBO(
              snapshotMeal: fixed,
              amount: i.amount,
              unit: i.unit,
              convertedAmountG: i.convertedAmountG,
            );
          })()
        else
          i,
    ];
    return changed ? out : null;
  }

  MealDBO _scaled(MealDBO meal, double factor) {
    final json = _plain(meal);
    final n = json['nutriments'] as Map<String, dynamic>;
    final old = (n[key] as num?)?.toDouble();
    if (old == null) return meal;
    n[key] = old * factor;
    json['nutriments'] = n;
    return MealDBO.fromJson(json);
  }

  /// Applies the fix to every box; returns how many rows changed.
  Future<int> apply({
    required Box<IntakeDBO> intakes,
    required Box<RecipeDBO> recipes,
    required Box<MealDBO> customMeals,
    Box<MealDBO>? cachedProducts,
    Box<FavouriteMealDBO>? favourites,
  }) async {
    var changed = 0;

    // Recipes first, so their entries can be scaled the same way.
    final factors = <String, double>{};
    final recipeUpdates = <dynamic, RecipeDBO>{};
    for (final MapEntry(:key, value: recipe) in recipes.toMap().entries) {
      final fixed = fixRecipe(recipe);
      if (fixed == null) continue;
      recipeUpdates[key] = fixed;
      final f = recipeFactor(recipe, fixed, this.key);
      if (f != null) factors[recipe.id] = f;
    }
    if (recipeUpdates.isNotEmpty) await recipes.putAll(recipeUpdates);
    changed += recipeUpdates.length;

    final intakeUpdates = <dynamic, IntakeDBO>{};
    for (final MapEntry(:key, value: i) in intakes.toMap().entries) {
      final fixed = fixMeal(i.meal);
      final ownIngredients = _fixIngredients(i.ingredients);
      if (fixed != null) {
        intakeUpdates[key] = _withMeal(i, fixed);
      } else if (ownIngredients != null) {
        // Changed from the recipe, so its totals are worked out from them.
        final before = _compute.compute(
          i.ingredients!.map(RecipeIngredientEntity.fromDBO).toList(),
        );
        final after = _compute.compute(
          ownIngredients.map(RecipeIngredientEntity.fromDBO).toList(),
        );
        final b = _nutrient(
          MealNutrimentsDBO.fromProductNutrimentsEntity(before.perHundredG),
          this.key,
        );
        final a = _nutrient(
          MealNutrimentsDBO.fromProductNutrimentsEntity(after.perHundredG),
          this.key,
        );
        final meal = b != null && a != null && b > 0
            ? _scaled(i.meal, a / b)
            : i.meal;
        intakeUpdates[key] = _withMeal(i, meal, ownIngredients);
      } else if (i.meal.source == MealSourceDBO.recipe &&
          factors[i.meal.code] != null) {
        intakeUpdates[key] = _withMeal(
          i,
          _scaled(i.meal, factors[i.meal.code]!),
        );
      }
    }
    if (intakeUpdates.isNotEmpty) await intakes.putAll(intakeUpdates);
    changed += intakeUpdates.length;

    for (final box in [customMeals, ?cachedProducts]) {
      final updates = <dynamic, MealDBO>{};
      for (final MapEntry(:key, :value) in box.toMap().entries) {
        final fixed = fixMeal(value);
        if (fixed != null) updates[key] = fixed;
      }
      if (updates.isNotEmpty) await box.putAll(updates);
      changed += updates.length;
    }

    if (favourites != null) {
      final updates = <dynamic, FavouriteMealDBO>{};
      for (final MapEntry(:key, :value) in favourites.toMap().entries) {
        final fixed = fixMeal(value.meal);
        if (fixed == null) continue;
        final json = _plain(value);
        json['meal'] = _plain(fixed);
        updates[key] = FavouriteMealDBO.fromJson(json);
      }
      if (updates.isNotEmpty) await favourites.putAll(updates);
      changed += updates.length;
    }
    return changed;
  }
}
