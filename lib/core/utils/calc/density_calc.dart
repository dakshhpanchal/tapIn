import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';

/// Densities, for turning a drink's weight into millilitres.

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
