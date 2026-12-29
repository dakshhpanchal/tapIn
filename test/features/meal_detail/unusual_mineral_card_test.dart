import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_nutriments_entity.dart';
import 'package:opennutritracker/features/meal_detail/presentation/widgets/unusual_mineral_card.dart';
import 'package:opennutritracker/generated/l10n.dart';

MealEntity _meal(double? sodium) => MealEntity(
  code: '8901030953217',
  name: 'Kissan Sweet & Spicy Sauce',
  brands: 'Kissan',
  url: null,
  thumbnailImageUrl: null,
  mainImageUrl: null,
  mealQuantity: '850',
  mealUnit: 'g',
  servingQuantity: 15,
  servingUnit: 'g',
  servingSize: '15 g',
  nutriments: MealNutrimentsEntity(
    energyKcal100: 136,
    carbohydrates100: 32.9,
    fat100: 0.2,
    proteins100: 0.5,
    sugars100: 30.3,
    saturatedFat100: 0.1,
    fiber100: 1,
    sodium100: sodium,
  ),
  source: MealSourceEntity.off,
);

Future<void> _pump(WidgetTester t, MealEntity meal) => t.pumpWidget(
  MaterialApp(
    localizationsDelegates: const [
      S.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
    ],
    supportedLocales: S.supportedLocales,
    home: Scaffold(body: UnusualMineralCard(meal: meal)),
  ),
);

void main() {
  testWidgets('warns about a sodium a thousand times too high', (t) async {
    await _pump(t, _meal(728000));
    await t.pumpAndSettle();
    expect(find.textContaining('Sodium looks too high: 728,000 mg'), findsOneWidget);
    expect(find.text('Fix'), findsOneWidget);
    await t.tap(find.text('Fix'));
    await t.pumpAndSettle();
    expect(find.text('Correct Sodium'), findsOneWidget);
    expect(find.widgetWithText(TextField, '728'), findsOneWidget);
  });

  testWidgets('says nothing for a salty but real food', (t) async {
    await _pump(t, _meal(726));
    await t.pumpAndSettle();
    expect(find.byType(Card), findsNothing);
  });
}
