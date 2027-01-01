import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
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

// Every chart on Trends names its days, at any range and text size.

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


TrendsLoaded _loaded(int range, {BodyWeightUnit unit = BodyWeightUnit.kg}) {
  final now = DateTime.now();
  DateTime day(int back) => DateTime(now.year, now.month, now.day - 1 - back);
  return TrendsLoaded(
    rangeDays: range,
    windowDays: range,
    days: [
      for (var i = 0; i < range; i++)
        TrackedDayEntity(
          day: day(i),
          calorieGoal: 2000,
          caloriesTracked: 1900,
          proteinTracked: 160,
          proteinGoal: 150,
        ),
    ],
    priorWeek: const [],
    weight: const [],
    bodyWeightUnit: unit,
    targetWeightKg: null,
    waterByDay: {for (var i = 0; i < range; i++) day(i): 2000},
    waterGoalMl: 2500,
    trackWater: true,
  );
}

Future<void> _pump(
  WidgetTester tester,
  int range, {
  double textScale = 1,
  bool flOz = false,
}) async {
  locator.registerSingleton<TrendsBloc>(_SeededTrendsBloc(_loaded(range)));
  // The test font is nearly twice as wide as the app's, so this is about a
  // small phone; tall enough to build every card.
  tester.view.physicalSize = const Size(560, 7000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ChangeNotifierProvider(
      create: (_) => EnergyUnitProvider(usesFluidOunces: flOz),
      child: MaterialApp(
        localizationsDelegates: const [
          S.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: S.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: const Scaffold(body: TrendsPage()),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  tearDown(() async => locator.reset());

  for (final range in [1, 7, 30, 90, 365, 1000]) {
    for (final scale in [1.0, 1.5]) {
      testWidgets('$range days at text size $scale: dates, none overlapping', (
        tester,
      ) async {
        await _pump(tester, range, textScale: scale);

        final now = DateTime.now();
        final format = range > 300 ? DateFormat.yMMM('en') : DateFormat.MMMd('en');
        final last = format.format(DateTime(now.year, now.month, now.day - 1));
        final first = format.format(
          DateTime(now.year, now.month, now.day - range),
        );
        // Under calories and under water.
        expect(find.text(last), findsAtLeastNWidgets(2));
        expect(find.text(first), findsAtLeastNWidgets(2));

        final bars = find.byType(BarChart);
        expect(bars, findsOneWidget);
        final labels = find.descendant(of: bars, matching: find.byType(Text));
        expect(labels, findsAtLeastNWidgets(1));
        final boxes = [
          for (final e in labels.evaluate())
            tester.getRect(find.byWidget(e.widget)),
        ]..sort((a, b) => a.left.compareTo(b.left));
        final card = tester.getRect(bars);
        for (var i = 0; i < boxes.length; i++) {
          expect(boxes[i].left, greaterThanOrEqualTo(card.left - 0.5));
          expect(boxes[i].right, lessThanOrEqualTo(card.right + 0.5));
          if (i > 0) expect(boxes[i].left, greaterThan(boxes[i - 1].right));
        }
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('the water card is in fluid ounces with imperial food units', (
    tester,
  ) async {
    await _pump(tester, 7, flOz: true);
    expect(find.text('68 / 85 fl.oz'), findsOneWidget);
    final chart = tester
        .widgetList<LineChart>(find.byType(LineChart))
        .elementAt(1);
    final bar = chart.data.lineBarsData.first;
    final tip = chart.data.lineTouchData.touchTooltipData.getTooltipItems([
      LineBarSpot(bar, 0, bar.spots.last),
    ]);
    expect(tip.single!.text, '68 fl.oz');
  });
}
