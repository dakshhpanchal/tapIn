import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:opennutritracker/core/data/dbo/favourite_meal_dbo.dart';
import 'package:opennutritracker/core/data/dbo/intake_dbo.dart';
import 'package:opennutritracker/core/data/dbo/intake_type_dbo.dart';
import 'package:opennutritracker/core/data/dbo/meal_dbo.dart';
import 'package:opennutritracker/core/data/dbo/meal_nutriments_dbo.dart';
import 'package:opennutritracker/core/data/dbo/recipe_dbo.dart';
import 'package:opennutritracker/core/data/dbo/recipe_ingredient_dbo.dart';
import 'package:opennutritracker/core/utils/calc/mineral_check.dart';
import 'package:opennutritracker/core/utils/food_nutrient_fix.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_nutriments_entity.dart';

import '../helpers/hive_test_setup.dart';

MealNutrimentsDBO _n({double? sodium, double kcal = 398}) => MealNutrimentsDBO(
  energyKcal100: kcal,
  carbohydrates100: 65,
  fat100: 7.4,
  proteins100: 17.8,
  sugars100: 1,
  saturatedFat100: 1.4,
  fiber100: 14.1,
  sodium100: sodium,
  iron100: 2.91,
);

MealDBO _meal(
  String code,
  MealSourceDBO source, {
  double? sodium,
  double kcal = 398,
  String name = 'Rolled Oats',
}) => MealDBO(
  code: code,
  name: name,
  brands: null,
  thumbnailImageUrl: null,
  mainImageUrl: null,
  url: null,
  mealQuantity: '100',
  mealUnit: 'g',
  servingQuantity: 35,
  servingUnit: 'g',
  servingSize: '35 g',
  source: source,
  nutriments: _n(sodium: sodium, kcal: kcal),
  dataVersion: MealDBO.currentDataVersion,
);

IntakeDBO _intake(String id, MealDBO meal, {double amount = 100}) => IntakeDBO(
  id: id,
  unit: 'g',
  amount: amount,
  type: IntakeTypeDBO.breakfast,
  meal: meal,
  dateTime: DateTime(2026, 11, 20, 8),
);

const _oats = '8904320006433';
const _recipeId = 'oats-cheele';

void main() {
  late Box<IntakeDBO> intakes;
  late Box<RecipeDBO> recipes;
  late Box<MealDBO> custom;
  late Box<MealDBO> cache;
  late Box<FavouriteMealDBO> favourites;

  setUpAll(() {
    Hive.init('.');
    registerHiveAdaptersOnce();
  });

  setUp(() async {
    final tag = DateTime.now().microsecondsSinceEpoch;
    intakes = await Hive.openBox<IntakeDBO>('fix_intake_$tag');
    recipes = await Hive.openBox<RecipeDBO>('fix_recipe_$tag');
    custom = await Hive.openBox<MealDBO>('fix_custom_$tag');
    cache = await Hive.openBox<MealDBO>('fix_cache_$tag');
    favourites = await Hive.openBox<FavouriteMealDBO>('fix_fav_$tag');
  });

  tearDown(() async {
    for (final b in [intakes, recipes, custom, cache, favourites]) {
      await b.deleteFromDisk();
    }
  });

  test(
    'a label in mg read as g is corrected everywhere it is stored',
    () async {
      // The oats label says 5.05 mg sodium; the database had 5.05 g.
      final bad = _meal(_oats, MealSourceDBO.off, sodium: 5050);
      final oil = _meal('oil', MealSourceDBO.fdc, sodium: 0, kcal: 884);
      final recipe = RecipeDBO(
        id: _recipeId,
        name: 'Oats Cheele',
        description: null,
        ingredients: [
          RecipeIngredientDBO(
            snapshotMeal: bad,
            amount: 100,
            unit: 'g',
            convertedAmountG: 100,
          ),
          RecipeIngredientDBO(
            snapshotMeal: oil,
            amount: 1,
            unit: 'g',
            convertedAmountG: 1,
          ),
        ],
        totalWeightG: 100,
        aggregatedNutrimentsPer100: _n(sodium: 5050),
        createdAt: DateTime(2026, 11, 1),
        updatedAt: DateTime(2026, 11, 1),
        servingsCount: 1,
        tags: null,
        imagePath: null,
      );
      await recipes.put(_recipeId, recipe);
      final logged = _meal(
        _recipeId,
        MealSourceDBO.recipe,
        sodium: 5050,
        name: 'Oats Cheele',
      );
      // Logged when the recipe weighed twice as much.
      final older = _meal(
        _recipeId,
        MealSourceDBO.recipe,
        sodium: 2525,
        name: 'Oats',
      );
      await intakes.putAll({
        'direct': _intake('direct', bad, amount: 40),
        'recipe': _intake('recipe', logged),
        'older': _intake('older', older, amount: 200),
        'other': _intake(
          'other',
          _meal('rice', MealSourceDBO.fdc, sodium: 245, name: 'Rice'),
        ),
      });
      await cache.put(_oats, bad);
      await favourites.put(
        'off:$_oats',
        FavouriteMealDBO(meal: bad, addedAt: DateTime(2026, 11, 2)),
      );

      final changed =
          await const FoodNutrientFix(
            code: _oats,
            key: 'sodium100',
            value: 5.05,
          ).apply(
            intakes: intakes,
            recipes: recipes,
            customMeals: custom,
            cachedProducts: cache,
            favourites: favourites,
          );

      expect(changed, 6); // recipe, 3 entries, cache, favourite
      expect(intakes.get('direct')!.meal.nutriments.sodium100, 5.05);
      expect(
        intakes.get('recipe')!.meal.nutriments.sodium100,
        closeTo(5.05, 0.01),
      );
      expect(
        intakes.get('older')!.meal.nutriments.sodium100,
        closeTo(2.525, 0.01),
      );
      // Everything else on the entries is as it was.
      expect(intakes.get('direct')!.amount, 40);
      expect(intakes.get('recipe')!.meal.nutriments.energyKcal100, 398);
      expect(intakes.get('other')!.meal.nutriments.sodium100, 245);
      final fixedRecipe = recipes.get(_recipeId)!;
      expect(
        fixedRecipe.ingredients.first.snapshotMeal.nutriments.sodium100,
        5.05,
      );
      expect(
        fixedRecipe.aggregatedNutrimentsPer100.sodium100,
        closeTo(5.05, 0.01),
      );
      expect(cache.get(_oats)!.nutriments.sodium100, 5.05);
      expect(favourites.get('off:$_oats')!.meal.nutriments.sodium100, 5.05);
      expect(favourites.get('off:$_oats')!.addedAt, DateTime(2026, 11, 2));
      expect(intakes.get('direct')!.meal.nutriments.iron100, 2.91);

      // Running it again changes nothing.
      expect(
        await const FoodNutrientFix(
          code: _oats,
          key: 'sodium100',
          value: 5.05,
        ).apply(
          intakes: intakes,
          recipes: recipes,
          customMeals: custom,
          cachedProducts: cache,
          favourites: favourites,
        ),
        0,
      );
    },
  );

  group('unusualMinerals', () {
    MealNutrimentsEntity n({double? sodium, double? iron}) =>
        MealNutrimentsEntity(
          energyKcal100: 100,
          carbohydrates100: 10,
          fat100: 1,
          proteins100: 1,
          sugars100: null,
          saturatedFat100: null,
          fiber100: null,
          sodium100: sodium,
          iron100: iron,
        );

    test('flags labels a thousand times too high, not salty foods', () {
      expect(unusualMinerals(n(sodium: 728000)).single.name, 'Sodium');
      expect(unusualMinerals(n(sodium: 5050)).single.value, 5050);
      // Ketchup, pickle, cheese: high but real.
      expect(unusualMinerals(n(sodium: 726)), isEmpty);
      expect(unusualMinerals(n(sodium: 2900)), isEmpty);
      expect(unusualMinerals(n(iron: 2910)).single.key, 'iron100');
      expect(unusualMinerals(n()), isEmpty);
    });
  });
}
