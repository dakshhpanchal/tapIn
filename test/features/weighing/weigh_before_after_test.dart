import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:opennutritracker/core/data/data_source/config_data_source.dart';
import 'package:opennutritracker/core/data/data_source/remote_search_cache_data_source.dart';
import 'package:opennutritracker/core/data/dbo/config_dbo.dart';
import 'package:opennutritracker/core/domain/entity/intake_type_entity.dart';
import 'package:opennutritracker/core/domain/entity/recipe_ingredient_entity.dart';
import 'package:opennutritracker/core/domain/usecase/add_intake_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/add_tracked_day_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_kcal_goal_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_macro_goal_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_tracked_day_usecase.dart';
import 'package:opennutritracker/features/add_meal/data/repository/products_repository.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_nutriments_entity.dart';
import 'package:opennutritracker/features/diary/presentation/bloc/calendar_day_bloc.dart';
import 'package:opennutritracker/features/diary/presentation/bloc/diary_bloc.dart';
import 'package:opennutritracker/features/home/presentation/bloc/home_bloc.dart';
import 'package:opennutritracker/features/meal_detail/presentation/bloc/meal_detail_bloc.dart';
import 'package:opennutritracker/features/meal_detail/presentation/widgets/meal_detail_bottom_sheet.dart';
import 'package:opennutritracker/features/weighing/pending_weighings_card.dart';
import 'package:opennutritracker/features/weighing/weighing_store.dart';
import 'package:opennutritracker/generated/l10n.dart';

class _Config extends Fake implements ConfigDataSource {
  String? json;

  @override
  ConfigDBO getConfigNow() => ConfigDBO.empty()..pendingWeighings = json;

  @override
  Future<void> setConfigPendingWeighings(String? value) async => json = value;
}

class _FakeHomeBloc extends Fake implements HomeBloc {
  @override
  void add(HomeEvent event) {}
}

class _FakeDiaryBloc extends Fake implements DiaryBloc {
  @override
  void add(DiaryEvent event) {}
}

class _FakeCalendarDayBloc extends Fake implements CalendarDayBloc {
  @override
  void add(CalendarDayEvent event) {}
}

class _A extends Fake implements AddIntakeUsecase {}

class _B extends Fake implements AddTrackedDayUsecase {}

class _C extends Fake implements GetKcalGoalUsecase {}

class _D extends Fake implements GetMacroGoalUsecase {}

class _E extends Fake implements GetTrackedDayUsecase {}

class _F extends Fake implements ProductsRepository {}

class _G extends Fake implements RemoteSearchCacheDataSource {}

typedef _Logged = ({
  String unit,
  String amount,
  IntakeTypeEntity type,
  String? name,
  DateTime day,
});

/// Records the intakes it is asked to log.
class _RecordingBloc extends MealDetailBloc {
  _RecordingBloc(this.logged) : super(_A(), _B(), _C(), _D(), _E(), _F(), _G());

  final List<_Logged> logged;

  @override
  Future<void> addIntake(
    BuildContext context,
    String unit,
    String amountText,
    IntakeTypeEntity type,
    MealEntity meal,
    DateTime day, {
    List<RecipeIngredientEntity>? ingredients,
  }) async {
    logged.add((
      unit: unit,
      amount: amountText,
      type: type,
      name: meal.name,
      day: day,
    ));
  }
}

const _ketchup = MealEntity(
  code: '8901',
  name: 'Ketchup',
  url: null,
  mealQuantity: '500',
  mealUnit: 'g',
  servingQuantity: null,
  servingUnit: 'g',
  servingSize: null,
  nutriments: MealNutrimentsEntity(
    energyKcal100: 112,
    carbohydrates100: 26,
    fat100: 0.2,
    proteins100: 1.2,
    sugars100: null,
    saturatedFat100: null,
    fiber100: null,
  ),
  source: MealSourceEntity.custom,
);

void main() {
  late List<_Logged> logged;
  late WeighingStore store;

  setUpAll(() => initializeDateFormatting());

  setUp(() {
    logged = [];
    store = WeighingStore(_Config());
    GetIt.instance
      ..registerSingleton<WeighingStore>(store)
      ..registerFactory<MealDetailBloc>(() => _RecordingBloc(logged))
      ..registerFactory<HomeBloc>(_FakeHomeBloc.new)
      ..registerFactory<DiaryBloc>(_FakeDiaryBloc.new)
      ..registerFactory<CalendarDayBloc>(_FakeCalendarDayBloc.new);
  });

  tearDown(() => GetIt.instance.reset());

  Future<void> pumpSheet(WidgetTester tester) async {
    final bloc = _RecordingBloc(logged);
    addTearDown(bloc.close);
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [S.delegate],
        supportedLocales: S.supportedLocales,
        home: Scaffold(
          body: ListView(
            children: [
              const PendingWeighingsCard(),
              MealDetailBottomSheet(
                product: _ketchup,
                day: DateTime(2026, 12, 24),
                intakeTypeEntity: IntakeTypeEntity.lunch,
                quantityTextController: TextEditingController(text: '100'),
                mealDetailBloc: bloc,
                selectedUnit: 'g',
                onQuantityOrUnitChanged: (_, _) {},
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> enterWeight(WidgetTester tester, String grams) async {
    await tester.enterText(find.byType(TextField).last, grams);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
  }

  testWidgets('weighing before then after logs the difference, once', (
    tester,
  ) async {
    await pumpSheet(tester);
    await tester.ensureVisible(find.text('Weigh Before and After'));
    await tester.tap(find.text('Weigh Before and After'));
    await tester.pumpAndSettle();
    await enterWeight(tester, '412');

    expect(logged, isEmpty);
    expect(store.all.single.beforeGrams, 412);
    // Home shows it waiting, and the food screen offers to finish it.
    expect(find.text('Ketchup'), findsOneWidget);
    final finish = find.text('Weigh After (412 g Before)');
    expect(finish, findsOneWidget);

    await tester.ensureVisible(finish);
    await tester.tap(finish);
    await tester.pumpAndSettle();
    await enterWeight(tester, '386,5');

    expect(logged, hasLength(1));
    expect(logged.single.unit, UnitDropdownItem.g.toString());
    expect(double.parse(logged.single.amount), 25.5);
    expect(logged.single.type, IntakeTypeEntity.lunch);
    expect(logged.single.name, 'Ketchup');
    expect(logged.single.day, DateTime(2026, 12, 24));
    expect(store.all, isEmpty);
  });

  testWidgets('an after-weight not below the before logs nothing', (
    tester,
  ) async {
    await pumpSheet(tester);
    await tester.ensureVisible(find.text('Weigh Before and After'));
    await tester.tap(find.text('Weigh Before and After'));
    await tester.pumpAndSettle();
    await enterWeight(tester, '400');

    final finish = find.text('Weigh After (400 g Before)');
    await tester.ensureVisible(finish);
    await tester.tap(finish);
    await tester.pumpAndSettle();
    await enterWeight(tester, '410');

    expect(logged, isEmpty);
    // Still waiting, so the right after-weight can be entered.
    expect(store.all.single.beforeGrams, 400);
  });

  testWidgets('the Home card finishes a weighing, and can cancel one', (
    tester,
  ) async {
    await pumpSheet(tester);
    await tester.ensureVisible(find.text('Weigh Before and After'));
    await tester.tap(find.text('Weigh Before and After'));
    await tester.pumpAndSettle();
    await enterWeight(tester, '412');

    await tester.tap(find.text('Ketchup'));
    await tester.pumpAndSettle();
    await enterWeight(tester, '396');
    expect(double.parse(logged.single.amount), 16);

    await tester.ensureVisible(find.text('Weigh Before and After'));
    await tester.tap(find.text('Weigh Before and After'));
    await tester.pumpAndSettle();
    await enterWeight(tester, '396');
    await tester.tap(find.byTooltip('Cancel weighing'));
    await tester.pumpAndSettle();
    expect(store.all, isEmpty);
    expect(logged, hasLength(1));
  });

  testWidgets('a weight that is not a number is not saved', (tester) async {
    await pumpSheet(tester);
    await tester.ensureVisible(find.text('Weigh Before and After'));
    await tester.tap(find.text('Weigh Before and After'));
    await tester.pumpAndSettle();
    await enterWeight(tester, '0');
    expect(find.text('Enter the weight in grams'), findsOneWidget);
    expect(store.all, isEmpty);
  });

  testWidgets('saving the before-weight closes the food screen', (
    tester,
  ) async {
    final bloc = _RecordingBloc(logged);
    addTearDown(bloc.close);
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [S.delegate],
        supportedLocales: S.supportedLocales,
        home: const Scaffold(body: Text('Home')),
      ),
    );
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          body: ListView(
            children: [
              MealDetailBottomSheet(
                product: _ketchup,
                day: DateTime(2026, 12, 24),
                intakeTypeEntity: IntakeTypeEntity.lunch,
                quantityTextController: TextEditingController(text: '100'),
                mealDetailBloc: bloc,
                selectedUnit: 'g',
                onQuantityOrUnitChanged: (_, _) {},
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Weigh Before and After'));
    await tester.tap(find.text('Weigh Before and After'));
    await tester.pumpAndSettle();
    await enterWeight(tester, '412');

    expect(find.text('Weigh Before and After'), findsNothing);
    expect(find.text('Home'), findsOneWidget);
    expect(store.all.single.beforeGrams, 412);
  });
}
