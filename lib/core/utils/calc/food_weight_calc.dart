import 'package:intl/intl.dart';
import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/core/utils/calc/day_boundary_calc.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';

/// How much food was eaten by weight. Entries are stored in g or ml; drinks
/// are turned into grams with their density.

final _ml = RegExp(r'(\d+(?:[.,]\d+)?)\s*ml\b', caseSensitive: false);
final _g = RegExp(r'(\d+(?:[.,]\d+)?)\s*g\b', caseSensitive: false);

double? _num(RegExpMatch? m) =>
    m == null ? null : double.tryParse(m.group(1)!.replaceAll(',', '.'));

/// Grams per ml, first match wins. "milk" covers toned, skimmed, cow, etc.
const _densities = <(List<String>, double)>[
  (['honey'], 1.42),
  (['syrup', 'jaggery'], 1.3),
  (['condensed'], 1.3),
  (['oil', 'ghee'], 0.92),
  (['cream'], 1.0),
  (
    [
      'milk',
      'lassi',
      'buttermilk',
      'chaas',
      'curd',
      'dahi',
      'yogurt',
      'yoghurt',
      'kefir',
    ],
    1.03,
  ),
  (
    ['juice', 'cola', 'soda', 'soft drink', 'shake', 'smoothie', 'nectar'],
    1.04,
  ),
];

/// Grams per ml for [meal]: from its label when it gives both ("250 ml
/// (258 g)"), else from its name, else 1.
double densityOf(MealEntity meal) {
  final label = meal.servingSize;
  if (label != null) {
    final ml = _num(_ml.firstMatch(label));
    final g = _num(_g.firstMatch(label));
    if (ml != null && g != null && ml > 0) {
      final d = g / ml;
      // Anything outside this is a typo on the label, not a food.
      if (d >= 0.5 && d <= 2) return d;
    }
  }
  final name = (meal.name ?? '').toLowerCase();
  for (final (words, d) in _densities) {
    if (words.any(name.contains)) return d;
  }
  return 1;
}

/// Whether [intake] was logged by volume (ml), so its amount is millilitres.
bool isLoggedByVolume(IntakeEntity intake) {
  final unit = intake.unit.toLowerCase();
  if (MealEntity.liquidUnits.contains(unit) || unit == 'floz') return true;
  // A serving is stored in the food's own base unit.
  return unit == 'serving' && intake.meal.isLiquid;
}

/// The weight of [intake] in grams, or null when it has none: a Quick add is
/// only calories, not something that was weighed.
double? intakeGrams(IntakeEntity intake) {
  final amount = intake.amount;
  if (intake.meal.isQuickAdd || !amount.isFinite || amount <= 0) return null;
  return isLoggedByVolume(intake)
      ? intake.amount * densityOf(intake.meal)
      : intake.amount;
}

/// Grams eaten in [intakes] (entries without a weight are left out).
double totalGrams(Iterable<IntakeEntity> intakes) =>
    intakes.fold(0.0, (sum, i) => sum + (intakeGrams(i) ?? 0));

/// Grams eaten per day, keyed by the day each entry is filed under (with the
/// day-start offset), rounded to whole grams. Days with nothing weighed are
/// left out.
Map<DateTime, int> foodGramsByDay(
  Iterable<IntakeEntity> intakes,
  int? offsetTotalMinutes,
) {
  final sums = <DateTime, double>{};
  for (final i in intakes) {
    final g = intakeGrams(i);
    if (g == null) continue;
    final d = DayBoundaryCalc.dayLabelOf(i.dateTime, offsetTotalMinutes);
    final key = DateTime(d.year, d.month, d.day);
    sums[key] = (sums[key] ?? 0) + g;
  }
  return {
    for (final MapEntry(:key, :value) in sums.entries)
      if (value.round() > 0) key: value.round(),
  };
}

/// "1,240 g", with the locale's thousands separator.
String gramsText(num grams, String locale) =>
    '${NumberFormat.decimalPattern(locale).format(grams.round())} g';
