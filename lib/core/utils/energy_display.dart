import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';
import 'package:opennutritracker/core/utils/calc/unit_calc.dart';
import 'package:opennutritracker/core/utils/energy_unit_provider.dart';
import 'package:opennutritracker/generated/l10n.dart';
import 'package:provider/provider.dart';

/// Display-layer helpers for rendering energy values in either kcal or
/// kJ, depending on the user's setting (#177). Internal storage stays
/// in kcal everywhere — these helpers only translate at the point
/// values are shown.
class EnergyDisplay {
  /// Returns the localised energy unit suffix ("kcal" or "kJ").
  static String unitLabel(BuildContext context) {
    final useKj = context.watch<EnergyUnitProvider?>()?.usesKilojoules ?? false;
    return useKj ? S.of(context).kjLabel : S.of(context).kcalLabel;
  }

  /// Same as [unitLabel] but reads the provider without subscribing —
  /// safe to call from event handlers that don't need to rebuild on
  /// change.
  static String unitLabelStatic(BuildContext context) {
    final useKj =
        Provider.of<EnergyUnitProvider>(context, listen: false).usesKilojoules;
    return useKj ? S.of(context).kjLabel : S.of(context).kcalLabel;
  }

  /// Convert a stored kcal value into the display value for the
  /// currently-selected unit.
  static double convert(BuildContext context, double kcal) {
    final useKj = context.watch<EnergyUnitProvider?>()?.usesKilojoules ?? false;
    return useKj ? UnitCalc.kcalToKj(kcal) : kcal;
  }

  /// Format a stored kcal value as a whole number in the currently-selected
  /// unit (without the unit suffix), grouped as every screen writes it:
  /// "2,150".
  static String formatValue(BuildContext context, double kcal) {
    return _number(context).format(convert(context, kcal).round());
  }

  /// For a translated text with "kcal" written into it: puts "kJ" there when
  /// that is the user's unit. The numbers in it are the caller's to convert.
  static String withUnit(BuildContext context, String text) =>
      text.replaceFirst(S.of(context).kcalLabel, unitLabel(context));

  static NumberFormat _number(BuildContext context) =>
      NumberFormat.decimalPattern(Localizations.localeOf(context).toString());

  /// For a translated explanation with energy amounts written into it
  /// ("1 kg stores about 7,700 kcal"): rewrites the amounts, and any "kcal"
  /// on its own, in the user's unit. With [rounded], large amounts that were
  /// round in kcal stay round in kJ.
  static String inText(
    BuildContext context,
    String text, {
    bool rounded = false,
  }) {
    final useKj = context.watch<EnergyUnitProvider?>()?.usesKilojoules ?? false;
    final s = S.of(context);
    // Chinese texts write 千卡 where the label is 卡路里.
    final word = '(?:${RegExp.escape(s.kcalLabel)}|kcal|千卡)';
    final amounts = text.replaceAllMapped(
      RegExp(
        '(\\d{1,3}(?:[.,\u00a0\u202f ]\\d{3})+|\\d+)(\\s?)($word)',
        caseSensitive: false,
      ),
      (m) {
        final kcal = int.parse(m[1]!.replaceAll(RegExp(r'\D'), ''));
        if (!useKj) return '${_number(context).format(kcal)}${m[2]}${m[3]}';
        final kj = UnitCalc.kcalToKj(kcal.toDouble());
        final shown = kcal < 100
            // Energy per gram: 16.74, 37.66.
            ? double.parse(kj.toStringAsFixed(2))
            : rounded && kcal >= 500
            ? (kj / 100).round() * 100
            : kj.round();
        return '${_number(context).format(shown)}${m[2]}${s.kjLabel}';
      },
    );
    if (!useKj) return amounts;
    return amounts.replaceAll(RegExp(word, caseSensitive: false), s.kjLabel);
  }

  /// Convenience: format a stored kcal value as `"<value> <unit>"`.
  static String formatWithUnit(BuildContext context, double kcal) {
    return '${formatValue(context, kcal)} ${unitLabel(context)}';
  }
}
