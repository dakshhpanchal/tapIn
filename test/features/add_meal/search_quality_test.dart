import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:opennutritracker/core/data/data_source/custom_meal_data_source.dart';
import 'package:opennutritracker/core/data/data_source/intake_data_source.dart';
import 'package:opennutritracker/core/data/data_source/recipe_data_source.dart';
import 'package:opennutritracker/core/data/data_source/remote_search_cache_data_source.dart';
import 'package:opennutritracker/core/data/dbo/intake_dbo.dart';
import 'package:opennutritracker/core/data/dbo/intake_type_dbo.dart';
import 'package:opennutritracker/core/data/dbo/meal_dbo.dart';
import 'package:opennutritracker/core/data/dbo/recipe_dbo.dart';
import 'package:opennutritracker/core/data/repository/intake_repository.dart';
import 'package:opennutritracker/core/domain/entity/app_theme_entity.dart';
import 'package:opennutritracker/core/domain/entity/config_entity.dart';
import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/core/domain/usecase/get_config_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_intake_usecase.dart';
import 'package:opennutritracker/core/utils/hidden_recents.dart';
import 'package:opennutritracker/features/add_meal/data/local_food/local_food_source.dart';
import 'package:opennutritracker/features/add_meal/data/repository/products_repository.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_nutriments_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/search/food_usage.dart';
import 'package:opennutritracker/features/add_meal/domain/search/search_ranking.dart';
import 'package:opennutritracker/features/add_meal/domain/usecase/search_products_usecase.dart';

import '../../helpers/fake_hive_db_provider.dart';
import '../../helpers/hive_test_setup.dart';

/// What a person in India sees when they search, with the real bundled
/// databases, a diary and a shelf of packaged products.
MealEntity _m(
  String name, {
  String? brand,
  String? code,
  MealSourceEntity source = MealSourceEntity.off,
  bool detailed = false,
}) => MealEntity(
  code: code ?? '$name|$brand',
  name: name,
  brands: brand,
  url: null,
  mealQuantity: '100',
  mealUnit: 'g',
  servingQuantity: null,
  servingUnit: 'g',
  servingSize: null,
  nutriments: MealNutrimentsEntity.empty(),
  source: source,
  detailed: detailed,
);

final _brownBread = _m('Brown Bread', brand: 'Britannia', code: '890100');
final _otherBarcode = _m('Brown Bread', brand: 'Britannia', code: '890199');
final _kissan = _m('Mixed Fruit Jam', brand: 'Kissan', code: '890200');
final _jamun = _m('Jamun shot', code: 'js', source: MealSourceEntity.custom);
final _quickOats = _m('Oats bowl', code: 'ob', source: MealSourceEntity.custom);
final _opened = _m(
  'Orange Juice',
  brand: 'Real',
  code: '890300',
  detailed: true,
);

final _shelf = [
  _otherBarcode,
  _brownBread,
  _kissan,
  _m('Milk Bread', brand: 'Modern'),
  _m('Bread'),
  _m('Strawberry Jam', brand: 'Bonne Maman'),
  _m('Jam'),
  _m('Jamaica ginger cake'),
  _m('Pyjama biscuits'),
  _m('Orange Juice', brand: 'Tropicana'),
  _m('Peanut Butter', brand: 'Pintola'),
  _m('Butter Chicken', brand: 'MTR'),
  _m('Amul Butter', brand: 'Amul'),
  _m('Banana chips', brand: 'Haldiram'),
  _m('Aloo bhujia', brand: 'Haldiram'),
  _m('Milk chocolate', brand: 'Cadbury'),
  _m('Egg noodles'),
  _m('Tomato ketchup', brand: 'Kissan'),
];

class _Config extends Fake implements GetConfigUsecase {
  @override
  Future<ConfigEntity> getConfig() async =>
      const ConfigEntity(true, true, false, AppThemeEntity.system);
}

class _NoRecents extends Fake implements GetIntakeUsecase {
  @override
  Future<List<IntakeEntity>> getRecentIntake() async => const [];
}

/// Like Open Food Facts: any product naming one of the words.
class _Shelf extends Fake implements ProductsRepository {
  bool offline = false;
  @override
  Future<List<MealEntity>> getOFFProductsByString(String q) async {
    if (offline) throw Exception('offline');
    final words = q.toLowerCase().split(' ');
    return [
      for (final m in _shelf)
        if (words.any('${m.name} ${m.brands}'.toLowerCase().contains)) m,
    ];
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Box<IntakeDBO> intakes;
  late Box<MealDBO> customs;
  late Box<MealDBO> cache;
  late HiddenRecents hidden;
  late _Shelf shelf;
  late SearchProductsUseCase search;
  final foods = LocalFoodSource();
  var n = 0;

  Future<void> log(MealEntity meal, int daysAgo, {int times = 1}) async {
    for (var i = 0; i < times; i++) {
      await intakes.add(
        IntakeDBO(
          id: 'i${n++}',
          unit: 'g',
          amount: 100,
          type: IntakeTypeDBO.breakfast,
          meal: MealDBO.fromMealEntity(meal),
          dateTime: DateTime.now().subtract(Duration(days: daysAgo + i)),
        ),
      );
    }
  }

  setUp(() async {
    Hive.init('.');
    registerHiveAdaptersOnce();
    n++;
    intakes = await Hive.openBox<IntakeDBO>('sq_intakes_$n');
    customs = await Hive.openBox<MealDBO>('sq_customs_$n');
    cache = await Hive.openBox<MealDBO>('sq_cache_$n');
    hidden = HiddenRecents(await Hive.openBox<String>('sq_hidden_$n'));
    final db = FakeHiveDBProvider(
      intakeBox: intakes,
      customMealBox: customs,
      recipeBox: await Hive.openBox<RecipeDBO>('sq_recipes_$n'),
    );
    final cacheSource = RemoteSearchCacheDataSource(
      cache,
      await Hive.openBox<int>('sq_stamps_$n'),
    );
    shelf = _Shelf();
    search = SearchProductsUseCase(
      shelf,
      _NoRecents(),
      CustomMealDataSource(db),
      cacheSource,
      RecipeDataSource(db),
      _Config(),
      localFoods: foods,
      backendConfigured: false,
      region: () => 'IN',
      usage: FoodUsage(IntakeRepository(IntakeDataSource(db)), hidden),
    );
    await log(_brownBread, 1, times: 6);
    await log(_kissan, 3, times: 3);
    await log(_jamun, 60);
    await log(_quickOats, 5);
    await cacheSource.cache(MealDBO.fromMealEntity(_opened));
  });

  tearDown(() async => Hive.deleteFromDisk());

  Future<List<MealEntity>> all(String q) async {
    final off = await search.searchOFFProductsByString(q);
    final fdc = await search.searchFDCFoodByString(q);
    return rankForSearch([...off.ranked(q), ...fdc.ranked(q)], q, fdc.context);
  }

  Future<String> top(String q) async => (await all(q)).first.name!;
  Future<int> at(String q, String name) async =>
      (await all(q)).indexWhere((m) => m.name == name);

  test(
    'bread is the brown bread the user eats, under its own barcode',
    () async {
      final r = await all('bread');
      expect(r.first.code, _brownBread.code);
      // The same product's other barcode is not listed as well.
      expect(r.where((m) => m.name == 'Brown Bread'), hasLength(1));
    },
  );

  test('jam is the Kissan jam, and the old jamun shot is far below', () async {
    expect(await top('jam'), 'Mixed Fruit Jam');
    final jamun = await at('jam', 'Jamun shot');
    expect(jamun, greaterThan(await at('jam', 'Strawberry Jam')));
    expect(jamun, greaterThan(await at('jam', 'Jam')));
    expect(await at('jam', 'Pyjama biscuits'), greaterThan(jamun));
  });

  test(
    'words may be split over the name and the brand, in any order',
    () async {
      expect(await top('kissan jam'), 'Mixed Fruit Jam');
      expect(await top('jam kissan'), 'Mixed Fruit Jam');
      expect(await top('britannia bread'), 'Brown Bread');
      expect(await top('bread brown'), 'Brown Bread');
    },
  );

  test('a name is completed while it is typed', () async {
    expect(await top('bre'), 'Brown Bread');
    expect(await top('brown br'), 'Brown Bread');
    expect(await top('kiss'), 'Mixed Fruit Jam');
    // "Jamu" is also, in full, a name of the jambu fruit.
    expect(await at('jamu', 'Jamun shot'), lessThan(2));
    expect(await top('jamun s'), 'Jamun shot');
  });

  test('a letter wrong still finds what the user eats', () async {
    expect(await top('kisan jam'), 'Mixed Fruit Jam');
    expect(await top('brwon bread'), 'Brown Bread');
    expect(await top('briwn bread'), 'Brown Bread');
  });

  test('a habit does not answer a different question', () async {
    expect(await top('milk bread'), 'Milk Bread');
    expect(await top('strawberry jam'), 'Strawberry Jam');
    expect(await top('peanut butter'), 'Peanut Butter');
  });

  test('foods never eaten: the Indian tables before the American', () async {
    for (final q in ['banana', 'potato', 'tomato', 'spinach', 'mango']) {
      expect((await all(q)).first.backendSource, 'ifct', reason: q);
    }
    for (final q in ['kela', 'palak', 'aloo']) {
      expect(
        (await all(q)).take(3).map((m) => m.backendSource),
        contains('ifct'),
        reason: q,
      );
    }
  });

  test('the food itself before dishes and snacks made with it', () async {
    expect(await top('butter'), 'Amul Butter');
    expect(
      await at('butter', 'Butter, salted'),
      lessThan(await at('butter', 'Butter icing')),
    );
    expect(await top('egg'), 'Egg, poultry, whole, raw');
    expect((await all('chicken')).first.backendSource, 'ifct');
    expect(await top('milk'), 'Milk, whole, Cow');
    expect(await top('paneer'), 'Paneer');
    expect(await top('roti'), 'Chapati/Roti');
    expect((await all('aloo')).first.name, startsWith('Potato'));
  });

  test('rice is the boiled rice people eat, not the raw grain', () async {
    for (final q in ['rice', 'chawal', 'cooked rice', 'boiled rice']) {
      final names = (await all(q)).map((m) => m.name).toList();
      expect(names.first, 'Boiled rice (Uble chawal)', reason: '$q: $names');
    }
    expect(await top('raw rice'), startsWith('Rice, raw'));
    expect(
      (await all('cooked rice')).map((m) => m.name),
      isNot(contains(contains('uncooked'))),
    );
  });

  test('part of a regional name is not that food', () async {
    final jam = (await all('jam')).take(5).map((m) => m.backendSource);
    expect(jam, isNot(contains('ifct')));
    final butter = (await all('butter')).take(8).map((m) => m.backendSource);
    expect(butter, isNot(contains('ifct')));
  });

  test('packaged products come before American entries', () async {
    final r = await all('bread');
    final lastOff = r.lastIndexWhere((m) => m.source == MealSourceEntity.off);
    final firstUsda = r.indexWhere((m) => m.backendSource == 'usda');
    expect(firstUsda, greaterThan(lastOff));
  });

  test('a product scanned but not logged leads the ones never seen', () async {
    expect((await all('orange juice')).first.brands, 'Real');
  });

  test('plurals are the same word', () async {
    expect(await top('jams'), 'Mixed Fruit Jam');
    expect(await top('breads'), 'Brown Bread');
  });

  test('what is eaten more and lately leads', () async {
    final white = _m('White Bread', brand: 'Modern', code: 'wb');
    await log(white, 40, times: 2);
    expect(await top('bread'), 'Brown Bread');
    await log(white, 0, times: 12);
    expect(await top('bread'), 'White Bread');
  });

  test('a food taken off Recents no longer leads', () async {
    await hidden.hide(_brownBread);
    final r = await search.searchOFFProductsByString('bread');
    expect(r.context.habit, isNot(contains(_brownBread.code)));
    expect(r.context.opened, isNot(contains(_brownBread.code)));
  });

  test('the own version of a scanned product replaces it', () async {
    final own = _brownBread.asOwnFood();
    await customs.add(MealDBO.fromMealEntity(own));
    final r = await all('bread');
    expect(r.first.source, MealSourceEntity.custom);
    expect(r.where((m) => m.code == _brownBread.code), hasLength(1));
  });

  test('a recipe that was deleted is not offered, however often eaten', () async {
    final gone = _m(
      'Garlic Bread',
      code: 'gone',
      source: MealSourceEntity.recipe,
    );
    await log(gone, 0, times: 10);
    final r = await all('bread');
    expect(r.map((m) => m.code), isNot(contains('gone')));
    expect(intakes.values.where((i) => i.meal.code == 'gone'), hasLength(10));
  });

  test('works offline', () async {
    shelf.offline = true;
    expect(await top('bread'), 'Brown Bread');
    expect(await top('kissan jam'), 'Mixed Fruit Jam');
  });

  test('the resolver list is not reordered by habits', () async {
    final r = await search.searchOFFProductsByString('bread');
    expect(r.meals.first.name, 'Brown Bread'); // the shelf's own order
    expect(r.meals.first.code, _otherBarcode.code);
  });

  test('stays quick with years of diary', () async {
    for (var i = 0; i < 6000; i++) {
      await intakes.add(
        IntakeDBO(
          id: 'p$i',
          unit: 'g',
          amount: 1,
          type: IntakeTypeDBO.lunch,
          meal: MealDBO.fromMealEntity(
            _m('Food ${i % 800} bread', code: 'p${i % 800}'),
          ),
          dateTime: DateTime.now().subtract(Duration(hours: i * 5)),
        ),
      );
    }
    await all('bread');
    final watch = Stopwatch()..start();
    await all('brea');
    expect(watch.elapsedMilliseconds, lessThan(1500));
  });
}
