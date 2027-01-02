import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/domain/entity/intake_type_entity.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/core/utils/navigation_options.dart';
import 'package:opennutritracker/core/utils/vertical_list_popup_menu_selections.dart';
import 'package:opennutritracker/features/home/presentation/widgets/intake_vertical_list.dart';
import 'package:opennutritracker/features/recipes/domain/saved_meals.dart';

import '../helpers/test_l10n.dart';
import 'app_harness.dart';
import 'food_steps.dart';

void main() {
  testWidgets('each kind can be made by hand in My Foods', (tester) async {
    final app = await AppHarness.start(tester);
    await app.openWithOneOfEach();
    // The newest first.
    expect(app.rows(), ['Morning Set', 'Stack', 'Toast']);
    await app.tapId('my-foods-tab-foods');
    expect(app.rows(), ['Toast']);
    await app.tapId('my-foods-tab-recipes');
    expect(app.rows(), ['Stack']);
    await app.tapId('my-foods-tab-meals');
    expect(app.rows(), ['Morning Set']);
    expect(locator<SavedMeals>().getAll().single.totalKcal, closeTo(300, .01));
  });

  testWidgets('every kind offers and carries out the same actions', (
    tester,
  ) async {
    final app = await AppHarness.start(tester);
    await app.openWithOneOfEach();
    for (final name in ['Toast', 'Stack', 'Morning Set']) {
      expect(await app.menuOf(name), ['edit', 'duplicate', 'share', 'delete']);
      await app.tapId('food-action-share');
      expect(find.text('Copy Code'), findsOneWidget);
      await app.back();
      await app.menuOf(name);
      await app.tapId('food-action-duplicate');
      await app.tapText(l10nEn.buttonSaveLabel);
      expect(app.rows(), contains('$name (Copy)'));
      await app.menuOf('$name (Copy)');
      await app.tapId('food-action-edit');
      await app.type(
        find.widgetWithText(TextField, '$name (Copy)'),
        '$name Two',
      );
      await app.tapText(l10nEn.buttonSaveLabel);
      expect(app.rows(), contains('$name Two'));
      expect(app.rows(), isNot(contains('$name (Copy)')));
      await app.menuOf('$name Two');
      await app.tapId('food-action-delete');
      await app.tap(
        find.widgetWithText(FilledButton, l10nEn.dialogDeleteLabel),
      );
      expect(app.rows(), isNot(contains('$name Two')));
      expect(app.rows(), contains(name));
    }
    expect(await app.diary(), isEmpty);
  });

  testWidgets('every kind is added to the Diary from its + and its page', (
    tester,
  ) async {
    final app = await AppHarness.start(tester);
    await app.openWithOneOfEach();
    for (final name in ['Toast', 'Stack', 'Morning Set']) {
      await app.inRow(name, 'meal-item-add');
      await app.tapId('pick-meal-lunch');
      await app.tap(find.byType(FilledButton));
      await app.open(NavigationOptions.recipesRoute);
    }
    final diary = await app.diary();
    expect(diary.map((i) => i.type).toSet(), {IntakeTypeEntity.lunch});
    // The meal is two entries, each food on its own.
    expect(
      diary.map((i) => i.meal.name).toList()..sort(),
      ['Stack', 'Stack', 'Toast', 'Toast'],
    );
    expect(diary.map((i) => i.totalKcal), everyElement(closeTo(150, .01)));

    // From its page, where the meal is asked for as well.
    for (final name in ['Stack', 'Morning Set']) {
      await app.tapText(name);
      await app.tapText(l10nEn.recipeLogCtaLabel);
      await app.tapId('pick-meal-snack');
      if (name == 'Stack') await app.tap(find.byType(FilledButton));
      await app.open(NavigationOptions.recipesRoute);
    }
    expect(
      (await app.diary()).where((i) => i.type == IntakeTypeEntity.snack),
      hasLength(3),
    );
    await app.tapText('Toast');
    await app.tap(find.byType(FilledButton));
    await app.tapId('pick-meal-dinner');
    expect((await app.diary()).last.type, IntakeTypeEntity.dinner);
  });

  testWidgets('a one-off food can be saved, and a day saved as a meal', (
    tester,
  ) async {
    final app = await AppHarness.start(tester);
    await app.tapId('fab-add-item');
    await app.tapId('add-item-lunch');
    await app.tapId('add-meal-quick-add');
    Finder input(String id) => find.descendant(
      of: app.byId(id),
      matching: find.byType(EditableText),
    );
    await app.type(input('quick-add-title'), 'Office Snack');
    await app.type(input('quick-add-energy'), '220');
    await app.tapId('quick-add-submit');
    await app.reach(find.text('Office Snack'));
    await app.tapText('Office Snack');
    await app.tapId('edit-intake-save-food');
    await app.tapText(l10nEn.buttonSaveLabel);
    expect((await app.myFoods()).map((i) => i.name), ['Office Snack']);
    await app.reach(find.text('Office Snack'));
    await app.tap(
      find.descendant(
        of: find.ancestor(
          of: find.text('Office Snack'),
          matching: find.byType(IntakeVerticalList),
        ),
        matching: find.byType(PopupMenuButton<VerticalListPopupMenuSelections>),
      ),
    );
    await app.tapId('intake-save-meal');
    await app.type(app.field(l10nEn.savedMealNameLabel), 'Office Lunch');
    await app.tapText(l10nEn.buttonSaveLabel);
    expect(locator<SavedMeals>().getAll().single.totalKcal, closeTo(220, .01));
    expect(await app.diary(), hasLength(1));
  });
}
