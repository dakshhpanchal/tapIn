import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/domain/entity/saved_meal_entity.dart';
import 'package:opennutritracker/core/presentation/widgets/food_card.dart';
import 'package:opennutritracker/core/presentation/widgets/share_qr_dialog.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/core/utils/navigation_options.dart';
import 'package:opennutritracker/features/recipes/domain/my_foods.dart';
import 'package:opennutritracker/features/recipes/domain/saved_meals.dart';
import 'package:opennutritracker/features/recipes/presentation/food_actions.dart';

import '../helpers/test_l10n.dart';
import 'app_harness.dart';

/// The steps the food flows share.
extension FoodSteps on AppHarness {
  /// Types a food in on the New Food form.
  Future<void> makeFood(String name, String kcal) async {
    await tapId('my-foods-new');
    await type(field(l10nEn.mealNameLabel), name);
    await type(field('Energy (kcal)'), kcal);
    await tapText(l10nEn.buttonSaveLabel);
  }

  Future<void> pick(String food, String amount) async {
    await tap(find.textContaining(food));
    await type(field(l10nEn.recipeIngredientAmountLabel), amount);
    await tap(find.byType(FilledButton));
  }

  Future<void> makeRecipe(String name, Map<String, String> foods) async {
    await tapId('my-foods-new');
    await tapText(l10nEn.foodModeIngredientsLabel);
    await type(field('Recipe Name'), name);
    for (final MapEntry(key: food, value: amount) in foods.entries) {
      await tapText(l10nEn.recipeAddIngredientLabel);
      await pick(food, amount);
    }
    await tapText(l10nEn.buttonSaveLabel);
  }

  Future<void> makeMeal(String name, Map<String, String> foods) async {
    await tapId('my-foods-new');
    await tapText(l10nEn.foodModeMealLabel);
    await type(field(l10nEn.savedMealNameLabel), name);
    for (final MapEntry(key: food, value: amount) in foods.entries) {
      await tapId('saved-meal-add-food');
      await pick(food, amount);
    }
    await tapText(l10nEn.buttonSaveLabel);
  }

  /// My Foods with one of each: a food, a recipe and a meal.
  Future<void> openWithOneOfEach() async {
    await open(NavigationOptions.recipesRoute);
    await makeFood('Toast', '150');
    await makeRecipe('Stack', {'Toast': '2'});
    await makeMeal('Morning Set', {'Toast': '1', 'Stack': '100'});
  }

  Finder row(String name) => find.ancestor(
    of: find.text(name),
    matching: find.byType(FoodCard),
  );

  List<String> rows() => [
    for (final e in find.byType(FoodCard).hitTestable().evaluate())
      (e.widget as FoodCard).name,
  ];

  Future<void> inRow(String name, String id) => tap(
    find.descendant(of: row(name), matching: byId(id)),
  );

  /// Opens the ⋮ menu of [name] and returns what it offers.
  Future<List<String>> menuOf(String name) async {
    await inRow(name, 'food-menu');
    return [
      for (final e in find.byType(PopupMenuItem<FoodAction>).evaluate())
        (e.widget as PopupMenuItem<FoodAction>).value!.name,
    ];
  }

  Future<List<MyFoodItem>> myFoods() async =>
      (await tester.runAsync(() => locator<MyFoods>().load()))!;

  Future<List<SavedMealEntity>> savedMeals() async =>
      locator<SavedMeals>().getAll();

  /// What the Share action of [name] puts in its QR code.
  Future<String> codeOf(String name) async {
    await menuOf(name);
    await tapId('food-action-share');
    final code = tester
        .widget<ShareQrDialog>(find.byType(ShareQrDialog))
        .code;
    await back();
    return code;
  }

  Future<void> delete(String name) async {
    await menuOf(name);
    await tapId('food-action-delete');
    await tap(find.widgetWithText(FilledButton, l10nEn.dialogDeleteLabel));
  }
}
