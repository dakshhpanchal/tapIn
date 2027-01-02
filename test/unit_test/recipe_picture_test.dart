import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/domain/entity/recipe_entity.dart';
import 'package:opennutritracker/core/domain/entity/recipe_ingredient_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_nutriments_entity.dart';

RecipeIngredientEntity _of({String? photo, String? url}) =>
    RecipeIngredientEntity(
      snapshotMeal: MealEntity(
        code: 'x',
        name: 'x',
        url: null,
        mealQuantity: '100',
        mealUnit: 'g',
        servingQuantity: null,
        servingUnit: null,
        servingSize: null,
        nutriments: MealNutrimentsEntity.empty(),
        source: MealSourceEntity.custom,
        localImagePath: photo,
        thumbnailImageUrl: url,
      ),
      amount: 10,
      unit: 'g',
      convertedAmountG: 10,
    );

MealEntity _meal(List<RecipeIngredientEntity> ingredients, {String? photo}) =>
    RecipeEntity(
      id: 'r',
      name: 'Bowl',
      description: null,
      ingredients: ingredients,
      totalWeightG: 10,
      aggregatedNutrimentsPer100: MealNutrimentsEntity.empty(),
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
      servingsCount: null,
      imagePath: photo,
    ).toMealEntity();

/// What a recipe shows in every list.
void main() {
  test('its own photo comes first', () {
    final meal = _meal([_of(photo: 'meal_images/a.webp')], photo: 'own.webp');
    expect(meal.localImagePath, 'own.webp');
  });

  test('without one, the first ingredient that has a picture', () {
    final photo = _meal([_of(), _of(photo: 'a.webp'), _of(url: 'https://b')]);
    expect((photo.localImagePath, photo.mainImageUrl), ('a.webp', null));
    final url = _meal([_of(), _of(url: 'https://b'), _of(photo: 'a.webp')]);
    expect((url.localImagePath, url.thumbnailImageUrl), (null, 'https://b'));
  });

  test('none at all', () {
    final meal = _meal([_of()]);
    expect((meal.localImagePath, meal.thumbnailImageUrl), (null, null));
  });
}
