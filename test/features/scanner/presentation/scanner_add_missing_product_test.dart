import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:opennutritracker/core/data/data_source/custom_meal_data_source.dart';
import 'package:opennutritracker/core/data/dbo/meal_dbo.dart';
import 'package:opennutritracker/core/data/repository/config_repository.dart';
import 'package:opennutritracker/core/data/repository/favourite_meal_repository.dart';
import 'package:opennutritracker/core/data/repository/intake_repository.dart';
import 'package:opennutritracker/core/domain/entity/app_theme_entity.dart';
import 'package:opennutritracker/core/domain/entity/config_entity.dart';
import 'package:opennutritracker/core/domain/entity/intake_type_entity.dart';
import 'package:opennutritracker/core/domain/usecase/get_config_usecase.dart';
import 'package:opennutritracker/core/presentation/widgets/user_image_picker_tile.dart';
import 'package:opennutritracker/core/utils/energy_unit_provider.dart';
import 'package:opennutritracker/core/utils/navigation_options.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_nutriments_entity.dart';
import 'package:opennutritracker/features/edit_meal/presentation/bloc/edit_meal_bloc.dart';
import 'package:opennutritracker/features/edit_meal/presentation/edit_meal_screen.dart';
import 'package:opennutritracker/features/off_account/data/off_account_storage.dart';
import 'package:opennutritracker/features/scanner/data/product_not_found_exception.dart';
import 'package:opennutritracker/features/scanner/domain/usecase/search_product_by_barcode_usecase.dart';
import 'package:opennutritracker/features/scanner/presentation/scanner_bloc.dart';
import 'package:opennutritracker/features/scanner/scanner_screen.dart';
import 'package:opennutritracker/generated/l10n.dart';
import 'package:provider/provider.dart';

import '../../../helpers/test_l10n.dart';

const _barcode = '8901764175022';

class _Config extends Fake implements GetConfigUsecase {
  @override
  Future<ConfigEntity> getConfig() async =>
      const ConfigEntity(true, true, false, AppThemeEntity.system);
}

class _ConfigRepo extends Fake implements ConfigRepository {
  _ConfigRepo(this.mode);
  final String mode;
  @override
  Future<String?> getCustomMealFormMode() async => mode;
}

class _Customs extends Fake implements CustomMealDataSource {
  final saved = <MealDBO>[];
  @override
  List<MealDBO> getAllCustomMeals() => saved;
  @override
  Future<void> saveCustomMeal(MealDBO mealDBO, {MealDBO? previous, bool isNew = true}) async =>
      saved.add(mealDBO);
}

class _Favourites extends Fake implements FavouriteMealRepository {
  @override
  Future<void> moveFavourite(MealEntity from, MealEntity to) async {}
}

class _Intakes extends Fake implements IntakeRepository {}

class _LoggedOut extends Fake implements OffAccountStorage {
  @override
  Future<OffCredentials?> read() async => null;
}

class _Search extends Fake implements SearchProductByBarcodeUseCase {
  _Search(this.customs, {this.failure});
  final Object? failure;
  final _Customs customs;
  @override
  Future<MealEntity> searchProductByBarcode(String barcode) async {
    for (final m in customs.saved) {
      if (m.code == barcode) return MealEntity.fromMealDBO(m);
    }
    throw failure ?? ProductNotFoundException();
  }
}

void main() {
  final getIt = GetIt.instance;
  late _Customs customs;

  void register(String mode, {Object? failure}) {
    customs = _Customs();
    getIt.registerFactory(
      () => ScannerBloc(_Search(customs, failure: failure), _Config()),
    );
    getIt.registerFactory(
      () => EditMealBloc(
        _Config(),
        customs,
        _ConfigRepo(mode),
        _Favourites(),
        _Intakes(),
      ),
    );
    getIt.registerSingleton<GetConfigUsecase>(_Config());
    getIt.registerSingleton<CustomMealDataSource>(customs);
    getIt.registerSingleton<OffAccountStorage>(_LoggedOut());
  }

  tearDown(getIt.reset);

  for (final mode in ['simple', 'advanced']) {
    for (final pick in [false, true]) {
      testWidgets(
        'a missing product can be added (${pick ? 'ingredient' : 'breakfast'}'
        ' scan, $mode form)',
        (tester) async {
          register(mode);
          Object? picked;
          await tester.pumpWidget(
            ChangeNotifierProvider(
              create: (_) => EnergyUnitProvider(),
              child: MaterialApp(
                localizationsDelegates: const [S.delegate],
                supportedLocales: S.supportedLocales,
                onGenerateRoute: (settings) => MaterialPageRoute<Object?>(
                  settings: settings,
                  builder: (context) => switch (settings.name) {
                    NavigationOptions.scannerRoute => const ScannerScreen(),
                    NavigationOptions.editMealRoute => const EditMealScreen(),
                    NavigationOptions.mealDetailRoute => const Scaffold(
                      body: Text('detail'),
                    ),
                    _ => Scaffold(
                      body: TextButton(
                        child: const Text('scan'),
                        onPressed: () async =>
                            picked = await Navigator.of(context).pushNamed(
                              NavigationOptions.scannerRoute,
                              arguments: pick
                                  ? ScannerScreenArguments.pick(
                                      initialBarcode: _barcode,
                                    )
                                  : ScannerScreenArguments(
                                      DateTime(2026, 12),
                                      IntakeTypeEntity.breakfast,
                                      initialBarcode: _barcode,
                                    ),
                            ),
                      ),
                    ),
                  },
                ),
              ),
            ),
          );
          await tester.tap(find.text('scan'));
          await tester.pumpAndSettle();
          await tester.tap(find.text(l10nEn.scannerAddProductAction));
          await tester.pumpAndSettle();
          expect(find.byType(EditMealScreen), findsOneWidget);

          await tester.enterText(find.byType(TextFormField).first, 'Maaza');
          await tester.tap(
            find.widgetWithText(FilledButton, l10nEn.buttonSaveLabel),
          );
          await tester.pumpAndSettle();

          expect(customs.saved.single.code, _barcode);
          if (pick) {
            expect((picked as MealEntity).name, 'Maaza');
          } else {
            expect(find.text('detail'), findsOneWidget);
          }
        },
      );
    }
  }

  testWidgets('a lookup that fails offline still offers to add', (
    tester,
  ) async {
    register('simple', failure: const SocketException('offline'));
    await tester.pumpWidget(
      _app(
        const ScannerScreen(),
        ScannerScreenArguments(
          DateTime(2026, 12),
          IntakeTypeEntity.breakfast,
          initialBarcode: _barcode,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(l10nEn.scannerAddProductAction), findsOneWidget);
  });

  testWidgets('editing a scanned product keeps the edit for the next scan', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 6000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    // The simple form is the user's default, and must not be used here: it
    // would turn the 160 ml serving into 100 g/ml.
    register('simple');
    const maaza = MealEntity(
      code: _barcode,
      name: 'Maaza',
      url: null,
      mealQuantity: '600',
      mealUnit: 'ml',
      servingQuantity: 160,
      servingUnit: 'ml',
      servingSize: '160 ml',
      nutriments: MealNutrimentsEntity(
        energyKcal100: 40,
        carbohydrates100: 10,
        fat100: 0,
        proteins100: 0,
        sugars100: null,
        saturatedFat100: null,
        fiber100: null,
        vitaminC100: 9,
      ),
      source: MealSourceEntity.off,
      detailed: true,
    );
    await tester.pumpWidget(
      _app(
        const EditMealScreen(),
        EditMealScreenArguments(
          DateTime(2026, 12),
          maaza,
          IntakeTypeEntity.breakfast,
          false,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(UserImagePickerTile), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextFormField, l10nEn.mealCarbsLabel),
      '15',
    );
    await tester.enterText(
      find.widgetWithText(
        TextFormField,
        '${l10nEn.mealEnergyLabel} (${l10nEn.kcalLabel})',
      ),
      '60',
    );
    await tester.tap(find.widgetWithText(FilledButton, l10nEn.buttonSaveLabel));
    await tester.pumpAndSettle();

    final next = await _Search(customs).searchProductByBarcode(_barcode);
    expect(next.source, MealSourceEntity.custom);
    expect(next.nutriments.energyKcal100, 60);
    expect(next.nutriments.carbohydrates100, 15);
    expect(next.nutriments.vitaminC100, 9);
    expect(next.servingQuantity, 160);
    expect(next.mealUnit, 'ml');
  });
}

Widget _app(Widget screen, Object arguments) => ChangeNotifierProvider(
  create: (_) => EnergyUnitProvider(),
  child: MaterialApp(
    localizationsDelegates: const [S.delegate],
    supportedLocales: S.supportedLocales,
    onGenerateInitialRoutes: (_) => [
      MaterialPageRoute<void>(
        settings: RouteSettings(arguments: arguments),
        builder: (_) => screen,
      ),
    ],
    onGenerateRoute: (settings) => MaterialPageRoute<void>(
      settings: settings,
      builder: (_) => const Scaffold(body: Text('detail')),
    ),
  ),
);
