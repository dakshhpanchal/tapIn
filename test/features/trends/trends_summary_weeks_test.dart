import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/domain/entity/body_weight_unit_entity.dart';
import 'package:opennutritracker/core/domain/entity/tracked_day_entity.dart';
import 'package:opennutritracker/core/domain/usecase/get_config_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_tracked_day_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_user_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_water_intake_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_weight_log_usecase.dart';
import 'package:opennutritracker/core/utils/energy_unit_provider.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/trends/presentation/bloc/trends_bloc.dart';
import 'package:opennutritracker/features/trends/presentation/trends_page.dart';
import 'package:opennutritracker/generated/l10n.dart';
import 'package:provider/provider.dart';

// #1362: the Trends calorie chart and its tooltip must follow the energy
// unit setting, as the rest of the app does.

class _FakeGetTrackedDayUsecase extends Fake implements GetTrackedDayUsecase {}

class _FakeGetWeightLogUsecase extends Fake implements GetWeightLogUsecase {}

class _FakeGetUserUsecase extends Fake implements GetUserUsecase {}

class _FakeGetConfigUsecase extends Fake implements GetConfigUsecase {}

class _FakeGetWaterIntakeUsecase extends Fake
    implements GetWaterIntakeUsecase {}

/// A TrendsBloc pinned to one loaded state: the page's LoadTrendsEvent is
/// ignored so the test controls exactly what the chart plots.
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

TrendsLoaded _seeded() {
  final now = DateTime.now();
  final yesterday = DateTime(now.year, now.month, now.day - 1);
  TrackedDayEntity day(DateTime d) =>
      TrackedDayEntity(day: d, calorieGoal: 2300, caloriesTracked: 2250);
  final threeWeeksBack = DateTime(
    yesterday.year,
    yesterday.month,
    yesterday.day - 21,
  );
  return TrendsLoaded(
    // 7d below: the range does not limit Summary.
    rangeDays: 7,
    windowDays: 7,
    days: [day(yesterday)],
    priorWeek: const [],
    weight: const [],
    bodyWeightUnit: BodyWeightUnit.kg,
    targetWeightKg: null,
    waterByDay: const {},
    waterGoalMl: 0,
    summaryDays: [day(threeWeeksBack), day(yesterday)],
  );
}

void main() {
  setUp(() {
    locator.registerSingleton<TrendsBloc>(_SeededTrendsBloc(_seeded()));
  });
  tearDown(() async => locator.reset());

  testWidgets('Week steps back past the range, to the first day logged', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(2400, 9000);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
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
    // Week first, and chosen to begin with: "This Week", or on a Monday,
    // when this week has no finished day yet, "Last Week".
    expect(
      find.textContaining(RegExp(r'Summary · (This|Last) Week')),
      findsOneWidget,
    );
    final weekX = tester.getCenter(find.text('Week')).dx;
    expect(weekX, lessThan(tester.getCenter(find.text('Last 7 Days')).dx));
    // The same height either way.
    double height() => tester
        .getSize(
          find
              .ancestor(
                of: find.bySemanticsIdentifier('trends-summary-period'),
                matching: find.byType(Column),
              )
              .first,
        )
        .height;
    final weekHeight = height();
    await tester.tap(find.text('Last 7 Days'));
    await tester.pump();
    final lastSevenHeight = height();
    expect(lastSevenHeight, weekHeight);
    await tester.tap(find.text('Week'));
    await tester.pump();
    var steps = 0;
    while (steps < 10) {
      final button = tester.widget<IconButton>(
        find.ancestor(
          of: find.byIcon(Icons.chevron_left_rounded),
          matching: find.byType(IconButton),
        ),
      );
      if (button.onPressed == null) break;
      await tester.tap(find.byIcon(Icons.chevron_left_rounded));
      await tester.pump();
      steps++;
    }
    // Three or four weeks back, depending on the weekday today; and no
    // further than the first week logged.
    expect(steps, inInclusiveRange(3, 4));
    expect(find.textContaining('Summary · This Week'), findsNothing);
  });

  testWidgets('Last 7 Days opens the last 7 days, under that name', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(2400, 9000);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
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
    await tester.tap(find.text('Last 7 Days'));
    await tester.pump();
    await tester.tap(find.bySemanticsIdentifier('trends-summary-open'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar, 'Last 7 Days'), findsOneWidget);
    // Seven days, from six before yesterday to yesterday.
    expect(find.text('Not Logged'), findsNWidgets(6));
  });

  testWidgets('the streak is not capped by the range picked', (tester) async {
    tester.view.physicalSize = const Size(2400, 9000);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final now = DateTime.now();
    final y = DateTime(now.year, now.month, now.day - 1);
    locator.unregister<TrendsBloc>();
    locator.registerSingleton<TrendsBloc>(
      _SeededTrendsBloc(
        TrendsLoaded(
          rangeDays: 7,
          windowDays: 7,
          days: const [],
          priorWeek: const [],
          weight: const [],
          bodyWeightUnit: BodyWeightUnit.kg,
          targetWeightKg: null,
          waterByDay: const {},
          waterGoalMl: 0,
          summaryDays: [
            for (var i = 0; i < 12; i++)
              TrackedDayEntity(
                day: DateTime(y.year, y.month, y.day - i),
                calorieGoal: 2000,
                caloriesTracked: 2000,
              ),
          ],
        ),
      ),
    );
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
    expect(find.text('12'), findsWidgets);
  });
}
