import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/domain/entity/user_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_gender_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_pal_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_weight_goal_entity.dart';
import 'package:opennutritracker/core/utils/calc/calorie_goal_calc.dart';
import 'package:opennutritracker/core/utils/energy_unit_provider.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/home/presentation/bloc/home_bloc.dart';
import 'package:opennutritracker/features/profile/presentation/bloc/profile_bloc.dart';
import 'package:opennutritracker/features/settings/presentation/bloc/settings_bloc.dart';
import 'package:opennutritracker/features/settings/presentation/widgets/kcal_adjustment_dialog.dart';
import 'package:opennutritracker/generated/l10n.dart';
import 'package:provider/provider.dart';

import '../../../../helpers/fake_reload_blocs.dart';

final _user = UserEntity(
  birthday: DateTime(1998, 5, 1),
  heightCM: 178,
  weightKG: 72.45,
  gender: UserGenderEntity.male,
  goal: UserWeightGoalEntity.loseWeight,
  pal: UserPALEntity.values.first,
);

class _Settings extends Fake implements SettingsBloc {
  double adjustment = 0;
  double? locked;
  @override
  Future<double> getKcalAdjustment() async => adjustment;
  @override
  Future<double?> getLockedKcalGoal() async => locked;
  @override
  Future<void> setLockedKcalGoal(double? kcal) async => locked = kcal;
  @override
  Future<void> setKcalAdjustment(double kcal) async => adjustment = kcal;
  @override
  void add(SettingsEvent event) {}
  @override
  Future<void> updateTrackedDay(DateTime day) async {}
  @override
  Future<DateTime> getCurrentLogicalDay() async => DateTime(2026, 12, 4);
}

class _Profile extends Fake implements ProfileBloc {
  @override
  Future<UserEntity> getUser() async => _user;
}

class _Home extends Fake implements HomeBloc {
  @override
  void add(HomeEvent event) {}
}

void main() {
  // Save reloads the Diary and Trends through the locator.
  setUp(() => ReloadRecorder().register());
  tearDown(() async => locator.reset());

  final base = CalorieGoalCalc.getBaseKcalGoal(_user);

  Future<_Settings> open(WidgetTester tester, _Settings settings) async {
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => EnergyUnitProvider(usesKilojoules: false),
        child: MaterialApp(
          localizationsDelegates: const [S.delegate],
          home: Scaffold(
            body: KcalAdjustmentDialog(
              settingsBloc: settings,
              profileBloc: _Profile(),
              homeBloc: _Home(),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return settings;
  }

  testWidgets('a typed total sets the adjustment, beyond the slider too', (
    tester,
  ) async {
    final s = await open(tester, _Settings());
    expect(find.text('${base.round()}'), findsOneWidget);
    await tester.enterText(
      find.bySemanticsIdentifier('kcal-total-input').last,
      '${(base + 1500).round()}',
    );
    await tester.tap(find.bySemanticsIdentifier('kcal-adjustment-save'));
    await tester.pumpAndSettle();
    expect(s.adjustment, closeTo(1500, 1));
    expect(s.locked, isNull);
  });

  testWidgets('locking keeps the total', (tester) async {
    final s = await open(tester, _Settings());
    await tester.enterText(
      find.bySemanticsIdentifier('kcal-total-input').last,
      '2100',
    );
    await tester.tap(find.text('Lock Daily Total'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsIdentifier('kcal-adjustment-save'));
    await tester.pumpAndSettle();
    expect(s.locked, 2100);
  });

  testWidgets('locked, it opens at the locked total and can be let go', (
    tester,
  ) async {
    final s = await open(tester, _Settings()..locked = 2250);
    expect(find.text('2250'), findsOneWidget);
    await tester.tap(find.text('Lock Daily Total'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsIdentifier('kcal-adjustment-save'));
    await tester.pumpAndSettle();
    expect(s.locked, isNull);
    expect(s.adjustment, closeTo(2250 - base, 1));
  });
}
