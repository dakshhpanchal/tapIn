import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/domain/entity/app_theme_entity.dart';
import 'package:opennutritracker/core/domain/entity/config_entity.dart';
import 'package:opennutritracker/core/domain/entity/tracked_day_entity.dart';
import 'package:opennutritracker/core/domain/entity/weight_log_entity.dart';
import 'package:opennutritracker/core/domain/usecase/add_config_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_config_usecase.dart';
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

  setUp(() {
    reloads = ReloadRecorder()..register();
    config = _Config();
    locator.registerSingleton<GetConfigUsecase>(config);
    locator.registerSingleton<AddConfigUsecase>(config);
  });
  tearDown(() async => locator.reset());

  testWidgets('shows maintenance and applies a capped change once', (
    tester,
  ) async {
    await _pump(tester, days: days, weights: weights);
    expect(find.text('~2,000 kcal a day'), findsOneWidget);
    expect(find.text('Suggested Goal Change'), findsOneWidget);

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
}
