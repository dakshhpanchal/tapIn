import 'package:flutter/material.dart';
import 'package:opennutritracker/features/recipes/presentation/screens/recipe_detail_screen.dart';
import 'package:opennutritracker/features/meal_detail/meal_detail_screen.dart';
import 'package:opennutritracker/core/utils/navigation_options.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:opennutritracker/core/data/repository/recipe_repository.dart';
import 'package:opennutritracker/core/domain/entity/app_theme_entity.dart';
import 'package:opennutritracker/core/domain/entity/config_entity.dart';
import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/core/domain/entity/intake_type_entity.dart';
import 'package:opennutritracker/core/domain/entity/recipe_entity.dart';
import 'package:opennutritracker/core/domain/entity/recipe_ingredient_entity.dart';
import 'package:opennutritracker/core/domain/usecase/get_config_usecase.dart';
import 'package:opennutritracker/core/presentation/widgets/edit_dialog.dart';
import 'package:opennutritracker/core/utils/energy_unit_provider.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_nutriments_entity.dart';
import 'package:opennutritracker/features/recipes/presentation/bloc/recipes_bloc.dart';
import 'package:opennutritracker/features/recipes/presentation/screens/recipes_page.dart';
import 'package:opennutritracker/features/settings/presentation/bloc/custom_meals_bloc.dart';
import 'package:opennutritracker/generated/l10n.dart';
import 'package:provider/provider.dart';

import '../../helpers/test_l10n.dart';

const _nutrition = MealNutrimentsEntity(
  energyKcal100: 200,
  carbohydrates100: 40,
  fat100: 1,
  proteins100: 4,
  sugars100: null,
  saturatedFat100: null,
  fiber100: null,
);

const _rice = MealEntity(
  code: 'rice',
  name: 'Rice',
  url: null,
  mealQuantity: '100',
  mealUnit: 'g',
  servingQuantity: null,
  servingUnit: 'g',
  servingSize: null,
  nutriments: _nutrition,
  source: MealSourceEntity.custom,
);

final _recipe = RecipeEntity(
  id: 'r1',
  name: 'Rice bowl',
  description: null,
  ingredients: const [
    RecipeIngredientEntity(
      snapshotMeal: _rice,
      amount: 100,
      unit: 'g',
      convertedAmountG: 100,
    ),
  ],
  totalWeightG: 100,
  aggregatedNutrimentsPer100: _nutrition,
  createdAt: DateTime(2026),
  updatedAt: DateTime(2026),
  servingsCount: null,
);

class _Recipes extends Fake implements RecipeRepository {
  @override
  RecipeEntity? getRecipeById(String id) => id == 'r1' ? _recipe : null;
}

class _Config extends Fake implements GetConfigUsecase {
  @override
  Future<ConfigEntity> getConfig() async =>
      const ConfigEntity(true, true, false, AppThemeEntity.system);
}

class _RecipesBloc extends Fake implements RecipesBloc {
  @override
  RecipesState get state => RecipesLoaded([_recipe]);
  @override
  Stream<RecipesState> get stream => const Stream.empty();
  @override
  void add(RecipesEvent event) {}
  @override
  Future<void> close() async {}
}

class _MealsBloc extends Fake implements CustomMealsBloc {
  @override
  CustomMealsState get state => CustomMealsLoadedState(meals: const [_rice, _rice]);
  @override
  Stream<CustomMealsState> get stream => const Stream.empty();
  @override
  void add(CustomMealsEvent event) {}
  @override
  Future<void> close() async {}
}

Widget _app(Widget home) => ChangeNotifierProvider(
  create: (_) => EnergyUnitProvider(),
  child: MaterialApp(
    localizationsDelegates: const [S.delegate],
    supportedLocales: S.supportedLocales,
    home: home,
  ),
);

void main() {
  final getIt = GetIt.instance;
  tearDown(getIt.reset);

  Future<List<Map<String, dynamic>?>> open(
    WidgetTester tester,
    MealEntity meal,
  ) async {
    getIt.registerSingleton<RecipeRepository>(_Recipes());
    final results = <Map<String, dynamic>?>[];
    await tester.pumpWidget(
      _app(
        Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              child: const Text('entry'),
              onPressed: () async => results.add(
                await showEditIntake(
                  context,
                  IntakeEntity(
                    id: 'i1',
                    unit: 'g',
                    amount: 100,
                    type: IntakeTypeEntity.lunch,
                    meal: meal,
                    dateTime: DateTime(2026, 12),
                  ),
                  false,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('entry'));
    await tester.pumpAndSettle();
    return results;
  }

  testWidgets('a logged recipe can have its ingredients changed', (
    tester,
  ) async {
    final results = await open(tester, _recipe.toMealEntity());
    await tester.tap(find.text(l10nEn.editIngredientsAction));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rice'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), '150');
    await tester.tap(
      find.widgetWithText(FilledButton, l10nEn.buttonSaveLabel).last,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, l10nEn.buttonSaveLabel));
    await tester.pumpAndSettle();
    expect(results.single!['amount'], 150);
    expect(results.single!['ingredients'], hasLength(1));
  });

  testWidgets('the amount can still be changed on its own', (tester) async {
    final results = await open(tester, _recipe.toMealEntity());
    await tester.enterText(find.byType(TextFormField), '50');
    await tester.tap(find.text(l10nEn.dialogOKLabel));
    await tester.pumpAndSettle();
    expect(results.single, {'amount': 50.0});
  });

  testWidgets('a plain food has no ingredients to edit', (tester) async {
    await open(tester, _rice);
    expect(find.text(l10nEn.editIngredientsAction), findsNothing);
  });

  group('the entry can be opened', () {
    Future<List<RouteSettings>> openFrom(
      WidgetTester tester,
      MealEntity meal,
    ) async {
      getIt.registerSingleton<RecipeRepository>(_Recipes());
      final pushed = <RouteSettings>[];
      await tester.pumpWidget(
        ChangeNotifierProvider(
          create: (_) => EnergyUnitProvider(),
          child: MaterialApp(
            localizationsDelegates: const [S.delegate],
            supportedLocales: S.supportedLocales,
            onGenerateRoute: (settings) {
              if (settings.name != '/') pushed.add(settings);
              return MaterialPageRoute(
                settings: settings,
                builder: (context) => Scaffold(
                  body: settings.name == '/'
                      ? TextButton(
                          child: const Text('entry'),
                          onPressed: () => showEditIntake(
                            context,
                            IntakeEntity(
                              id: 'i1',
                              unit: 'g',
                              amount: 100,
                              type: IntakeTypeEntity.lunch,
                              meal: meal,
                              dateTime: DateTime(2026, 12, 24),
                            ),
                            false,
                          ),
                        )
                      : Text('${settings.name}'),
                ),
              );
            },
          ),
        ),
      );
      await tester.tap(find.text('entry'));
      await tester.pumpAndSettle();
      return pushed;
    }

    testWidgets('a recipe opens the recipe', (tester) async {
      final pushed = await openFrom(tester, _recipe.toMealEntity());
      await tester.tap(find.text(l10nEn.openRecipeAction));
      await tester.pumpAndSettle();
      expect(pushed.single.name, NavigationOptions.recipeDetailRoute);
      expect(
        (pushed.single.arguments as RecipeDetailArguments).recipeId,
        _recipe.id,
      );
    });

    testWidgets('a food opens the food on its day and meal', (tester) async {
      final pushed = await openFrom(tester, _rice);
      await tester.tap(find.text(l10nEn.openFoodAction));
      await tester.pumpAndSettle();
      expect(pushed.single.name, NavigationOptions.mealDetailRoute);
      final args = pushed.single.arguments as MealDetailScreenArguments;
      expect(args.mealEntity, _rice);
      expect(args.intakeTypeEntity, IntakeTypeEntity.lunch);
      expect(args.day, DateTime(2026, 12, 24));
    });
  });

  testWidgets('every My foods row has the same menu', (tester) async {
    getIt.registerSingleton<GetConfigUsecase>(_Config());
    getIt.registerSingleton<RecipesBloc>(_RecipesBloc());
    getIt.registerSingleton<CustomMealsBloc>(_MealsBloc());
    await tester.pumpWidget(_app(const RecipesPage()));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.more_vert_rounded), findsNWidgets(3));
    expect(find.byIcon(Icons.chevron_right_rounded), findsNothing);
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.byIcon(Icons.more_vert_rounded).at(i));
      await tester.pumpAndSettle();
      expect(find.text(l10nEn.dialogDeleteLabel), findsOneWidget);
      // Edit and Delete only: nothing here rewrites the diary.
      expect(find.byType(PopupMenuItem<String>), findsNWidgets(2));
      await tester.tapAt(const Offset(5, 590));
      await tester.pumpAndSettle();
    }
  });
}
