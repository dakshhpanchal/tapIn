import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/utils/calc/density_calc.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_nutriments_entity.dart';

MealEntity _meal(String name, {String? servingSize}) => MealEntity(
  code: name,
  name: name,
  url: null,
  mealQuantity: null,
  mealUnit: 'ml',
  servingQuantity: null,
  servingUnit: null,
  servingSize: servingSize,
  nutriments: MealNutrimentsEntity.empty(),
  source: MealSourceEntity.custom,
);

void main() {
  test('a label giving ml and g wins', () {
    expect(densityOf(_meal('Drink', servingSize: '250 ml (258 g)')), 258 / 250);
  });

  test('known drinks by name, else 1', () {
    expect(densityOf(_meal('Amul Taaza Toned Milk')), 1.03);
    expect(densityOf(_meal('Nutrika Honey')), 1.42);
    expect(densityOf(_meal('Water')), 1);
  });

  test('a label typo is ignored', () {
    expect(densityOf(_meal('Water', servingSize: '250 ml (25 g)')), 1);
  });
}
