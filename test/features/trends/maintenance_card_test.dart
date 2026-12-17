import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/domain/entity/app_theme_entity.dart';
import 'package:opennutritracker/core/domain/entity/config_entity.dart';
import 'package:opennutritracker/core/domain/entity/tracked_day_entity.dart';
import 'package:opennutritracker/core/domain/entity/weight_log_entity.dart';
import 'package:opennutritracker/core/domain/usecase/add_config_usecase.dart';
import 'package:opennutritracker/core/domain/entity/kcal_goal_breakdown_entity.dart';
import 'package:opennutritracker/core/domain/usecase/get_config_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_kcal_goal_breakdown_usecase.dart';
import 'package:opennutritracker/core/utils/energy_unit_provider.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/trends/presentation/maintenance_card.dart';
import 'package:opennutritracker/features/trends/presentation/trends_calc.dart';
import 'package:opennutritracker/generated/l10n.dart';
import 'package:provider/provider.dart';

import '../../helpers/fake_reload_blocs.dart';

class _Config extends Fake implements GetConfigUsecase, AddConfigUsecase {
  double? adjustment = -200;
  double? locked;
  DateTime? lastApplied;
  bool suggestions = true;
  DateTime? from;
  final adjustments = <double>[];
  final locks = <double?>[];

  @override
  Future<ConfigEntity> getConfig() async => ConfigEntity(
    true,
    true,
    false,
    AppThemeEntity.system,
    userKcalAdjustment: adjustment,
    lockedKcalGoal: locked,
    lastKcalSuggestionApplied: lastApplied,
    kcalSuggestions: suggestions,
    maintenanceFrom: from,
  );

  @override
  Future<void> setConfigKcalAdjustment(double kcal) async {
    adjustments.add(kcal);
    adjustment = kcal;
  }

  @override
  Future<void> setConfigLockedKcalGoal(double? kcal) async {
    locks.add(kcal);
    locked = kcal;
  }

  @override
  Future<void> setConfigLastKcalSuggestionApplied(DateTime? at) async =>
      lastApplied = at;
}

/// The formula says 2,300 and the goal is 2,300: a plan of 0.
class _Breakdown extends Fake implements KcalGoalBreakdownEntity {
  final double total;
  final double formula;
  final double adjustment;
  _Breakdown({this.total = 2300, this.formula = 2300, this.adjustment = 0});
  @override
  double get tdeeKcal => formula;
  @override
  double get effectiveAdjustmentKcal => adjustment;
  @override
  double get activityKcal => 0;
  @override
  double get totalKcalGoal => total;
}

class _BreakdownUsecase extends Fake implements GetKcalGoalBreakdownUsecase {
  _Breakdown breakdown = _Breakdown();
  @override
  Future<KcalGoalBreakdownEntity> getBreakdown() async => breakdown;
}

Future<void> _pump(
  WidgetTester tester, {
  required List<TrackedDayEntity> days,
  required List<WeightLogEntity> weights,
}) async {
  await tester.pumpWidget(
    ChangeNotifierProvider(
      create: (_) => EnergyUnitProvider(usesKilojoules: false),
      child: MaterialApp(
        localizationsDelegates: const [
          S.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: S.supportedLocales,
        home: Scaffold(
          body: ListView(
            children: [MaintenanceCard(days: days, weights: weights)],
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  late _Config config;
  final last = trendsEndDay();
  DateTime back(int i) => DateTime(last.year, last.month, last.day - i);

  // Eating 2,000 a day for 4 weeks while the weight held: maintenance is
  // 2,000, and a goal of 2,300 is 300 over a plan of 0.
  final days = [
    for (var i = 0; i < 28; i++)
      TrackedDayEntity(day: back(i), calorieGoal: 2300, caloriesTracked: 2000),
  ];
  final weights = [
    for (var i = 0; i < 28; i++) WeightLogEntity(date: back(i), weightKg: 80),
  ];

  late ReloadRecorder reloads;
  late _BreakdownUsecase breakdowns;

  setUp(() {
    reloads = ReloadRecorder()..register();
    config = _Config();
    locator.registerSingleton<GetConfigUsecase>(config);
    locator.registerSingleton<AddConfigUsecase>(config);
    breakdowns = _BreakdownUsecase();
    locator.registerSingleton<GetKcalGoalBreakdownUsecase>(breakdowns);
  });
  tearDown(() async => locator.reset());

  testWidgets('shows maintenance and applies a capped change once', (
    tester,
  ) async {
    await _pump(tester, days: days, weights: weights);
    expect(find.text('~2,000 kcal a day'), findsOneWidget);
    expect(find.text('Suggested Goal Change'), findsOneWidget);
    // Spelled out: what the plan needs, what the goal was, the change.
    expect(
      find.text('Your goal is 300 kcal a day above what your plan needs.'),
      findsOneWidget,
    );
    expect(find.text('Goal Your Plan Needs'), findsOneWidget);
    expect(find.text('Lower the daily goal by 150 kcal?'), findsOneWidget);
    expect(find.textContaining('At most 150 kcal at a time'), findsOneWidget);

    await tester.tap(find.bySemanticsIdentifier('maintenance-apply'));
    await tester.pumpAndSettle();

    // -300 wanted, -150 at most in one go.
    expect(config.adjustments, [-350]);
    expect(config.locks, isEmpty);
    expect(config.lastApplied, isNotNull);
    expect(reloads.trendsReloaded, isTrue);
    // Not offered again within the week.
    expect(find.text('Suggested Goal Change'), findsNothing);
  });

  testWidgets('a locked goal moves the lock', (tester) async {
    config.locked = 2300;
    await _pump(tester, days: days, weights: weights);
    await tester.tap(find.bySemanticsIdentifier('maintenance-apply'));
    await tester.pumpAndSettle();
    expect(config.locks, [2150]);
    expect(config.adjustments, isEmpty);
  });

  testWidgets('thin logs say what is missing', (tester) async {
    await _pump(tester, days: days.take(5).toList(), weights: weights);
    expect(find.textContaining('Log 9 more days'), findsOneWidget);
    expect(find.text('Suggested Goal Change'), findsNothing);
  });

  testWidgets('turned off in Settings: maintenance, no suggestion', (
    tester,
  ) async {
    config.suggestions = false;
    await _pump(tester, days: days, weights: weights);
    expect(find.text('~2,000 kcal a day'), findsOneWidget);
    expect(find.text('Suggested Goal Change'), findsNothing);
    expect(find.bySemanticsIdentifier('maintenance-apply'), findsNothing);
    expect(find.textContaining('Nothing to change'), findsNothing);
  });

  testWidgets('a goal close to what the plan needs: says so, no Apply', (
    tester,
  ) async {
    // Maintenance 2,000 from the logs; the formula 2,050 and the goal
    // 1,900, a plan of -150: 1,850 needed, 50 off the goal now.
    breakdowns.breakdown = _Breakdown(
      total: 1900,
      formula: 2050,
      adjustment: -150,
    );
    await _pump(tester, days: days, weights: weights);
    expect(find.text('Suggested Goal Change'), findsNothing);
    expect(
      find.text(
        'Your goal of 1,900 kcal is within 100 kcal of the 1,850 kcal your '
        'plan needs. Nothing to change.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('maintaining, with the goal moved below the formula by hand: '
      'no plan to lose, so nothing to change', (tester) async {
    // The formula says 2,185 but the user set 2,000 to maintain, which the
    // logs confirm. That gap is not a deficit the plan asked for.
    breakdowns.breakdown = _Breakdown(total: 2000, formula: 2185);
    await _pump(tester, days: days, weights: weights);
    expect(find.text('Suggested Goal Change'), findsNothing);
    expect(
      find.text(
        'Your goal of 2,000 kcal is within 100 kcal of the 2,000 kcal your '
        'plan needs. Nothing to change.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('a start day in Settings: counted from it, and said so', (
    tester,
  ) async {
    config.from = back(15);
    await _pump(tester, days: days, weights: weights);
    expect(find.text('~2,000 kcal a day'), findsOneWidget);
    expect(find.textContaining('From 16 logged days'), findsOneWidget);
    expect(find.textContaining('Counting from'), findsOneWidget);
  });

  testWidgets('a start day too recent: says when it will be ready', (
    tester,
  ) async {
    config.from = back(5);
    await _pump(tester, days: days, weights: weights);
    expect(find.textContaining('It needs 2 weeks of logs'), findsOneWidget);
    expect(find.text('Suggested Goal Change'), findsNothing);
  });
}
