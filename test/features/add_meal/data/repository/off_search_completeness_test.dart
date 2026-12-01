import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:opennutritracker/features/add_meal/data/data_sources/off_data_source.dart';
import 'package:opennutritracker/features/add_meal/data/data_sources/sp_food_data_source.dart';
import 'package:opennutritracker/features/add_meal/data/local_food/local_food_source.dart';
import 'package:opennutritracker/features/add_meal/data/repository/products_repository.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_nutriments_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/search/food_words.dart';
import 'package:opennutritracker/features/add_meal/domain/search/search_ranking.dart';
import 'package:package_info_plus/package_info_plus.dart';

/// Open Food Facts as it answers (December 2026): the search index wants every
/// word in the one product and leaves out the nutrition of most, the request
/// for many products at once is often turned away, and product pages work.
class _Off {
  bool together = true;
  bool pages = true;
  final calls = <String>[];

  /// code -> (name, kcal on its page)
  final shelf = <String, (String, num?)>{
    '1': ('Amul Gold Milky Milk', 87),
    '2': ('Amul Gold 500ml', null),
    '3': ('Amul Fresh Cream', 247),
    '4': ('Amul Vanilla Gold', 216),
    '5': ('Full Cream', 62),
    '6': ('Nutella', 539),
    '7': ('Acme Blue Pack', 60),
    '8': ('Corner Shop Rusk', 400),
  };
  final labels = {
    '1': ['en:milks', 'en:Full cream milk'],
    '3': ['en:milks', 'en:creams'],
    '4': ['en:ice-creams'],
    '7': ['en:toned-milk'],
  };

  Map<String, dynamic> _page(String code) => {
    'code': code,
    'countries_tags': ['en:india'],
    'nutriments': {
      if (shelf[code]!.$2 case final kcal?) ...{
        'energy-kcal_100g': kcal,
        'carbohydrates_100g': 1,
        'fat_100g': 1,
        'proteins_100g': 1,
      },
    },
  };

  /// Runs the expressions the app sends: words, and labels by wildcard.
  bool _matches(String code, String q) {
    final name = foodWords(shelf[code]!.$1);
    if (!q.contains('categories:')) return foodWords(q).every(name.contains);
    final filed = (labels[code] ?? const []).join(' ');
    bool term(String t) {
      final word = RegExp(r'"(\w+)"').firstMatch(t)!.group(1)!;
      return name.contains(word) ||
          RegExp(
            r'categories:\*(\w+)\*',
          ).allMatches(t).any((m) => filed.contains(m.group(1)!));
    }

    return q
        .split(RegExp(r'\)\) OR \(\('))
        .any((c) => c.split(' AND ').every(term));
  }

  http.Response _answer(http.Request r) {
    final path = r.url.path;
    if (r.url.host == 'search.openfoodfacts.org') {
      calls.add('search');
      var q = r.url.queryParameters['q']!;
      // The country request, and the plain one that never has the local shop.
      final local = q.contains('countries:');
      q = q.replaceFirst(RegExp(r' AND countries:"[\w:-]+"'), '');
      if (local) q = q.replaceAll(' AND ', ' ');
      return http.Response(
        jsonEncode({
          'count': 0,
          'hits': [
            for (final e in shelf.entries)
              if (_matches(e.key, q) && (local || e.key != '8'))
                {
                  'code': e.key,
                  'product_name': e.value.$1,
                  'brands': ['xx:${e.value.$1.split(' ').first}'],
                  'categories': ?labels[e.key],
                  'countries': ['en:india'],
                  'states_tags': [
                    e.value.$2 == null
                        ? 'en:nutrition-facts-to-be-completed'
                        : 'en:nutrition-facts-completed',
                  ],
                },
          ],
        }),
        200,
      );
    }
    if (path == '/api/v2/search') {
      calls.add('together');
      if (!together) return http.Response('busy', 503);
      final codes = r.url.queryParameters['code']!.split(',');
      return http.Response(
        jsonEncode({'products': codes.map(_page).toList()}),
        200,
      );
    }
    calls.add('page');
    if (!pages) return http.Response('busy', 503);
    return http.Response(
      jsonEncode({'product': _page(path.split('/').last)}),
      200,
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  PackageInfo.setMockInitialValues(
    appName: 't',
    packageName: 't',
    version: '0',
    buildNumber: '1',
    buildSignature: '',
  );
  late _Off off;
  late ProductsRepository repo;

  setUp(() {
    off = _Off();
    repo = ProductsRepository(
      OFFDataSource(
        clientFactory: () => MockClient((r) async => off._answer(r)),
      ),
      SpFoodDataSource(),
      region: () => 'IN',
    );
  });

  Future<List<MealEntity>> find(String q) => repo.getOFFProductsByString(q);

  for (final together in [true, false]) {
    test('products the index has no nutrition for are found, with it '
        '(batch ${together ? 'up' : 'down'})', () async {
      off.together = together;
      final nutella = (await find('nutella')).single;
      expect(nutella.nutriments.energyKcal100, 539);
      expect(nutella.brands, 'Nutella'); // not "xx:Nutella"
      // One with no nutrition on its page either is left out.
      expect((await find('amul gold')).map((m) => m.code), {'1', '4'});
    });
  }

  test('a product is found by what it is filed under', () async {
    final found = rankForSearch(
      await find('amul full cream'),
      'amul full cream',
    );
    expect(found.first.name, 'Amul Gold Milky Milk');
    // For any brand: there is no list of them.
    expect((await find('acme toned milk')).first.name, 'Acme Blue Pack');
  });

  test('a label never outdoes a name', () async {
    final found = rankForSearch(await find('full cream'), 'full cream');
    expect(found.first.name, 'Full Cream');
  });

  test('a page said to have no nutrition is not looked up', () async {
    off.together = false;
    await find('amul gold');
    expect(off.calls.where((c) => c == 'page'), hasLength(2));
  });

  test('a product sold in the country leads one that is not', () {
    MealEntity milk(String code) => MealEntity(
      code: code,
      name: 'Full Cream Milk',
      brands: code,
      url: null,
      mealQuantity: null,
      mealUnit: 'ml',
      servingQuantity: null,
      servingUnit: 'ml',
      servingSize: null,
      nutriments: MealNutrimentsEntity.empty(),
      source: MealSourceEntity.off,
    );
    final abroad = milk('abroad');
    final here = milk('here');
    markSoldHere(here);
    expect(rankForSearch([abroad, here], 'full cream milk').first, here);
  });

  test('where a product is sold comes with the search', () async {
    expect(isSoldHere((await find('nutella')).single), isTrue);
    final abroad = ProductsRepository(
      OFFDataSource(
        clientFactory: () => MockClient((r) async => off._answer(r)),
      ),
      SpFoodDataSource(),
      region: () => 'US',
    );
    final found = await abroad.getOFFProductsByString('nutella');
    expect(isSoldHere(found.single), isFalse);
  });

  test('the Indian banana before a packaged one sold in India', () async {
    final packaged = MealEntity(
      code: 'p',
      name: 'Banana',
      url: null,
      mealQuantity: null,
      mealUnit: 'g',
      servingQuantity: null,
      servingUnit: 'g',
      servingSize: null,
      nutriments: MealNutrimentsEntity.empty(),
      source: MealSourceEntity.off,
    );
    markSoldHere(packaged);
    final foods = LocalFoodSource();
    final ranked = rankForSearch(
      [packaged, ...await foods.search('banana', region: 'IN')],
      'banana',
      const SearchContext(preferredSources: {'ifct', 'indb'}),
    );
    expect(ranked.first.backendSource, 'ifct');
  });

  test('what is sold here is found though the world has better', () async {
    expect((await find('rusk')).single.name, 'Corner Shop Rusk');
  });

  test('the product itself before others of the brand', () async {
    final found = rankForSearch(await find('amul gold'), 'amul gold');
    expect(found.first.name, 'Amul Gold Milky Milk');
  });

  test('when nothing can be looked up the matches are still shown', () async {
    off
      ..together = false
      ..pages = false;
    final found = await find('nutella');
    expect(found.single.name, 'Nutella');
    expect(isNotLookedUp(found.single), isTrue); // never picked or cached
    expect(found.single.detailed, isFalse); // so opening it fetches the rest
  });

  test(
    'a busy batch is left alone for a while, and answers remembered',
    () async {
      off.together = false;
      await find('nutella');
      await find('nutella');
      await find('amul gold');
      expect(off.calls.where((c) => c == 'together'), hasLength(1));
      expect(off.calls.where((c) => c == 'page'), hasLength(1 + 2));
    },
  );

  test('few product pages are read, whatever the search finds', () async {
    off
      ..together = false
      ..shelf.addAll({for (var i = 100; i < 190; i++) '$i': ('Bread $i', 250)});
    await find('bread');
    expect(off.calls.where((c) => c == 'page').length, lessThanOrEqualTo(10));
  });

  test('operators in what was typed are only words', () {
    expect(labelQuery('amul" OR (x) *:*'), labelQuery('amul or x'));
  });
}
