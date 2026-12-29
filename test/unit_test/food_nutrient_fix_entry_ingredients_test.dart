import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:opennutritracker/core/data/dbo/intake_dbo.dart';
import 'package:opennutritracker/core/data/dbo/intake_type_dbo.dart';
import 'package:opennutritracker/core/data/dbo/meal_dbo.dart';
import 'package:opennutritracker/core/data/dbo/meal_nutriments_dbo.dart';
import 'package:opennutritracker/core/data/dbo/recipe_dbo.dart';
import 'package:opennutritracker/core/data/dbo/recipe_ingredient_dbo.dart';
import 'package:opennutritracker/core/utils/food_nutrient_fix.dart';

import '../helpers/hive_test_setup.dart';

MealDBO _meal(String code, MealSourceDBO source, double sodium) => MealDBO(
  code: code,
  name: code,
  brands: null,
  thumbnailImageUrl: null,
  mainImageUrl: null,
  url: null,
  mealQuantity: null,
  mealUnit: 'g',
  servingQuantity: null,
  servingUnit: null,
  servingSize: null,
  source: source,
  nutriments: MealNutrimentsDBO(
    energyKcal100: 398,
    carbohydrates100: 65,
    fat100: 7,
    proteins100: 17,
    sugars100: 1,
    saturatedFat100: 1,
    fiber100: 10,
    sodium100: sodium,
  ),
  dataVersion: MealDBO.currentDataVersion,
);

void main() {
  setUpAll(() {
    Hive.init('.');
    registerHiveAdaptersOnce();
  });

  test("an entry with its own ingredients has them fixed too", () async {
    final tag = DateTime.now().microsecondsSinceEpoch;
    final intakes = await Hive.openBox<IntakeDBO>('fixown_i_$tag');
    final recipes = await Hive.openBox<RecipeDBO>('fixown_r_$tag');
    final custom = await Hive.openBox<MealDBO>('fixown_c_$tag');
    addTearDown(() async {
      await intakes.deleteFromDisk();
      await recipes.deleteFromDisk();
      await custom.deleteFromDisk();
    });
    final oats = _meal('oats', MealSourceDBO.off, 5050);
    await intakes.put(
      'e',
      IntakeDBO(
        id: 'e',
        unit: 'g',
        amount: 100,
        type: IntakeTypeDBO.breakfast,
        meal: _meal('gone-recipe', MealSourceDBO.recipe, 5050),
        dateTime: DateTime(2026, 12, 1),
        ingredients: [
          RecipeIngredientDBO(
            snapshotMeal: oats,
            amount: 100,
            unit: 'g',
            convertedAmountG: 100,
          ),
        ],
      ),
    );
    await const FoodNutrientFix(
      code: 'oats',
      key: 'sodium100',
      value: 5.05,
    ).apply(intakes: intakes, recipes: recipes, customMeals: custom);
    final e = intakes.get('e')!;
    expect(e.ingredients!.single.snapshotMeal.nutriments.sodium100, 5.05);
    expect(e.meal.nutriments.sodium100, closeTo(5.05, 0.01));
    expect(e.meal.nutriments.energyKcal100, 398);
  });
}
