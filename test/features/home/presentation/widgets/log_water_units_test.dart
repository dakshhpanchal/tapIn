import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/utils/energy_unit_provider.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/home/presentation/bloc/home_bloc.dart';
import 'package:opennutritracker/features/home/presentation/widgets/log_water_dialog.dart';
import 'package:opennutritracker/features/home/presentation/widgets/quick_water_widget.dart';
import 'package:opennutritracker/generated/l10n.dart';
import 'package:provider/provider.dart';

import '../../../../helpers/test_l10n.dart';

class _FakeHomeBloc extends Fake implements HomeBloc {
  final logged = <int>[];

  @override
  Future<void> addWaterIntake(int amountMl) async => logged.add(amountMl);
}

Widget _app(Widget child, {required bool flOz}) => ChangeNotifierProvider(
  create: (_) => EnergyUnitProvider(usesFluidOunces: flOz),
  child: MaterialApp(
    localizationsDelegates: const [S.delegate],
    supportedLocales: S.supportedLocales,
    home: Scaffold(body: child),
  ),
);

void main() {
  late _FakeHomeBloc home;
  setUp(() {
    home = _FakeHomeBloc();
    locator.registerSingleton<HomeBloc>(home);
  });
  tearDown(() async => locator.reset());

  testWidgets('the chip writes water like Trends does', (tester) async {
    const chip = QuickWaterWidget(waterMlToday: 1200, waterGoalMl: 2500);
    await tester.pumpWidget(_app(chip, flOz: false));
    expect(find.text('1,200 / 2,500 ml'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(_app(chip, flOz: true));
    expect(find.text('41 / 85 fl.oz'), findsOneWidget);
  });

  testWidgets('ml: a glass is 250 ml', (tester) async {
    await tester.pumpWidget(_app(const LogWaterDialog(), flOz: false));
    expect(find.text('Add 250 ml'), findsOneWidget);
    await tester.tap(find.text(l10nEn.dialogOKLabel));
    await tester.pumpAndSettle();
    expect(home.logged, [250]);
  });

  testWidgets('fl oz: a cup is 8, stored in ml', (tester) async {
    await tester.pumpWidget(_app(const LogWaterDialog(), flOz: true));
    expect(find.text('Add 8 fl.oz'), findsOneWidget);
    final slider = tester.widget<Slider>(find.byType(Slider));
    expect(slider.max, 34);
    slider.onChanged!(16);
    await tester.pump();
    expect(find.text('Add 16 fl.oz'), findsOneWidget);
    await tester.tap(find.text(l10nEn.dialogOKLabel));
    await tester.pumpAndSettle();
    expect(home.logged, [473]);
  });
}
