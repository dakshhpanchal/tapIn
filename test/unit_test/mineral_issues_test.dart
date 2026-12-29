import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/core/domain/entity/intake_type_entity.dart';
import 'package:opennutritracker/core/domain/entity/recipe_ingredient_entity.dart';
import 'package:opennutritracker/core/utils/calc/mineral_check.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_nutriments_entity.dart';

MealEntity _meal(
  String code,
  String name,
  double sodium, {
  MealSourceEntity source = MealSourceEntity.off,
}) => MealEntity(
  code: code,
  name: name,
  brands: null,
  url: null,
  thumbnailImageUrl: null,
  mainImageUrl: null,
  mealQuantity: null,
  mealUnit: 'g',
  servingQuantity: null,
  servingUnit: null,
  servingSize: null,
  nutriments: MealNutrimentsEntity(
    energyKcal100: 100,
    carbohydrates100: 10,
    fat100: 1,
    proteins100: 1,
    sugars100: null,
    saturatedFat100: null,
    fiber100: null,
    sodium100: sodium,
  ),
  source: source,
);

IntakeEntity _intake(
  MealEntity meal, {
  List<RecipeIngredientEntity>? ingredients,
}) => IntakeEntity(
  id: meal.name!,
  unit: 'g',
  amount: 100,
  type: IntakeTypeEntity.breakfast,
  meal: meal,
  dateTime: DateTime(2026, 12, 1),
  ingredients: ingredients,
);

final _oats = _meal('8904320006433', '', 5050);
final _oil = _meal('oil', 'Sunflower oil', 0, source: MealSourceEntity.fdc);

void main() {
  test('a plain food is the food to correct, once', () {
    final kissan = _meal('8901030953217', 'Kissan', 728000);
    final issues = mineralIssues([
      _intake(kissan),
      _intake(kissan),
      _intake(_meal('rice', 'Rice', 5)),
    ]);
    expect(issues.single.target.code, '8901030953217');
    expect(issues.single.shownName, 'Kissan');
  });

  test('a recipe points at the ingredient the value comes from', () {
    final recipe = _meal(
      'r1',
      'Oats Cheele',
      5000,
      source: MealSourceEntity.recipe,
    );
    final issues = mineralIssues(
      [_intake(recipe)],
      recipeIngredients: (id) => id == 'r1' ? [_oats, _oil] : [],
    );
    expect(issues.single.target.code, '8904320006433');
    expect(issues.single.shownName, 'Oats Cheele');
    expect(issues.single.fixable, isTrue);
  });

  test("an entry's own ingredients come before the recipe's", () {
    final recipe = _meal(
      'r1',
      'Oats Cheele',
      5000,
      source: MealSourceEntity.recipe,
    );
    final issues = mineralIssues(
      [
        _intake(
          recipe,
          ingredients: [
            RecipeIngredientEntity(
              snapshotMeal: _oats,
              amount: 100,
              unit: 'g',
              convertedAmountG: 100,
            ),
          ],
        ),
      ],
      recipeIngredients: (_) => [_oil],
    );
    expect(issues.single.target.code, '8904320006433');
  });

  test('a recipe with no flagged ingredient is shown without a fix', () {
    final recipe = _meal('r2', 'Soup', 5000, source: MealSourceEntity.recipe);
    final issue = mineralIssues(
      [_intake(recipe)],
      recipeIngredients: (_) => [_oil],
    ).single;
    expect(issue.target.code, 'r2');
    expect(issue.fixable, isFalse);
  });
}
