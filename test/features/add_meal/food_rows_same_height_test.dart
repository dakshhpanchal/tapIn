import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/core/domain/entity/intake_type_entity.dart';
import 'package:opennutritracker/core/presentation/widgets/food_row_text.dart';
import 'package:opennutritracker/core/presentation/widgets/intake_card.dart';
import 'package:opennutritracker/core/styles/app_palette.dart';
import 'package:opennutritracker/core/styles/app_theme.dart';
import 'package:opennutritracker/core/utils/energy_unit_provider.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_nutriments_entity.dart';
import 'package:opennutritracker/features/add_meal/presentation/add_meal_type.dart';
import 'package:opennutritracker/features/add_meal/presentation/bloc/favourite_toggle_bloc.dart';
import 'package:opennutritracker/features/add_meal/presentation/widgets/meal_item_card.dart';
import 'package:opennutritracker/generated/l10n.dart';
import 'package:provider/provider.dart';

import '../../helpers/fake_favourites.dart';

MealEntity _food(
  String name,
  MealSourceEntity source, {
  String? brand,
  String? backend,
  String? pack,
  double? kcal = 130,
  double? serving,
}) => MealEntity(
  code: name,
  name: name,
  brands: brand,
  url: null,
  mealQuantity: pack,
  mealUnit: 'g',
  servingQuantity: serving,
  servingUnit: serving == null ? null : 'g',
  servingSize: null,
  nutriments: MealNutrimentsEntity(
    energyKcal100: kcal,
    carbohydrates100: null,
    fat100: null,
    proteins100: null,
    sugars100: null,
    saturatedFat100: null,
    fiber100: null,
  ),
  source: source,
  backendSource: backend,
);

final _foods = [
  _food('Rice, raw', MealSourceEntity.fdc, backend: 'ifct', pack: '100'),
  _food('Tomato Ketchup', MealSourceEntity.off, brand: 'Kissan', pack: '850'),
  _food('Dal Tadka', MealSourceEntity.recipe, pack: '640'),
  _food('Oat Bowl', MealSourceEntity.recipe, kcal: 200, serving: 250),
  _food('Sattu', MealSourceEntity.custom, kcal: null),
  _food(
    'High Protein Chocolate Flavoured Whey Isolate With Added Enzymes',
    MealSourceEntity.off,
    brand: 'Some Sports Nutrition Company',
    pack: '1000',
  ),
  _food('Milk', MealSourceEntity.unknown),
];

void main() {
  late FakeFavourites favourites;

  setUpAll(() async {
    final bytes = File('fonts/Nunito.ttf').readAsBytesSync();
    await (FontLoader(
      'Nunito',
    )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
  });

  setUp(() {
    favourites = FakeFavourites();
    GetIt.instance.registerFactory<FavouriteToggleBloc>(
      () => FavouriteToggleBloc(favourites.get, favourites.toggle),
    );
  });

  tearDown(() async {
    await GetIt.instance.reset();
    await favourites.dispose();
  });

  Widget app(List<Widget> rows, double scale) =>
      ChangeNotifierProvider<EnergyUnitProvider>(
        create: (_) => EnergyUnitProvider(usesKilojoules: false),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildAppTheme(AppPalette.baseLight),
          localizationsDelegates: const [
            S.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: S.supportedLocales,
          builder: (context, child) => MediaQuery.withClampedTextScaling(
            minScaleFactor: scale,
            maxScaleFactor: scale,
            child: child!,
          ),
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: SingleChildScrollView(child: Column(children: rows)),
            ),
          ),
        ),
      );

  for (final width in [320.0, 360.0, 411.0]) {
    for (final scale in [1.0, 1.3, 2.0]) {
      testWidgets('food rows are equally tall at $width, text x$scale', (
        tester,
      ) async {
        tester.view.physicalSize = Size(width * 2, 900 * 2);
        tester.view.devicePixelRatio = 2;
        addTearDown(tester.view.reset);

        // With the Recents menu and without it, as a search mixes them.
        await tester.pumpWidget(
          app([
            for (final (i, food) in _foods.indexed)
              MealItemCard(
                day: DateTime(2027),
                mealEntity: food,
                addMealType: AddMealType.lunchType,
                usesImperialUnits: false,
                onRemoveFromRecents: i.isEven ? () {} : null,
              ),
          ], scale),
        );
        await tester.pumpAndSettle();
        final cards = find.byType(MealItemCard);
        expect(cards, findsNWidgets(_foods.length));
        expect({
          for (final e in cards.evaluate()) e.size!.height,
        }, hasLength(1));
        expect(find.textContaining('850'), findsNothing);
        // A recipe's longer calories line is not smaller than a food's.
        expect(find.text('500 kcal / 1 serving'), findsOneWidget);
        expect({
          for (final text in tester.widgetList<Text>(
            find.descendant(
              of: find.byType(FoodDetailText),
              matching: find.byType(Text),
            ),
          ))
            text.style!.fontSize,
        }, hasLength(1));
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(
          app([
            for (final food in _foods)
              IntakeCard(
                key: ValueKey(food.name),
                intake: IntakeEntity(
                  id: food.name!,
                  unit: 'g',
                  amount: 150,
                  type: IntakeTypeEntity.lunch,
                  meal: food,
                  dateTime: DateTime(2027),
                ),
                firstListElement: false,
                usesImperialUnits: false,
              ),
          ], scale),
        );
        await tester.pumpAndSettle();
        expect({
          for (final e in find.byType(IntakeCard).evaluate()) e.size!.height,
        }, hasLength(1));
        expect(tester.takeException(), isNull);
      });
    }
  }
}
