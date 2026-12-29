import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/core/domain/entity/intake_type_entity.dart';
import 'package:opennutritracker/core/utils/calc/food_weight_calc.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_nutriments_entity.dart';

const _nutriments = MealNutrimentsEntity(
  energyKcal100: 60,
  carbohydrates100: 5,
  fat100: 3,
  proteins100: 3,
  sugars100: null,
  saturatedFat100: null,
  fiber100: null,
);

MealEntity _meal(
  String name, {
  String unit = 'g',
  String? servingSize,
  MealSourceEntity source = MealSourceEntity.off,
  String quantity = '500',
  double? servingQuantity,
  String? servingUnit,
}) => MealEntity(
  code: name,
  name: name,
  url: null,
  mealQuantity: quantity,
  mealUnit: unit,
  servingQuantity: servingQuantity,
  servingUnit: servingUnit ?? unit,
  servingSize: servingSize,
  nutriments: _nutriments,
  source: source,
);

IntakeEntity _intake(
  MealEntity meal,
  double amount, {
  String unit = 'g',
  DateTime? at,
}) => IntakeEntity(
  id: '${meal.name}$amount$at',
  unit: unit,
  amount: amount,
  type: IntakeTypeEntity.breakfast,
  meal: meal,
  dateTime: at ?? DateTime(2026, 12, 20, 9),
);

void main() {
  test('solid food counts its grams as logged', () {
    expect(intakeGrams(_intake(_meal('Oats'), 80)), 80);
    // oz are stored converted to grams already.
    expect(intakeGrams(_intake(_meal('Oats'), 56.7, unit: 'oz')), 56.7);
  });

  test('milk in ml uses 1.03 g/ml: 300 ml is 309 g', () {
    final milk = _meal('Amul Toned Milk', unit: 'ml');
    expect(intakeGrams(_intake(milk, 300, unit: 'ml')), closeTo(309, 0.001));
    // A serving of a liquid is stored in ml too.
    expect(
      intakeGrams(_intake(milk, 200, unit: 'serving')),
      closeTo(206, 0.001),
    );
  });

  test('the label wins over the name when it gives ml and g', () {
    final juice = _meal(
      'Orange Juice',
      unit: 'ml',
      servingSize: '250 ml (260 g)',
    );
    expect(densityOf(juice), closeTo(1.04, 0.0001));
    final odd = _meal('Mystery drink', unit: 'ml', servingSize: '250 ml (5 g)');
    expect(densityOf(odd), 1); // label typo ignored, no name match
  });

  test('names set the density; unknown drinks are 1 g/ml', () {
    expect(densityOf(_meal('Mustard Oil', unit: 'ml')), 0.92);
    expect(densityOf(_meal('Honey', unit: 'ml')), 1.42);
    expect(densityOf(_meal('Sweet Lassi', unit: 'ml')), 1.03);
    expect(densityOf(_meal('Coca-Cola', unit: 'ml')), 1.04);
    expect(densityOf(_meal('Black Coffee', unit: 'ml')), 1);
  });

  test('a Quick add has no weight', () {
    final quick = _meal(
      'Snack',
      unit: 'gml',
      source: MealSourceEntity.custom,
      quantity: '100',
      servingQuantity: 100,
      servingUnit: 'gml',
      servingSize: '1 serving',
    );
    expect(intakeGrams(_intake(quick, 100, unit: 'serving')), isNull);
  });

  test('grams per day follow the day-start offset', () {
    final oats = _meal('Oats');
    final milk = _meal('Milk', unit: 'ml');
    final byDay = foodGramsByDay([
      _intake(oats, 80, at: DateTime(2026, 12, 20, 9)),
      _intake(milk, 300, unit: 'ml', at: DateTime(2026, 12, 20, 9)),
      // 1 am with a 3-hour day start: still the 20th.
      _intake(oats, 20, at: DateTime(2026, 12, 21, 1)),
      _intake(oats, 50, at: DateTime(2026, 12, 21, 12)),
    ], 180);
    expect(byDay, {DateTime(2026, 12, 20): 409, DateTime(2026, 12, 21): 50});
    expect(totalGrams([_intake(oats, 80), _intake(oats, 20)]), 100);
  });

  test('grams read with a thousands separator', () {
    expect(gramsText(1240.4, 'en'), '1,240 g');
  });
}
