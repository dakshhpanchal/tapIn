import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:opennutritracker/core/data/data_source/remote_search_cache_data_source.dart';
import 'package:opennutritracker/core/data/dbo/meal_dbo.dart';

/// The cache is opened after start-up, not during it.
void main() {
  test('reads as empty until it is open, and then works', () async {
    var asked = 0;
    final opened = Completer<(Box<MealDBO>, Box<int>)>();
    final cache = RemoteSearchCacheDataSource.opening(() {
      asked++;
      return opened.future;
    });
    expect(asked, 0);
    expect(cache.getAll(), isEmpty);
    expect(cache.getByBarcode('1'), isNull);
    expect(cache.count, 0);
    expect(asked, greaterThan(0));
    final touched = cache.touch('1');
    final box = await Hive.openBox<MealDBO>('c', bytes: Uint8List(0));
    final stamps = await Hive.openBox<int>('t', bytes: Uint8List(0));
    opened.complete((box, stamps));
    await touched;
    expect(stamps.containsKey('1'), isTrue);
    // In another language, or none yet: the reset must not wait for itself.
    cache.getAll();
    await cache.settle().timeout(const Duration(seconds: 2));
    await cache.cacheAll(const []).timeout(const Duration(seconds: 2));
  });
}
