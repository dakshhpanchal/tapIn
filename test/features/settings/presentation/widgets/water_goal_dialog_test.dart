import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/domain/entity/user_entity.dart';
import 'package:opennutritracker/core/domain/usecase/get_user_usecase.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/home/presentation/bloc/home_bloc.dart';
import 'package:opennutritracker/features/profile/presentation/bloc/profile_bloc.dart';
import 'package:opennutritracker/features/settings/presentation/bloc/settings_bloc.dart';
import 'package:opennutritracker/features/settings/presentation/widgets/water_goal_dialog.dart';
import 'package:opennutritracker/generated/l10n.dart';
import 'package:opennutritracker/core/utils/energy_unit_provider.dart';
import 'package:provider/provider.dart';

import '../../../../fixture/user_entity_fixtures.dart';
import '../../../../helpers/fake_reload_blocs.dart';
import '../../../../helpers/test_l10n.dart';

class _FakeSettingsBloc extends Fake implements SettingsBloc {
  final List<String> calls;
  int? savedMl;

  _FakeSettingsBloc(this.calls);

  @override
  Future<int?> getDailyWaterGoalMl() async => 1500;

  @override
  Future<void> setDailyWaterGoalMl(int goalMl) async {
    await Future<void>.delayed(Duration.zero);
    savedMl = goalMl;
    calls.add('setDailyWaterGoalMl');
  }
}

class _FakeGetUserUsecase extends Fake implements GetUserUsecase {
  @override
  Future<UserEntity> getUserData() async =>
      UserEntityFixtures.youngSedentaryMaleWantingToMaintainWeight;
}

class _FakeProfileBloc extends Fake implements ProfileBloc {
  @override
  void add(ProfileEvent event) {}
}

class _FakeHomeBloc extends Fake implements HomeBloc {
  @override
  void add(HomeEvent event) {}
}

void main() {
  late ReloadRecorder recorder;

  setUp(() {
    recorder = ReloadRecorder()..register();
    locator.registerSingleton<GetUserUsecase>(_FakeGetUserUsecase());
    locator.registerSingleton<ProfileBloc>(_FakeProfileBloc());
  });

  tearDown(() async => locator.reset());

  testWidgets(
    'saving reloads Trends so its water card shows the new goal (#1359)',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: const [S.delegate],
          supportedLocales: S.supportedLocales,
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => WaterGoalDialog(
                    settingsBloc: _FakeSettingsBloc(recorder.log),
                    homeBloc: _FakeHomeBloc(),
                  ),
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      await tester.tap(find.text(l10nEn.dialogOKLabel));
      await tester.pumpAndSettle();

      expect(recorder.trendsReloaded, isTrue);
      expect(recorder.log.first, 'setDailyWaterGoalMl');
    },
  );

  Future<_FakeSettingsBloc> openInFlOz(WidgetTester tester) async {
    final bloc = _FakeSettingsBloc(recorder.log);
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => EnergyUnitProvider(usesFluidOunces: true),
        child: MaterialApp(
          localizationsDelegates: const [S.delegate],
          supportedLocales: S.supportedLocales,
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => WaterGoalDialog(
                    settingsBloc: bloc,
                    homeBloc: _FakeHomeBloc(),
                  ),
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    return bloc;
  }

  testWidgets('fl oz: saving untouched keeps the stored ml', (tester) async {
    final bloc = await openInFlOz(tester);
    expect(find.text('51'), findsOneWidget); // 1500 ml
    expect(find.text('fl.oz'), findsOneWidget);
    await tester.tap(find.text(l10nEn.dialogOKLabel));
    await tester.pumpAndSettle();
    expect(bloc.savedMl, 1500);
  });

  testWidgets('fl oz: a typed goal is stored in ml', (tester) async {
    final bloc = await openInFlOz(tester);
    await tester.enterText(find.byType(TextField), '64');
    await tester.tap(find.text(l10nEn.dialogOKLabel));
    await tester.pumpAndSettle();
    expect(bloc.savedMl, 1893);
  });
}
