import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/utils/energy_display.dart';
import 'package:opennutritracker/core/utils/energy_unit_provider.dart';
import 'package:opennutritracker/core/utils/water_display.dart';
import 'package:opennutritracker/generated/l10n.dart';
import 'package:provider/provider.dart';

Future<T> _with<T>(
  WidgetTester tester,
  T Function(BuildContext) read, {
  bool kj = false,
  bool flOz = false,
  String locale = 'en',
}) async {
  late T result;
  await tester.pumpWidget(
    ChangeNotifierProvider(
      key: UniqueKey(),
      create: (_) =>
          EnergyUnitProvider(usesKilojoules: kj, usesFluidOunces: flOz),
      child: MaterialApp(
        locale: Locale(locale),
        localizationsDelegates: const [
          S.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: S.supportedLocales,
        home: Builder(
          builder: (context) {
            result = read(context);
            return const SizedBox();
          },
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return result;
}

void main() {
  testWidgets('calories are grouped the way the language writes them', (
    tester,
  ) async {
    String read(BuildContext c) => EnergyDisplay.formatWithUnit(c, 2150);
    expect(await _with(tester, read), '2,150 kcal');
    expect(await _with(tester, read, kj: true), '8,996 kJ');
    expect(await _with(tester, read, locale: 'de'), '2.150 kcal');
  });

  testWidgets('amounts inside explanations follow the unit', (tester) async {
    String weekly(BuildContext c) => EnergyDisplay.inText(
      c,
      S.of(c).kcalGoalInfoAdjustmentExplanationWeekly,
      rounded: true,
    );
    final kcal = await _with(tester, weekly);
    expect(kcal, contains('about 7,700 kcal'));
    final kj = await _with(tester, weekly, kj: true);
    expect(kj, contains('1 kg of body fat stores about 32,200 kJ'));
    expect(kj, contains('about 4,600 kJ per day'));
    expect(kj, isNot(contains('kcal')));
    String lb(BuildContext c) => EnergyDisplay.inText(
      c,
      S.of(c).kcalGoalInfoAdjustmentExplanationWeeklyLb,
      rounded: true,
    );
    final lbKj = await _with(tester, lb, kj: true);
    expect(lbKj, contains('about 14,600 kJ'));
    expect(lbKj, contains('about 2,100 kJ per day'));
    final de = await _with(tester, weekly, kj: true, locale: 'de');
    expect(de, contains('32.200 kJ'));
    expect(de, isNot(contains('kcal')));

    String flat(BuildContext c) =>
        EnergyDisplay.inText(c, S.of(c).kcalGoalInfoAdjustmentExplanationFlat);
    expect(await _with(tester, flat, kj: true), contains('−2,092 kJ to lose'));

    String macros(BuildContext c) =>
        EnergyDisplay.inText(c, S.of(c).kcalGoalInfoMacroExplanation);
    expect(await _with(tester, macros), contains('protein provide 4 kcal'));
    final macrosKj = await _with(tester, macros, kj: true);
    expect(macrosKj, contains('16.74 kJ per gram, fat 37.66 kJ per gram'));
    expect(macrosKj, contains('60 % carbs'));

    String low(BuildContext c) =>
        EnergyDisplay.inText(c, S.of(c).lowKcalWarningBody(1200));
    expect(await _with(tester, low), contains('fewer than 1,200 kcal'));
    expect(await _with(tester, low, kj: true), contains('5,021 kJ'));
  });

  testWidgets('no language keeps kcal in a kJ explanation', (tester) async {
    for (final locale in S.supportedLocales) {
      final texts = await _with(
        tester,
        (c) => [
          for (final t in [
            S.of(c).kcalGoalInfoAdjustmentExplanationWeekly,
            S.of(c).kcalGoalInfoAdjustmentExplanationFlat,
            S.of(c).kcalGoalInfoMacroExplanation,
            S.of(c).lowKcalWarningBody(1500),
            S.of(c).settingsPerMealKcalShareLabel,
          ])
            EnergyDisplay.inText(c, t),
        ],
        kj: true,
        locale: locale.languageCode,
      );
      for (final t in texts) {
        expect(
          t,
          isNot(matches(RegExp('kcal|ккал|千卡|卡路里', caseSensitive: false))),
          reason: '$locale: $t',
        );
      }
    }
  });

  testWidgets('water follows the food units', (tester) async {
    String read(BuildContext c) => WaterDisplay.formatWithUnit(c, 2500);
    expect(await _with(tester, read), '2,500 ml');
    expect(await _with(tester, read, flOz: true), '85 fl.oz');
    String add(BuildContext c) =>
        WaterDisplay.withUnit(c, S.of(c).logWaterAmountLabel(8));
    expect(await _with(tester, add), 'Add 8 ml');
    expect(await _with(tester, add, flOz: true), 'Add 8 fl.oz');
    expect(await _with(tester, add, flOz: true, locale: 'ru'), isNot(contains('мл')));
  });
}
