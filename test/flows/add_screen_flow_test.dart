import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/domain/entity/intake_type_entity.dart';
import 'package:opennutritracker/core/utils/navigation_options.dart';
import 'package:opennutritracker/features/add_meal/presentation/add_meal_screen.dart';
import 'package:opennutritracker/features/add_meal/presentation/add_meal_type.dart';

import '../helpers/test_l10n.dart';
import 'app_harness.dart';
import 'food_steps.dart';

extension on AppHarness {
  Future<void> openAdd({DateTime? day}) => open(
    NavigationOptions.addMealRoute,
    arguments: AddMealScreenArguments(
      AddMealType.dinnerType,
      day ?? DateTime.now(),
    ),
  );
}

void main() {
  testWidgets('My Foods and Favourites on the add screen hold every kind', (
    tester,
  ) async {
    final app = await AppHarness.start(tester);
    await app.openWithOneOfEach();
    for (final name in ['Toast', 'Stack', 'Morning Set']) {
      await app.tap(
        find.descendant(
          of: app.row(name),
          matching: find.byIcon(Icons.star_outline_rounded),
        ),
      );
    }
    final day = DateTime.now().subtract(const Duration(days: 2));
    await app.openAdd(day: day);
    await app.tapId('add-meal-source-my-foods');
    expect(app.rows().toSet(), {'Toast', 'Stack', 'Morning Set'});
    await app.tapId('add-meal-source-favourites');
    expect(app.rows().toSet(), {'Toast', 'Stack', 'Morning Set'});

    // The meal and the day were picked already, so neither is asked for.
    await app.inRow('Morning Set', 'meal-item-add');
    await app.tapId('saved-meal-add');
    final diary = await app.diary();
    expect(diary, hasLength(2));
    for (final entry in diary) {
      expect(entry.type, IntakeTypeEntity.dinner);
      expect(DateUtils.isSameDay(entry.dateTime, day), isTrue);
    }
  });

  testWidgets('a search finds saved meals, and Recents let a food go', (
    tester,
  ) async {
    final app = await AppHarness.start(tester);
    await app.openWithOneOfEach();
    await app.inRow('Toast', 'meal-item-add');
    await app.tapId('pick-meal-lunch');
    await app.tap(find.byType(FilledButton));

    await app.openAdd();
    expect(app.rows(), ['Toast']);
    expect(await app.menuOf('Toast'), [
      'edit',
      'duplicate',
      'share',
      'delete',
      'removeFromRecents',
    ]);
    await app.tapId('food-action-removeFromRecents');
    expect(app.rows(), isEmpty);
    await app.type(find.byType(TextField), 'morning');
    // The online searches give up first: there is no network here.
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(seconds: 10));
      await app.settle();
    }
    expect(app.rows(), contains('Morning Set'));
    expect(await app.menuOf('Morning Set'), [
      'edit',
      'duplicate',
      'share',
      'delete',
    ]);
  });

  testWidgets('a deleted recipe stays in the Diary and can be saved again', (
    tester,
  ) async {
    final app = await AppHarness.start(tester);
    await app.openWithOneOfEach();
    await app.inRow('Stack', 'meal-item-add');
    await app.tapId('pick-meal-lunch');
    await app.tap(find.byType(FilledButton));
    await app.open(NavigationOptions.recipesRoute);
    await app.delete('Stack');
    await app.back();
    final entry = (await app.diary()).single;
    expect(entry.meal.name, 'Stack');

    await app.reach(find.text('Stack'));
    await app.tapText('Stack');
    await app.tapId('edit-intake-save-food');
    await app.tapText(l10nEn.buttonSaveLabel);
    // 150 kcal without any carbs, fat or protein.
    await app.tapText('Save Anyway');
    expect(
      (await app.myFoods()).map((i) => i.name),
      containsAll(['Stack', 'Toast', 'Morning Set']),
    );
    expect((await app.diary()).single.totalKcal, closeTo(150, .01));
  });

  testWidgets('an entry is changed, copied and deleted from one dialog', (
    tester,
  ) async {
    final app = await AppHarness.start(tester);
    await app.openWithOneOfEach();
    await app.inRow('Stack', 'meal-item-add');
    await app.tapId('pick-meal-lunch');
    await app.tap(find.byType(FilledButton));

    await app.reach(find.text('Stack'));
    await app.tapText('Stack');
    await app.type(find.byType(TextFormField), '200');
    await app.tapText(l10nEn.dialogOKLabel);
    expect((await app.diary()).single.totalKcal, closeTo(300, .01));

    await app.tapText('Stack');
    await app.tapId('edit-intake-copy');
    await app.tapText(l10nEn.dialogOKLabel);
    expect(await app.diary(), hasLength(2));

    await app.tapText('Stack');
    await app.tapId('edit-intake-delete');
    await app.tap(find.widgetWithText(FilledButton, l10nEn.dialogDeleteLabel));
    expect(await app.diary(), hasLength(1));

    // The Diary opens the same dialog, on a tap and on a hold.
    await app.tapText('Diary');
    await app.reach(find.text('Stack'));
    await tester.longPress(find.text('Stack').hitTestable().first);
    await app.settle();
    await app.tapId('edit-intake-open');
    expect(find.text(l10nEn.recipeLogCtaLabel), findsOneWidget);
  });

  for (final dark in [false, true]) {
    testWidgets('the tabs fit at twice the text size, dark: $dark', (
      tester,
    ) async {
      final app = await AppHarness.start(
        tester,
        size: const Size(360, 740),
        textScale: 2,
        dark: dark,
      );
      for (final tab in ['Diary', 'Gym', 'Trends', 'Habits', 'Home']) {
        await app.tapText(tab);
      }
    });
  }
}
