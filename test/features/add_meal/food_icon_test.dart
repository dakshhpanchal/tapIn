import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/core/domain/entity/intake_type_entity.dart';
import 'package:opennutritracker/core/domain/entity/recipe_ingredient_entity.dart';
import 'package:opennutritracker/core/presentation/widgets/intake_card.dart';
import 'package:opennutritracker/core/utils/energy_unit_provider.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_nutriments_entity.dart';
import 'package:opennutritracker/core/presentation/widgets/food_icon.dart';
import 'package:opennutritracker/features/recipes/presentation/widgets/ingredient_list_item.dart';
import 'package:opennutritracker/generated/l10n.dart';
import 'package:provider/provider.dart';

MealEntity _meal(String name, MealSourceEntity source) => MealEntity(
  code: name,
  name: name,
  url: null,
  mealQuantity: '100',
  mealUnit: 'g',
  servingQuantity: null,
  servingUnit: 'g',
  servingSize: null,
  nutriments: MealNutrimentsEntity.empty(),
  source: source,
);

void main() {
  Future<void> pump(WidgetTester tester, Widget child) => tester.pumpWidget(
    ChangeNotifierProvider(
      create: (_) => EnergyUnitProvider(),
      child: MaterialApp(
        localizationsDelegates: const [S.delegate],
        supportedLocales: S.supportedLocales,
        home: Scaffold(body: ListView(children: [child])),
      ),
    ),
  );

  Widget diaryRow(MealEntity meal) => IntakeCard(
    key: const ValueKey('row'),
    intake: IntakeEntity(
      id: 'i',
      unit: 'g',
      amount: 100,
      type: IntakeTypeEntity.breakfast,
      meal: meal,
      dateTime: DateTime(2026, 12),
    ),
    firstListElement: false,
    usesImperialUnits: false,
  );

  // Home and Diary share this row.
  for (final (name, source, emoji) in [
    ('Potato, brown skin, big', MealSourceEntity.fdc, '🥔'),
    ('Banana, ripe, robusta', MealSourceEntity.fdc, '🍌'),
    ('Potatos', MealSourceEntity.custom, '🥔'),
    ('Banana', MealSourceEntity.custom, '🍌'),
  ]) {
    testWidgets('a logged $name shows $emoji', (tester) async {
      await pump(tester, diaryRow(_meal(name, source)));
      await tester.pump();
      expect(find.text(emoji), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a packaged product keeps its icon, a recipe has its emoji', (
    tester,
  ) async {
    await pump(tester, diaryRow(_meal('Banana', MealSourceEntity.off)));
    await tester.pump();
    expect(find.byIcon(Icons.restaurant_rounded), findsOneWidget);
    await pump(tester, diaryRow(_meal('Banana', MealSourceEntity.recipe)));
    await tester.pump();
    expect(find.text('🍌'), findsOneWidget);
    await pump(tester, diaryRow(_meal('Xyzzy', MealSourceEntity.recipe)));
    await tester.pump();
    expect(find.byIcon(Icons.menu_book_rounded), findsOneWidget);
  });

  testWidgets('My foods and ingredients show it too', (tester) async {
    final banana = _meal('Banana', MealSourceEntity.custom);
    await pump(
      tester,
      Column(
        children: [
          FoodThumbnail.of(banana),
          IngredientListItem(
            ingredient: RecipeIngredientEntity(
              snapshotMeal: banana,
              amount: 1,
              unit: 'g',
              convertedAmountG: 1,
            ),
          ),
        ],
      ),
    );
    await tester.pump();
    expect(find.text('🍌'), findsNWidgets(2));
  });
}
