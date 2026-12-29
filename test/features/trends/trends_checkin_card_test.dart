import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/domain/entity/body_weight_unit_entity.dart';
import 'package:opennutritracker/core/domain/entity/tracked_day_entity.dart';
import 'package:opennutritracker/core/domain/entity/weight_log_entity.dart';
import 'package:opennutritracker/core/domain/usecase/get_config_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_tracked_day_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_user_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_water_intake_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_weight_log_usecase.dart';
import 'package:opennutritracker/core/utils/energy_unit_provider.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/trends/presentation/bloc/trends_bloc.dart';
import 'package:opennutritracker/features/trends/presentation/trends_calc.dart';
import 'package:opennutritracker/features/trends/presentation/trends_page.dart';
import 'package:opennutritracker/generated/l10n.dart';
import 'package:provider/provider.dart';

class _FakeGetTrackedDayUsecase extends Fake implements GetTrackedDayUsecase {}

class _FakeGetWeightLogUsecase extends Fake implements GetWeightLogUsecase {}

class _FakeGetUserUsecase extends Fake implements GetUserUsecase {}

class _FakeGetConfigUsecase extends Fake implements GetConfigUsecase {}

class _FakeGetWaterIntakeUsecase extends Fake
    implements GetWaterIntakeUsecase {}

class _SeededTrendsBloc extends TrendsBloc {
  _SeededTrendsBloc(TrendsLoaded seeded)
    : super(
        _FakeGetTrackedDayUsecase(),
        _FakeGetWeightLogUsecase(),
        _FakeGetUserUsecase(),
        _FakeGetConfigUsecase(),
        _FakeGetWaterIntakeUsecase(),
      ) {
    emit(seeded);
  }

  @override
  void add(TrendsEvent event) {}
}

Future<void> _pump(WidgetTester tester, TrendsLoaded state) async {
  tester.view.physicalSize = const Size(2400, 12000);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  locator.registerSingleton<TrendsBloc>(_SeededTrendsBloc(state));
  await tester.pumpWidget(
    ChangeNotifierProvider(
      create: (_) => EnergyUnitProvider(usesKilojoules: false),
      child: const MaterialApp(
        localizationsDelegates: [
          S.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: S.supportedLocales,
        home: Scaffold(body: TrendsPage()),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  tearDown(() async => locator.reset());

  // Last week, Monday to Sunday: all of it finished whatever today is.
  final now = DateTime.now();
  final monday = weekStartOf(DateTime(now.year, now.month, now.day - 7));
  DateTime d(int i) => DateTime(monday.year, monday.month, monday.day + i);

  TrendsLoaded state({bool trackSteps = true}) => TrendsLoaded(
    rangeDays: 7,
    windowDays: 7,
    days: const [],
    priorWeek: const [],
    weight: [
      for (var i = 0; i < 5; i++)
        WeightLogEntity(date: d(i), weightKg: 80 - i * 0.1),
    ],
    bodyWeightUnit: BodyWeightUnit.kg,
    targetWeightKg: null,
    waterByDay: const {},
    waterGoalMl: 0,
    summaryDays: [
      for (var i = 0; i < 7; i++)
        TrackedDayEntity(
          day: d(i),
          calorieGoal: 2300,
          caloriesTracked: 2250,
          proteinTracked: 160,
        ),
    ],
    stepsByDay: {d(0): 9000, d(1): 11000},
    trackSteps: trackSteps,
    foodGramsByDay: {d(0): 1500, d(1): 2100},
  );

  testWidgets('last week: weight, calories, protein per kg and steps', (
    tester,
  ) async {
    await _pump(tester, state());
    final card = find.bySemanticsIdentifier('trends-checkin');
    expect(card, findsOneWidget);
    Finder inCard(String text) =>
        find.descendant(of: card, matching: find.text(text));
    expect(inCard('Last Week'), findsOneWidget);
    expect(inCard('7/7 Logged · 5/7 Weighed'), findsOneWidget);
    expect(inCard('79.8 kg'), findsOneWidget);
    expect(inCard('2,250 kcal'), findsOneWidget);
    expect(inCard('160 g'), findsOneWidget);
    expect(inCard('2.0 g/kg'), findsOneWidget);
    // Two days of steps: shown, but faded.
    expect(inCard('10,000'), findsOneWidget);
  });

  testWidgets('steps are left out when not tracked', (tester) async {
    await _pump(tester, state(trackSteps: false));
    final card = find.bySemanticsIdentifier('trends-checkin');
    expect(
      find.descendant(of: card, matching: find.text('10,000')),
      findsNothing,
    );
  });

  testWidgets('a week row opens that week', (tester) async {
    await _pump(tester, state());
    final row = find.descendant(
      of: find.bySemanticsIdentifier('trends-checkin'),
      matching: find.text('Last Week'),
    );
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar, 'Last Week'), findsOneWidget);
    expect(find.text('Avg Steps'), findsOneWidget);
  });

  testWidgets('Monthly groups by month', (tester) async {
    await _pump(tester, state());
    await tester.tap(
      find.descendant(
        of: find.bySemanticsIdentifier('trends-checkin'),
        matching: find.text('Monthly'),
      ),
    );
    await tester.pump();
    expect(find.text('Monthly Check-in'), findsOneWidget);
  });

  testWidgets(
    'food weight shows in Trends, Summary, the check-in and the week',
    (tester) async {
      await _pump(tester, state());
      final card = find.bySemanticsIdentifier('trends-checkin');
      expect(
        find.descendant(of: card, matching: find.text('1,800 g')),
        findsOneWidget,
      );
      expect(find.bySemanticsIdentifier('trends-food-weight'), findsOneWidget);
      await tester.tap(
        find.descendant(of: card, matching: find.text('Last Week')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Avg Food Weight'), findsOneWidget);
      expect(find.text('2,100 g'), findsOneWidget); // the day's own line
    },
  );
}
