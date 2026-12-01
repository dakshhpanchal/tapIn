import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:opennutritracker/core/data/data_source/intake_data_source.dart';
import 'package:opennutritracker/core/data/dbo/intake_dbo.dart';
import 'package:opennutritracker/core/data/dbo/intake_type_dbo.dart';
import 'package:opennutritracker/core/data/dbo/meal_dbo.dart';
import 'package:opennutritracker/core/data/repository/intake_repository.dart';
import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/core/domain/entity/intake_type_entity.dart';
import 'package:opennutritracker/core/domain/entity/recipe_entity.dart';
import 'package:opennutritracker/core/domain/entity/recipe_ingredient_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_nutriments_entity.dart';
import 'package:opennutritracker/features/recipes/domain/entity/entry_ingredients.dart';

import '../../helpers/fake_hive_db_provider.dart';
import '../../helpers/hive_test_setup.dart';

MealEntity _food(String name, double kcal) => MealEntity(
  code: name,
  name: name,
  url: null,
  mealQuantity: '100',
  mealUnit: 'g',
  servingQuantity: null,
  servingUnit: 'g',
  servingSize: null,
  nutriments: MealNutrimentsEntity(
    energyKcal100: kcal,
    carbohydrates100: 10,
    fat100: 1,
    proteins100: 5,
    sugars100: null,
    saturatedFat100: null,
    fiber100: null,
  ),
  source: MealSourceEntity.fdc,
);

RecipeIngredientEntity _ing(String name, double kcal, double grams) =>
    RecipeIngredientEntity(
      snapshotMeal: _food(name, kcal),
      amount: grams,
      unit: 'g',
      convertedAmountG: grams,
    );

/// 200 g rice + 200 g dal cooked down to 320 g, 2 servings: 600 kcal in all.
RecipeEntity _recipe() => RecipeEntity(
  id: 'r1',
  name: 'Dal rice',
  description: null,
  ingredients: [_ing('rice', 200, 200), _ing('dal', 100, 200)],
  totalWeightG: 320,
  aggregatedNutrimentsPer100: const MealNutrimentsEntity(
    energyKcal100: 600 / 3.2,
    carbohydrates100: 40 / 3.2,
    fat100: 4 / 3.2,
    proteins100: 20 / 3.2,
    sugars100: null,
    saturatedFat100: null,
    fiber100: null,
  ),
  createdAt: DateTime(2026, 11),
  updatedAt: DateTime(2026, 11),
  servingsCount: 2,
  imagePath: 'recipe_images/r1.webp',
);

IntakeEntity _oneServing() => IntakeEntity(
  id: 'i1',
  unit: 'serving',
  amount: 160,
  type: IntakeTypeEntity.lunch,
  meal: _recipe().toMealEntity(),
  dateTime: DateTime(2026, 12, 1, 13),
);

void main() {
  late IntakeRepository repo;
  late Box<IntakeDBO> box;

  setUp(() async {
    Hive.init('.');
    registerHiveAdaptersOnce();
    box = await Hive.openBox<IntakeDBO>('entry_ingredients_test');
    repo = IntakeRepository(
      IntakeDataSource(FakeHiveDBProvider(intakeBox: box)),
    );
  });
  tearDown(() async => Hive.deleteFromDisk());

  test('ingredients are scaled to what was eaten', () {
    final entry = EntryIngredients.of(_oneServing(), _recipe())!;
    expect(entry.ingredients.map((i) => i.amount), [100, 100]);
    expect(entry.amountOf(entry.ingredients), closeTo(160, 1e-9));
    expect(entry.recipeChangedSince, isFalse);
    expect(_oneServing().totalKcal, closeTo(300, 1e-9));
  });

  test(
    'an edit changes one entry, survives a restart and edits again',
    () async {
      final recipe = _recipe();
      await repo.addIntake(_oneServing());
      final entry = EntryIngredients.of(_oneServing(), recipe)!;
      // 50 g more rice: 100 kcal more.
      await repo.updateIntake(
        'i1',
        entry.fieldsFor([_ing('rice', 200, 150), entry.ingredients[1]]),
      );
      await box.close();
      box = await Hive.openBox<IntakeDBO>('entry_ingredients_test');
      final saved = IntakeEntity.fromIntakeDBO(box.values.single);

      expect(saved.totalKcal, closeTo(400, 1e-6));
      expect(saved.amount / saved.meal.servingQuantity!, closeTo(1, 1e-9));
      expect(saved.meal.code, 'r1');
      expect(saved.meal.localImagePath, 'recipe_images/r1.webp');
      expect(recipe, _recipe(), reason: 'the recipe itself is untouched');

      // Halving the amount afterwards halves the ingredients on the next edit,
      // even once the recipe has been deleted.
      final half = IntakeEntity(
        id: saved.id,
        unit: saved.unit,
        amount: saved.amount / 2,
        type: saved.type,
        meal: saved.meal,
        dateTime: saved.dateTime,
        ingredients: saved.ingredients,
      );
      final again = EntryIngredients.of(half, null)!;
      expect(again.ingredients.map((i) => i.amount), [75, 50]);
      expect(half.totalKcal, closeTo(200, 1e-6));
    },
  );

  test('is not offered without ingredients to edit', () {
    expect(EntryIngredients.of(_oneServing(), null), isNull);
    final food = IntakeEntity(
      id: 'i2',
      unit: 'g',
      amount: 100,
      type: IntakeTypeEntity.lunch,
      meal: _food('apple', 52),
      dateTime: DateTime(2026, 12),
    );
    expect(EntryIngredients.of(food, null), isNull);
  });

  test('says so when the recipe was edited after logging', () {
    final edited = _recipe().copyWith(updatedAt: DateTime(2026, 12, 2));
    expect(
      EntryIngredients.of(_oneServing(), edited)!.recipeChangedSince,
      isTrue,
    );
  });

  test('backups keep the ingredients, and older backups still load', () {
    final entry = EntryIngredients.of(_oneServing(), _recipe())!;
    final dbo = IntakeDBO(
      id: 'i1',
      unit: 'g',
      amount: 160,
      type: IntakeTypeDBO.lunch,
      meal: MealDBO.fromMealEntity(_oneServing().meal),
      dateTime: DateTime(2026, 12),
      ingredients: [for (final i in entry.ingredients) i.toDBO()],
    );
    final json = jsonDecode(jsonEncode(dbo)) as Map<String, dynamic>;
    expect(IntakeDBO.fromJson(json).ingredients, hasLength(2));
    json.remove('ingredients');
    expect(IntakeDBO.fromJson(json).ingredients, isNull);
  });
  test('entries stored before ingredients existed still open', () async {
    // The version before wrote the same record without field 6.
    Hive.registerAdapter(_OldIntakeAdapter(), override: true);
    final old = await Hive.openBox<IntakeDBO>('old_intakes');
    await old.add(IntakeDBO.fromIntakeEntity(_oneServing()));
    await old.close();
    Hive.registerAdapter(IntakeDBOAdapter(), override: true);
    final now = await Hive.openBox<IntakeDBO>('old_intakes');
    expect(now.values.single.amount, 160);
    expect(now.values.single.ingredients, isNull);
  });
}

class _OldIntakeAdapter extends IntakeDBOAdapter {
  @override
  void write(BinaryWriter writer, IntakeDBO obj) => writer
    ..writeByte(6)
    ..writeByte(0)
    ..write(obj.id)
    ..writeByte(1)
    ..write(obj.unit)
    ..writeByte(2)
    ..write(obj.amount)
    ..writeByte(3)
    ..write(obj.type)
    ..writeByte(4)
    ..write(obj.meal)
    ..writeByte(5)
    ..write(obj.dateTime);
}
