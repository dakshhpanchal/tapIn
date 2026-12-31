import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/domain/entity/body_weight_unit_entity.dart';
import 'package:opennutritracker/core/domain/entity/tracked_day_entity.dart';
import 'package:opennutritracker/core/domain/entity/weight_log_entity.dart';
import 'package:opennutritracker/core/utils/energy_unit_provider.dart';
import 'package:opennutritracker/features/gym/domain/gym_models.dart';
import 'package:opennutritracker/features/trends/presentation/week_detail_screen.dart';
import 'package:opennutritracker/generated/l10n.dart';
import 'package:provider/provider.dart';

TrackedDayEntity _day(int d, double kcal, double goal) => TrackedDayEntity(
  day: DateTime(2026, 11, d),
  calorieGoal: goal,
  caloriesTracked: kcal,
  carbsTracked: 300,
  fatTracked: 60,
  proteinTracked: 110,
);

void main() {
  testWidgets('a week, day by day', (tester) async {
    tester.view.physicalSize = const Size(1080, 12000);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => EnergyUnitProvider(usesKilojoules: false),
        child: MaterialApp(
          localizationsDelegates: const [S.delegate],
          home: WeekDetailScreen(
            monday: DateTime(2026, 11, 23),
            end: DateTime(2026, 11, 29),
            days: [
              _day(23, 2500, 2400),
              _day(24, 1900, 2400),
              _day(25, 2700, 2000),
              _day(26, 2299.4, 2300),
            ],
            weights: [
              WeightLogEntity(date: DateTime(2026, 11, 23), weightKg: 59.2),
              WeightLogEntity(date: DateTime(2026, 11, 27), weightKg: 58.95),
            ],
            waterByDay: {DateTime(2026, 11, 24): 2100},
            trackWater: true,
            bodyWeightUnit: BodyWeightUnit.kg,
            workouts: [
              WorkoutSession(
                id: 'w',
                name: 'Upper',
                startedAt: DateTime(2026, 11, 25, 18),
                endedAt: DateTime(2026, 11, 25, 19, 5),
                notes: '',
                exercises: const [],
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('On Target'), findsWidgets);
    expect(find.text('Under'), findsOneWidget);
    expect(find.text('Over'), findsOneWidget);
    expect(find.text('Not Logged'), findsNWidgets(3));
    // The difference of the numbers shown: 2,299 against 2,300.
    expect(find.text('2,299 kcal · −1\u00a0kcal'), findsOneWidget);
    expect(find.text('59.08 kg'), findsOneWidget, reason: 'avg weight');
    expect(find.text('-0.25 kg'), findsOneWidget, reason: 'change');
    expect(find.text('Upper · 65 min'), findsOneWidget);
    expect(find.text('2,100 ml'), findsWidgets);
  });
}
