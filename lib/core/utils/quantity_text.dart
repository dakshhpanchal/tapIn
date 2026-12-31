import 'package:opennutritracker/core/utils/calc/unit_calc.dart';

/// Converts the text of a quantity field between metric and imperial for a
/// [unit] of 'g' or 'ml'. Any other unit is left as it is. A field that is
/// empty stays empty, so no quantity is not saved as a quantity of 0.
String quantityTextToImperial(String value, String unit) => _convert(value,
    unit, g: UnitCalc.gToOz, ml: UnitCalc.mlToFlOz);

String quantityTextToMetric(String value, String unit) => _convert(value, unit,
    g: UnitCalc.ozToG, ml: UnitCalc.flOzToMl);

String _convert(
  String value,
  String unit, {
  required double Function(double) g,
  required double Function(double) ml,
}) {
  final quantity = double.tryParse(value);
  if (quantity == null) return value;
  return switch (unit) {
    'g' => g(quantity).toStringAsFixed(2),
    'ml' => ml(quantity).toStringAsFixed(2),
    _ => value,
  };
}
