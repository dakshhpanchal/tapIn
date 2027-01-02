import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/presentation/widgets/food_card.dart';
import 'package:opennutritracker/core/utils/navigation_options.dart';
import 'package:opennutritracker/features/recipes/domain/my_foods.dart';
import 'package:opennutritracker/features/recipes/presentation/screens/import_recipe_scanner_screen.dart';

import '../helpers/test_l10n.dart';
import 'app_harness.dart';
import 'food_steps.dart';

void main() {
  testWidgets('the order and the tab are remembered', (tester) async {
    final app = await AppHarness.start(tester);
    await app.openWithOneOfEach();
    Future<void> sortBy(MyFoodsSort sort) async {
      await app.tapId('my-foods-sort');
      await app.tap(
        find.byWidgetPredicate(
          (w) => w is CheckedPopupMenuItem<MyFoodsSort> && w.value == sort,
        ),
      );
    }

    await sortBy(MyFoodsSort.nameDesc);
    expect(app.rows(), ['Toast', 'Stack', 'Morning Set']);
    await sortBy(MyFoodsSort.nameAsc);
    expect(app.rows(), ['Morning Set', 'Stack', 'Toast']);

    await app.inRow('Stack', 'meal-item-add');
    await app.tapId('pick-meal-lunch');
    await app.tap(find.byType(FilledButton));
    await app.open(NavigationOptions.recipesRoute);
    await sortBy(MyFoodsSort.mostEaten);
    expect(app.rows().first, 'Stack');
    await sortBy(MyFoodsSort.eaten);
    expect(app.rows().first, 'Stack');

    await app.tapId('my-foods-tab-recipes');
    await app.back();
    await app.open(NavigationOptions.recipesRoute);
    expect(app.rows(), ['Stack']);
    await app.tapId('my-foods-tab-all');
    expect(app.rows().first, 'Stack', reason: 'still by last eaten');
  });

  testWidgets('something new is shown, whichever tab was open', (
    tester,
  ) async {
    final app = await AppHarness.start(tester);
    await app.open(NavigationOptions.recipesRoute);
    await app.makeFood('Toast', '150');
    await app.tapId('my-foods-tab-foods');
    await app.makeMeal('Morning Set', {'Toast': '1'});
    expect(app.rows(), ['Morning Set']);
    await app.makeMeal('Evening Set', {'Toast': '2'});
    expect(app.rows(), ['Evening Set', 'Morning Set']);
    await app.makeRecipe('Stack', {'Toast': '2'});
    expect(app.rows(), ['Stack']);
  });

  testWidgets('the keyboard stays away after a food is picked', (tester) async {
    final app = await AppHarness.start(tester);
    await app.open(NavigationOptions.recipesRoute);
    await app.makeFood('Toast', '150');
    await app.tapId('my-foods-new');
    await app.tapText(l10nEn.foodModeMealLabel);
    await app.type(app.field(l10nEn.savedMealNameLabel), 'Morning Set');
    await app.tapId('saved-meal-add-food');
    await app.pick('Toast', '1');
    expect(tester.testTextInput.isVisible, isFalse);
  });

  testWidgets('a search applies to the open tab', (tester) async {
    final app = await AppHarness.start(tester);
    await app.openWithOneOfEach();
    await app.type(find.byType(TextField), 'sta');
    expect(app.rows(), ['Stack']);
    await app.tapId('my-foods-tab-foods');
    expect(app.rows(), isEmpty);
    expect(find.text(l10nEn.noResultsFound).hitTestable(), findsOneWidget);
  });

  testWidgets('several of different kinds are deleted together', (
    tester,
  ) async {
    final app = await AppHarness.start(tester);
    await app.openWithOneOfEach();
    await tester.longPress(find.text('Toast'));
    await app.settle();
    await app.tapText('Morning Set');
    await app.tapId('my-foods-delete-selected');
    await app.tap(find.widgetWithText(FilledButton, l10nEn.dialogDeleteLabel));
    expect(app.rows(), ['Stack']);
    expect(await app.savedMeals(), isEmpty);
  });

  testWidgets('an unticked food is left out, a changed amount counts once', (
    tester,
  ) async {
    final app = await AppHarness.start(tester);
    await app.openWithOneOfEach();
    await app.tapText('Morning Set');
    await app.tap(find.byType(Checkbox).first);
    await app.tapText('Stack');
    await app.type(app.field(l10nEn.recipeIngredientAmountLabel), '50');
    await app.tap(find.byType(FilledButton));
    await app.tapId('saved-meal-add');
    await app.tapId('pick-meal-dinner');
    final entry = (await app.diary()).single;
    expect((entry.meal.name, entry.amount), ('Stack', 50));
    final meal = (await app.savedMeals()).single;
    expect(meal.items.map((i) => i.amount), [100, 100]);
    expect(meal.timesLogged, 1);
  });

  testWidgets('a meal follows an edited food and outlives a deleted one', (
    tester,
  ) async {
    final app = await AppHarness.start(tester);
    await app.openWithOneOfEach();
    await app.menuOf('Toast');
    await app.tapId('food-action-edit');
    await app.type(find.widgetWithText(TextField, 'Toast'), 'Brown Toast');
    await app.type(app.field('Energy (kcal)'), '200');
    await app.tapText(l10nEn.buttonSaveLabel);
    var meal = (await app.savedMeals()).single;
    expect(meal.items.first.meal.name, 'Brown Toast');
    expect(meal.items.first.totalKcal, closeTo(200, .01));

    await app.delete('Brown Toast');
    meal = (await app.savedMeals()).single;
    expect(meal.items, hasLength(2));
    expect(meal.items.first.totalKcal, greaterThan(0));
    await app.inRow('Morning Set', 'meal-item-add');
    await app.tapId('pick-meal-lunch');
    await app.tapId('saved-meal-add');
    expect(await app.diary(), hasLength(2));
  });

  testWidgets('each kind is shared and imported without being logged', (
    tester,
  ) async {
    final app = await AppHarness.start(tester);
    await app.openWithOneOfEach();
    for (final name in ['Toast', 'Stack', 'Morning Set']) {
      final code = await app.codeOf(name);
      await app.delete(name);
      expect(app.rows(), isNot(contains(name)));
      await app.open(
        NavigationOptions.importRecipeScannerRoute,
        arguments: ImportRecipeScannerArguments(initialCode: code),
      );
      await app.tap(find.byType(FilledButton));
      expect(app.rows(), contains(name), reason: '${app.texts()}');
    }
    final meal = (await app.savedMeals()).single;
    expect(meal.totalKcal, closeTo(300, .01));
    expect(meal.items.first.unit, 'serving');
    expect(await app.diary(), isEmpty);
  });

  testWidgets('a pasted code is checked before the dialog closes', (
    tester,
  ) async {
    final app = await AppHarness.start(tester);
    await app.openWithOneOfEach();
    for (final name in ['Stack', 'Morning Set']) {
      final code = await app.codeOf(name);
      await app.delete(name);
      await app.tapId('my-foods-import');
      await app.tap(find.byIcon(Icons.keyboard_outlined));
      await app.tapId('import-meal-code-parse');
      expect(find.text(l10nEn.sharedMealInvalidCodeLabel), findsOneWidget);
      await app.type(find.byType(TextField).last, code);
      await app.tapId('import-meal-code-parse');
      await app.tap(find.byType(FilledButton));
      expect(app.rows(), contains(name), reason: '${app.texts()}');
    }
  });

  for (final width in [320.0, 360.0, 411.0]) {
    for (final scale in [1.0, 1.3, 2.0]) {
      testWidgets('rows line up at $width wide, text x$scale', (tester) async {
        final app = await AppHarness.start(
          tester,
          size: Size(width, 1400),
          textScale: scale,
          dark: width == 360,
        );
        await app.openWithOneOfEach();
        final cards = find.byType(FoodCard).evaluate().toList();
        expect(cards, hasLength(3));
        expect({for (final c in cards) c.size!.height}, hasLength(1));
        for (final id in ['food-menu', 'meal-item-add']) {
          final lefts = {
            for (var i = 0; i < 3; i++) tester.getTopLeft(app.byId(id).at(i)).dx,
          };
          expect(lefts, hasLength(1), reason: id);
        }
        // Every screen of the section, without anything running over.
        await app.tapText('Toast');
        await app.back();
        await app.tapText('Stack');
        await app.back();
        await app.tapText('Morning Set');
        await app.back();
        for (final name in ['Toast', 'Stack', 'Morning Set']) {
          await app.menuOf(name);
          await app.tapId('food-action-edit');
          await app.back();
        }
        await app.tapId('my-foods-sort');
      });
    }
  }
}
