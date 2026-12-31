import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/domain/entity/body_weight_unit_entity.dart';
import 'package:opennutritracker/core/domain/entity/tracked_day_entity.dart';
import 'package:opennutritracker/core/domain/usecase/add_tracked_day_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_macro_goal_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_tracked_day_usecase.dart';
import 'package:opennutritracker/core/utils/energy_unit_provider.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/trends/presentation/week_detail_screen.dart';
import 'package:opennutritracker/generated/l10n.dart';
import 'package:provider/provider.dart';

import '../../helpers/fake_reload_blocs.dart';

final _dec3 = DateTime(2026, 12, 3);

TrackedDayEntity _day(double goal) => TrackedDayEntity(
  day: _dec3,
  calorieGoal: goal,
  caloriesTracked: 2312,
  carbsGoal: goal * 0.6 / 4,
  carbsTracked: 351,
  fatGoal: goal * 0.2 / 9,
  fatTracked: 51,
  proteinGoal: goal * 0.2 / 4,
  proteinTracked: 111,
);

class _Rows extends Fake implements AddTrackedDayUsecase {
  double? goal;
  double? carbs;
  @override
  Future<bool> hasTrackedDay(DateTime day) async => day == _dec3;
  @override
  Future<void> updateDayCalorieGoal(DateTime day, double calorieGoal) async =>
      goal = calorieGoal;
  @override
  Future<void> updateDayMacroGoals(
    DateTime day, {
    double? carbsGoal,
    double? fatGoal,
    double? proteinGoal,
  }) async => carbs = carbsGoal;
}

class _Macros extends Fake implements GetMacroGoalUsecase {
  @override
  Future<double> getCarbsGoal(double kcal) async => kcal * 0.6 / 4;
  @override
  Future<double> getFatsGoal(double kcal) async => kcal * 0.2 / 9;
  @override
  Future<double> getProteinsGoal(double kcal) async => kcal * 0.2 / 4;
}

class _Days extends Fake implements GetTrackedDayUsecase {
  _Days(this.rows);
  final _Rows rows;
  @override
  Future<TrackedDayEntity?> getTrackedDay(DateTime day) async =>
      _day(rows.goal ?? 2356);
}

void main() {
  late _Rows rows;
  setUp(() {
    rows = _Rows();
    ReloadRecorder().register();
    locator
      ..registerSingleton<AddTrackedDayUsecase>(rows)
      ..registerSingleton<GetMacroGoalUsecase>(_Macros())
      ..registerSingleton<GetTrackedDayUsecase>(_Days(rows));
  });
  tearDown(() async => locator.reset());

  testWidgets('a past day\'s goal is changed, with its macros', (tester) async {
    tester.view.physicalSize = const Size(1080, 12000);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => EnergyUnitProvider(usesKilojoules: false),
        child: MaterialApp(
          localizationsDelegates: const [S.delegate],
          home: WeekDetailScreen(
            monday: DateTime(2026, 11, 30),
            end: _dec3,
            days: [_day(2356)],
            weights: const [],
            waterByDay: const {},
            trackWater: false,
            bodyWeightUnit: BodyWeightUnit.kg,
            workouts: const [],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('2,356 kcal'), findsOneWidget);
    // Only a day with a row can be edited.
    expect(find.byTooltip('Edit Goal'), findsOneWidget);
    await tester.tap(find.byTooltip('Edit Goal'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '2350');
    await tester.tap(find.bySemanticsIdentifier('week-goal-save'));
    await tester.pumpAndSettle();
    expect(rows.goal, 2350);
    expect(rows.carbs, closeTo(2350 * 0.6 / 4, 1e-9));
    expect(find.text('2,350 kcal'), findsOneWidget);
    expect(find.text('2,312 kcal · −38\u00a0kcal'), findsOneWidget);
  });
}
