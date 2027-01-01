import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';
import 'package:opennutritracker/core/utils/calc/unit_calc.dart';
import 'package:opennutritracker/core/utils/energy_unit_provider.dart';
import 'package:opennutritracker/generated/l10n.dart';
import 'package:provider/provider.dart';

/// Shows water in millilitres or fluid ounces, following the food units
/// setting. Storage stays in ml.
class WaterDisplay {
  static bool usesFluidOunces(BuildContext context) =>
      context.watch<EnergyUnitProvider?>()?.usesFluidOunces ?? false;

  static String unitLabel(BuildContext context) => usesFluidOunces(context)
      ? S.of(context).flOzUnit
      : S.of(context).mlLabel;

  /// A stored ml amount as a whole number in the user's unit: "1,200", "41".
  static String formatValue(BuildContext context, num ml) => NumberFormat
      .decimalPattern(Localizations.localeOf(context).toString())
      .format(fromMl(ml, fluidOunces: usesFluidOunces(context)));

  static String formatWithUnit(BuildContext context, num ml) =>
      '${formatValue(context, ml)} ${unitLabel(context)}';

  /// For a translated text with "ml" written after its amounts: puts the
  /// user's unit there.
  static String withUnit(BuildContext context, String text) {
    if (!usesFluidOunces(context)) return text;
    final s = S.of(context);
    return text.replaceFirst(' ${s.mlLabel}', ' ${s.flOzUnit}');
  }

  static int fromMl(num ml, {required bool fluidOunces}) =>
      (fluidOunces ? UnitCalc.mlToFlOz(ml.toDouble()) : ml).round();

  static int toMl(num amount, {required bool fluidOunces}) =>
      (fluidOunces ? UnitCalc.flOzToMl(amount.toDouble()) : amount).round();
}
