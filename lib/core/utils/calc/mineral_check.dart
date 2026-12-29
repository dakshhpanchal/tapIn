import 'package:opennutritracker/features/add_meal/domain/entity/meal_nutriments_entity.dart';

/// A mineral in a food that is far above what foods contain, usually a label
/// typed in mg where g was asked (so a thousand times too much).
typedef MineralFlag = ({
  /// The `MealNutrimentsDBO` JSON field, e.g. "sodium100".
  String key,
  String name,

  /// mg per 100 g/ml.
  double value,
});

/// mg per 100 g above which a food is exceptionally high. Salty sauces and
/// pickles reach about 3,000 mg sodium; above that is rare (stock cubes, soy
/// sauce) and worth checking.
const _limits = <(String, String, double Function(MealNutrimentsEntity))>[
  ('sodium100', 'Sodium', _sodium),
  ('potassium100', 'Potassium', _potassium),
  ('calcium100', 'Calcium', _calcium),
  ('magnesium100', 'Magnesium', _magnesium),
  ('iron100', 'Iron', _iron),
  ('zinc100', 'Zinc', _zinc),
  ('phosphorus100', 'Phosphorus', _phosphorus),
];

const mineralLimitsMg = <String, double>{
  'sodium100': 3000,
  'potassium100': 3000,
  'calcium100': 2000,
  'magnesium100': 800,
  'iron100': 40,
  'zinc100': 30,
  'phosphorus100': 2000,
};

double _sodium(MealNutrimentsEntity n) => n.sodium100 ?? 0;
double _potassium(MealNutrimentsEntity n) => n.potassium100 ?? 0;
double _calcium(MealNutrimentsEntity n) => n.calcium100 ?? 0;
double _magnesium(MealNutrimentsEntity n) => n.magnesium100 ?? 0;
double _iron(MealNutrimentsEntity n) => n.iron100 ?? 0;
double _zinc(MealNutrimentsEntity n) => n.zinc100 ?? 0;
double _phosphorus(MealNutrimentsEntity n) => n.phosphorus100 ?? 0;

/// The minerals in [n] that are exceptionally high.
List<MineralFlag> unusualMinerals(MealNutrimentsEntity n) => [
  for (final (key, name, read) in _limits)
    if (read(n).isFinite && read(n) > mineralLimitsMg[key]!)
      (key: key, name: name, value: read(n)),
];
