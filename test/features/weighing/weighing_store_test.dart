import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/data/data_source/config_data_source.dart';
import 'package:opennutritracker/core/data/dbo/config_dbo.dart';
import 'package:opennutritracker/core/domain/entity/intake_type_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_nutriments_entity.dart';
import 'package:opennutritracker/features/weighing/pending_weighing.dart';
import 'package:opennutritracker/features/weighing/weighing_store.dart';

class _Config extends Fake implements ConfigDataSource {
  String? json;

  @override
  ConfigDBO getConfigNow() => ConfigDBO.empty()..pendingWeighings = json;

  @override
  Future<void> setConfigPendingWeighings(String? value) async => json = value;
}

MealEntity _meal(String name, {String? code}) {
  final m = MealEntity.empty();
  return MealEntity(
    code: code,
    name: name,
    url: null,
    mealQuantity: '500',
    mealUnit: 'g',
    servingQuantity: null,
    servingUnit: null,
    servingSize: '',
    nutriments: MealNutrimentsEntity(
      energyKcal100: 112,
      carbohydrates100: 26,
      fat100: 0.2,
      proteins100: 1.2,
      sugars100: 22,
      saturatedFat100: 0,
      fiber100: 0.3,
    ),
    source: m.source,
  );
}

void main() {
  var now = DateTime(2026, 12, 24, 13, 0);
  late _Config config;
  late WeighingStore store;

  setUp(() {
    now = DateTime(2026, 12, 24, 13, 0);
    config = _Config();
    store = WeighingStore(config, now: () => now);
  });

  PendingWeighing weighing(MealEntity meal, double before) => PendingWeighing(
    meal: meal,
    type: IntakeTypeEntity.lunch,
    day: DateTime(2026, 12, 24),
    beforeGrams: before,
    weighedAt: now,
  );

  test('a before-weight comes back with its food, meal and day', () async {
    await store.put(weighing(_meal('Ketchup', code: '890'), 412.5));
    final back = WeighingStore(config, now: () => now).all.single;
    expect(back.meal.name, 'Ketchup');
    expect(back.meal.code, '890');
    expect(back.meal.nutriments.energyKcal100, 112);
    expect(back.type, IntakeTypeEntity.lunch);
    expect(back.day, DateTime(2026, 12, 24));
    expect(back.beforeGrams, 412.5);
  });

  test('one waiting weighing per food; weighing again replaces it', () async {
    final ketchup = _meal('Ketchup', code: '890');
    await store.put(weighing(ketchup, 412));
    await store.put(weighing(_meal('Honey'), 300));
    await store.put(weighing(ketchup, 398));
    expect(store.all.map((w) => (w.meal.name, w.beforeGrams)), [
      ('Honey', 300.0),
      ('Ketchup', 398.0),
    ]);
    expect(store.forKey('890')?.beforeGrams, 398);
    expect(store.forKey('name:Honey')?.beforeGrams, 300);
  });

  test('removing one leaves the others', () async {
    await store.put(weighing(_meal('Ketchup', code: '890'), 412));
    await store.put(weighing(_meal('Honey'), 300));
    await store.remove('890');
    expect(store.all.single.meal.name, 'Honey');
    await store.remove('name:Honey');
    expect(store.all, isEmpty);
    expect(config.json, isNull);
  });

  test('a before-weight older than 12 hours is dropped', () async {
    await store.put(weighing(_meal('Ketchup', code: '890'), 412));
    now = now.add(const Duration(hours: 11));
    expect(store.all, hasLength(1));
    now = now.add(const Duration(hours: 2));
    expect(store.all, isEmpty);
  });

  test('listeners hear of each change', () async {
    var heard = 0;
    store.addListener(() => heard++);
    await store.put(weighing(_meal('Ketchup', code: '890'), 412));
    await store.remove('890');
    expect(heard, 2);
  });

  test('unreadable saved data is ignored, not thrown', () {
    config.json = 'not json';
    expect(store.all, isEmpty);
    config.json = '[{"type":"lunch"}]';
    expect(store.all, isEmpty);
  });
}
