import 'package:opennutritracker/core/domain/entity/body_weight_unit_entity.dart';
import 'package:opennutritracker/core/utils/calc/unit_calc.dart';
import 'package:opennutritracker/generated/l10n.dart';

/// Up to two decimals, as weights are entered, without trailing zeros:
/// 72.45, 72.5, 72.
///
/// [decimals] is 1 for a weight worked out rather than entered.
String formatProfileWeight(double weight, {int decimals = 2}) => weight
    .toStringAsFixed(decimals)
    .replaceFirst(RegExp(r'0+$'), '')
    .replaceFirst(RegExp(r'\.$'), '');

/// Formats a stored centimetre height for display. Imperial reads as
/// "5 ft 9 in" rather than decimal feet, the way people actually say it.
/// Labels are passed in so this stays a pure, testable function.
String formatHeight(
  double cm,
  bool imperial, {
  required String cmLabel,
  required String ftLabel,
  required String inLabel,
}) {
  if (!imperial) {
    return '${cm.round()} $cmLabel';
  }
  final (feet, inches) = UnitCalc.cmToFeetInches(cm);
  return '$feet $ftLabel $inches $inLabel';
}

/// Formats a stored kilogram weight for display in the user's chosen body
/// weight unit, returning the full unit-suffixed string so callers don't have
/// to hand-assemble `'$value $unit'`. Stones are shown as "11 st 5.2 lb".
///
/// Labels are passed in (rather than reading from `BuildContext`) so this stays
/// a pure function that unit tests can exercise without a widget tree.
String formatBodyWeight(
  double weightKg,
  BodyWeightUnit unit, {
  required String kgLabel,
  required String lbLabel,
  required String stLabel,
  int decimals = 2,
}) {
  switch (unit) {
    case BodyWeightUnit.kg:
      return '${formatProfileWeight(weightKg, decimals: decimals)} $kgLabel';
    case BodyWeightUnit.lb:
      return '${formatProfileWeight(UnitCalc.kgToLbs(weightKg), decimals: decimals)} $lbLabel';
    case BodyWeightUnit.st:
      // Two decimals, as formatProfileWeight prints them.
      final (stones, pounds) = UnitCalc.kgToStLb(
        weightKg,
        poundsDecimals: decimals,
      );
      return '$stones $stLabel ${formatProfileWeight(pounds, decimals: decimals)} $lbLabel';
  }
}

/// A weight on a page that explains a calculation: the user's unit, then the
/// kilograms the formula uses. "172.8 lbs (78.4 kg)", or "78.4 kg".
String explainedWeight(S s, double kg, BodyWeightUnit unit) {
  final metric = '${kg.toStringAsFixed(1)} ${s.kgLabel}';
  if (unit == BodyWeightUnit.kg) return metric;
  final shown = formatBodyWeight(
    kg,
    unit,
    kgLabel: s.kgLabel,
    lbLabel: s.lbsLabel,
    stLabel: s.stLabel,
    decimals: 1,
  );
  return '$shown ($metric)';
}

/// A height the same way: "5 ft 9 in (175 cm)", or "175 cm".
String explainedHeight(S s, double cm, bool imperial) {
  final metric = '${cm.toStringAsFixed(0)} ${s.cmLabel}';
  if (!imperial) return metric;
  final shown = formatHeight(
    cm,
    true,
    cmLabel: s.cmLabel,
    ftLabel: s.ftLabel,
    inLabel: s.inLabel,
  );
  return '$shown ($metric)';
}
