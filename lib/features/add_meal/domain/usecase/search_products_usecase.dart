import 'package:logging/logging.dart';
import 'package:opennutritracker/core/data/data_source/remote_search_cache_data_source.dart';
import 'package:opennutritracker/core/data/data_source/custom_meal_data_source.dart';
import 'package:opennutritracker/core/data/data_source/recipe_data_source.dart';
import 'package:opennutritracker/core/data/dbo/meal_dbo.dart';
import 'package:opennutritracker/core/domain/entity/config_entity.dart';
import 'package:opennutritracker/core/domain/entity/recipe_entity.dart';
import 'package:opennutritracker/core/domain/usecase/get_config_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_intake_usecase.dart';
import 'package:opennutritracker/features/add_meal/data/dto/sp/sp_const.dart';
import 'package:opennutritracker/features/add_meal/data/local_food/food_region.dart';
import 'package:opennutritracker/features/add_meal/data/local_food/local_food_source.dart';
import 'package:opennutritracker/features/add_meal/data/repository/products_repository.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/search/food_usage.dart';
import 'package:opennutritracker/features/add_meal/domain/search/food_words.dart';
import 'package:opennutritracker/features/add_meal/domain/search/search_ranking.dart';

/// Output of a product/food search. [meals] is the deduplicated list shown
/// to the user (custom-meal matches first, then remote results).
/// [remoteSourceEmpty] is true when the remote source returned zero rows
/// or failed (rate limit, timeout, network error). The UI uses this to
/// decide whether to render a "no remote results" hint below the custom-meal
/// matches.
///
/// [remoteSourceFailed] is true only when the remote source threw — a
/// genuine zero-row answer leaves it false. The "All" view needs the two
/// apart: a provider outage must not read as "no matching foods".
class SearchProductsResult {
  final List<MealEntity> meals;
  final bool remoteSourceEmpty;
  final bool remoteSourceFailed;

  /// The user's own and logged foods that [meals] may have missed, because
  /// the words typed are split over the name and the brand or are a letter
  /// off. For the search screens; the meal resolver does not read them.
  final List<MealEntity> familiar;

  /// What [rankForSearch] needs to order the results for this user.
  final SearchContext context;

  /// What a search screen lists, best first.
  List<MealEntity> ranked(String query) =>
      rankForSearch([...meals, ...familiar], query, context);

  const SearchProductsResult({
    required this.meals,
    required this.remoteSourceEmpty,
    this.remoteSourceFailed = false,
    this.familiar = const [],
    this.context = const SearchContext(),
  });
}

class SearchProductsUseCase {
  final _log = Logger('SearchProductsUseCase');

  final ProductsRepository _productsRepository;
  final GetIntakeUsecase _getIntakeUsecase;
  final CustomMealDataSource _customMealDataSource;
  final RemoteSearchCacheDataSource _cachedOffMealDataSource;
  final RecipeDataSource _recipeDataSource;
  final GetConfigUsecase _getConfigUsecase;

  // Remote pages already fetched this session, by source and query. Typing a
  // query again (backspacing, retyping, coming back to the screen) is then
  // answered from memory instead of the network. Only successful answers are
  // kept, and they expire so a stale page doesn't outlive its welcome.
  static const _remoteCacheTtl = Duration(minutes: 10);
  static const _remoteCacheMax = 60;
  final Map<String, ({DateTime at, List<MealEntity> meals})> _remoteCache = {};

  Future<({List<MealEntity> meals, bool failed})> _cachedRemote(
    String key,
    Future<List<MealEntity>> Function() call,
    String sourceLabel,
  ) async {
    final hit = _remoteCache[key];
    if (hit != null && DateTime.now().difference(hit.at) < _remoteCacheTtl) {
      // Re-insert so the most recently used key is last.
      _remoteCache
        ..remove(key)
        ..[key] = hit;
      return (meals: hit.meals, failed: false);
    }
    final fresh = await _safeRemoteCall(sourceLabel, call);
    if (!fresh.failed) {
      _remoteCache[key] = (at: DateTime.now(), meals: fresh.meals);
      while (_remoteCache.length > _remoteCacheMax) {
        _remoteCache.remove(_remoteCache.keys.first);
      }
    }
    return fresh;
  }

  /// Forget remembered remote pages, e.g. after the food-source selection
  /// changes.
  void clearSearchCache() => _remoteCache.clear();

  /// The food databases shipped inside the app, searched offline by region.
  /// Null in tests and tools that only want the hosted backend.
  final LocalFoodSource? _localFoods;

  /// Whether the app has a hosted food backend to ask (a build made without
  /// the backend's address has none). When false the backend is not called at
  /// all, so every search is answered from this device.
  final bool _backendConfigured;

  /// The user's eating habits; null where results are not ordered by them.
  final FoodUsage? _usage;

  /// The country whose databases come first; the device's by default.
  final String? Function() _region;

  SearchProductsUseCase(
    this._productsRepository,
    this._getIntakeUsecase,
    this._customMealDataSource,
    this._cachedOffMealDataSource,
    this._recipeDataSource,
    this._getConfigUsecase, {
    LocalFoodSource? localFoods,
    bool backendConfigured = true,
    String? Function()? region,
    FoodUsage? usage,
  }) : _usage = usage,
        _localFoods = localFoods,
       _backendConfigured = backendConfigured,
       _region = region ?? FoodRegion.current;

  /// Foods from the bundled databases that match [query], for the user's
  /// region and the databases they left switched on.
  Future<List<MealEntity>> _searchLocal(
    String query,
    ConfigEntity config,
  ) async {
    final local = _localFoods;
    if (local == null || query.trim().isEmpty) return const [];
    try {
      return await local.search(
        query,
        region: _region(),
        enabled: config.isFoodSourceEnabled,
        limit: SPConst.maxNumberOfItems,
      );
    } catch (e, st) {
      _log.warning('Bundled food search failed', e, st);
      return const [];
    }
  }

  /// [skipRemote] limits the search to local matches (custom meals, recipes,
  /// recent intake, cached results) and does not touch the network — used for
  /// short as-you-type queries.
  Future<SearchProductsResult> searchOFFProductsByString(
    String searchString, {
    bool skipRemote = false,
  }) async {
    if (skipRemote) {
      return _buildResult(searchString, const [],
          remoteSkipped: true, cacheSource: MealSourceEntity.off);
    }
    final remote = await _cachedRemote(
      'OFF|${searchString.trim().toLowerCase()}',
      () => _productsRepository.getOFFProductsByString(searchString),
      'OFF',
    );
    // Cache the result page. Untouched entries age out after 90 days
    // (RemoteSearchCacheDataSource.pruneStale), so this can't grow
    // unbounded. Items the user actually selects (logs an intake of)
    // get their timestamp refreshed and stay until 90 days after the
    // last selection.
    await _cacheRemoteResults(remote.meals);
    return _buildResult(searchString, remote.meals,
        remoteFailed: remote.failed, cacheSource: MealSourceEntity.off);
  }

  /// Searches the reference-food corpus. "FDC" here names the *data* (USDA
  /// FoodData Central and the other datasets ingested alongside it), not the
  /// host: the request goes to the Supabase backend, never to USDA. The name
  /// is kept because [MealSourceEntity.fdc] is persisted in Hive and renaming
  /// it would need a data migration.
  ///
  /// [forResolution] is what `ResolveParsedMealsUseCase` passes and the
  /// Food tab does not: the backend's hundred rows are cut to twenty in
  /// the data source, and for the resolver's page — which it auto-selects
  /// from — that cut reads each row's `has_portion` column, where the
  /// Food tab's page is cut without it (#1164 part 3, #1190; the cut's
  /// comment in `sp_food_data_source.dart` has the measurements).
  Future<SearchProductsResult> searchFDCFoodByString(
    String searchString, {
    bool skipRemote = false,
    bool forResolution = false,
  }) async {
    final config = await _getConfigUsecase.getConfig();
    // The bundled databases need no network, so even a short query that skips
    // the backend is answered from them.
    final local = await _searchLocal(searchString, config);
    if (skipRemote) {
      return _buildResult(searchString, local,
          remoteSkipped: true, cacheSource: MealSourceEntity.fdc);
    }
    final enabledSources = config.foodSourceToggles.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    Future<List<MealEntity>> fetch() =>
        _productsRepository.getSupabaseFoodsByString(
          searchString,
          forResolution: forResolution,
        );
    // The resolver scores whatever this returns and auto-selects from it, so
    // it always asks the source; remembering pages is for typing in the UI.
    final ({List<MealEntity> meals, bool failed}) remote = !_backendConfigured
        ? (meals: const <MealEntity>[], failed: false)
        : forResolution
        ? await _safeRemoteCall('FDC', fetch)
        : await _cachedRemote(
            'FDC|${searchString.trim().toLowerCase()}|$enabledSources',
            fetch,
            'FDC',
          );
    // Only what the backend sent is cached: bundled foods are always at hand.
    await _cacheRemoteResults(remote.meals);
    // Bundled foods lead: they are the ones for the user's region. A backend
    // failure only counts when there is nothing local to show either.
    return _buildResult(searchString, [...local, ...remote.meals],
        remoteFailed: remote.failed && local.isEmpty,
        cacheSource: MealSourceEntity.fdc);
  }

  Future<void> _cacheRemoteResults(List<MealEntity> remote) async {
    final complete = remote.where((meal) => !isNotLookedUp(meal)).toList();
    if (complete.isEmpty) return;
    // cacheFromSearch (vs cacheAll) preserves timestamps for entries
    // already in the cache. Important so that an item the user logged
    // earlier (its timestamp got bumped via the intent path) keeps that
    // newer timestamp even when a subsequent search re-includes it,
    // letting it remain at the top of the cache-sorted list.
    await _cachedOffMealDataSource
        .cacheFromSearch(complete.map(MealDBO.fromMealEntity));
  }

  /// Run a remote search and fall back to an empty list when the source
  /// throws (rate limit, timeout, network failure, etc). The caller still
  /// receives matching custom meals from local intake history even when the
  /// remote API is unavailable; [failed] tells that fallback apart from a
  /// source that answered with zero rows.
  Future<({List<MealEntity> meals, bool failed})> _safeRemoteCall(
    String sourceLabel,
    Future<List<MealEntity>> Function() call,
  ) async {
    try {
      return (meals: await call(), failed: false);
    } catch (exception, stack) {
      _log.warning(
        '$sourceLabel search failed; falling back to custom-meal results only',
        exception,
        stack,
      );
      return (meals: const <MealEntity>[], failed: true);
    }
  }

  Future<SearchProductsResult> _buildResult(
    String searchString,
    List<MealEntity> remoteResults, {
    bool remoteSkipped = false,
    bool remoteFailed = false,
    required MealSourceEntity cacheSource,
  }) async {
    // When the remote source was deliberately skipped (short query), don't
    // claim it returned nothing — that would show a misleading "no results"
    // hint while the user is still typing.
    final remoteSourceEmpty = !remoteSkipped && remoteResults.isEmpty;

    final normalizedSearchString = searchString.trim().toLowerCase();
    if (normalizedSearchString.isEmpty) {
      return SearchProductsResult(
        meals: remoteResults,
        remoteSourceEmpty: remoteSourceEmpty,
        remoteSourceFailed: remoteFailed,
      );
    }

    // Local sources of matches, in priority order:
    //  1. Custom-meal box: the user's own templates (created or CSV-
    //     imported). Covers entries that haven't been logged as intake.
    //  2. Recipes: user-authored composite meals — sit at the top of the
    //     list (alongside #1 / above cached + remote) so users find their
    //     own creations before scrolling into remote-cache hits. The
    //     MealItemCard renders a "Recipe" chip + accent border so they're
    //     visually distinguishable from cached OFF/FDC entries.
    //  3. Recent intake history: custom-meal copies the user has logged
    //     even after the original template was deleted.
    //  4. Cached OFF/FDC results: products we previously fetched from the
    //     network. Lets repeat searches and offline use work without a
    //     round-trip — and means freshly-imported users will hit increasing
    //     local hit-rates as they use the app over weeks.
    // All four are passed through the same dedup helper alongside fresh
    // remote results.
    final fromCustomMealBox = _customMealDataSource
        .getAllCustomMeals()
        .map(MealEntity.fromMealDBO)
        .where((meal) => _mealMatchesSearch(meal, normalizedSearchString))
        .toList();

    final fromRecipes = _recipeDataSource
        .getAllRecipes()
        .map((dbo) => RecipeEntity.fromDBO(dbo).toMealEntity())
        .where((meal) => _mealMatchesSearch(meal, normalizedSearchString))
        .toList();

    final recentIntake = await _getIntakeUsecase.getRecentIntake();
    final fromIntakeHistory = recentIntake
        .map((intake) => intake.meal)
        .where((meal) => meal.source == MealSourceEntity.custom)
        .where((meal) => _mealMatchesSearch(meal, normalizedSearchString))
        .toList();

    // Sorted with the most recently touched entries first so an item the
    // user just selected (logged) appears at the top of the next search
    // result list, ahead of other cached items they haven't touched.
    //
    // The cache box holds both OFF and FDC entries (cacheFromSearch writes
    // whatever either remote returned), so filter to the source of the tab
    // being built. Without this, a prior OFF search leaks branded products
    // into the FDC "Food" tab and vice versa, since both tabs share this
    // helper. Custom meals, recipes and intake history above are the user's
    // own and are intentionally surfaced in both tabs.
    // Cached entries respect the food-source selection (Settings → Food
    // databases) just like fresh remote results, which the data source
    // already filters server-side. Entries without a backendSource (OFF
    // products, pre-migration rows) are always kept — only Supabase backend
    // sources are user-selectable.
    //
    // A record this search's remote page returned is in the cache already
    // — `_cacheRemoteResults` ran first — and its cached copy takes the
    // fresh copy's place in the dedup below. The cache cannot hold
    // everything a fresh backend result carries, though: `MealDBO` has no
    // column for `portions` or for `servingSizeIsLocalized`, so the copy
    // read back is the same record with its portions gone, and the
    // resolver, which scores portions (#1164) and offers them for picking
    // (#968), saw none on this path from the first search on. Every
    // persisted field agrees between the two — the cache was just written
    // from the page — so the fresh entity stands in the cached copy's slot:
    // the position is the cache's, the data the page's (see [_freshest]).
    final config = await _getConfigUsecase.getConfig();
    final freshByKey = {
      for (final meal in remoteResults) _dedupKey(meal): meal,
    };
    final fromCache = _cachedOffMealDataSource
        .getAllByMostRecentlyTouched()
        .map(MealEntity.fromMealDBO)
        .where((meal) => meal.source == cacheSource)
        .where((meal) =>
            meal.backendSource == null ||
            config.isFoodSourceEnabled(meal.backendSource!))
        .where((meal) => _mealMatchesSearch(meal, normalizedSearchString))
        .map((meal) => _freshest(meal, freshByKey))
        .toList();

    // Cache-first ordering: cached entries appear before fresh remote
    // results. The dedup helper takes the first occurrence, so a cached
    // entry's position wins when its code matches a fresh remote one —
    // keeps the search list stable from the user's perspective ("the
    // version I saw yesterday is still at the top"). Fresh remote data
    // still wins on the per-item refresh path triggered by intake-add.
    final (familiar, context) = await _familiar(searchString, cacheSource);
    return SearchProductsResult(
      familiar: familiar,
      context: context,
      meals: _deduplicateMeals([
        ...fromCustomMealBox,
        ...fromRecipes,
        ...fromIntakeHistory,
        ...fromCache,
        ...remoteResults,
      ]),
      remoteSourceEmpty: remoteSourceEmpty,
      remoteSourceFailed: remoteFailed,
    );
  }

  Future<(List<MealEntity>, SearchContext)> _familiar(
    String query,
    MealSourceEntity tabSource,
  ) async {
    final usage = _usage;
    if (usage == null) return (const <MealEntity>[], const SearchContext());
    try {
      final used = await usage.load();
      final customs = _customMealDataSource.getAllCustomMeals().map(
        MealEntity.fromMealDBO,
      );
      final recipes = _recipeDataSource.getAllRecipes().map(
        (dbo) => RecipeEntity.fromDBO(dbo).toMealEntity(),
      );
      // As they are now, rather than as they were when logged.
      final own = {
        for (final m in [...customs, ...recipes]) FoodUsage.keyOf(m): m,
      };
      // A recipe that was deleted is in the diary, but not a food to log.
      used.removeWhere(
        (key, food) =>
            food.meal.source == MealSourceEntity.recipe &&
            !own.containsKey(key),
      );
      final opened = <String>{
        for (final dbo in _cachedOffMealDataSource.getAll())
          if ((dbo.detailed ?? false) &&
              !used.containsKey(dbo.code) &&
              !usage.isHidden(MealEntity.fromMealDBO(dbo)))
            ?dbo.code,
      };
      final candidates = [
        ...own.values,
        for (final e in used.entries)
          if (!own.containsKey(e.key) &&
              (e.value.meal.source == tabSource ||
                  e.value.meal.source == MealSourceEntity.custom ||
                  e.value.meal.source == MealSourceEntity.recipe))
            e.value.meal,
      ];
      final region = _region();
      final local = await _localFoods?.packsFor(region) ?? const [];
      final regional = {
        for (final p in local)
          if (!p.isGlobal) p.id,
      };
      return (
        [
          for (final m in candidates)
            if (matchWords(m, query) != WordMatch.none) m,
        ],
        SearchContext(
          habit: {for (final e in used.entries) e.key: e.value.habit},
          opened: opened,
          otherNames: _localFoods?.otherNames ?? const {},
          // Where no database is made for the country, the worldwide one is.
          preferredSources: regional.isNotEmpty
              ? regional
              : {for (final p in local) p.id},
        ),
      );
    } catch (e, st) {
      // Ordering is a nicety: the results themselves must still show.
      _log.warning('Could not read eating habits', e, st);
      return (const <MealEntity>[], const SearchContext());
    }
  }

  bool _mealMatchesSearch(MealEntity meal, String normalizedSearchString) {
    return (meal.name?.toLowerCase().contains(normalizedSearchString) ??
            false) ||
        (meal.brands?.toLowerCase().contains(normalizedSearchString) ?? false);
  }

  /// The fresh copy of [cached] when this search's remote page returned the
  /// same record, else [cached] itself.
  ///
  /// The one fresh copy not taken is the one
  /// [RemoteSearchCacheDataSource.cacheFromSearch] refuses to write: a thin
  /// search result standing in for a product already hydrated to its full
  /// record. The cache kept the full one, and so does the list.
  MealEntity _freshest(MealEntity cached, Map<String, MealEntity> freshByKey) {
    final fresh = freshByKey[_dedupKey(cached)];
    if (fresh == null) return cached;
    if (cached.detailed && !fresh.detailed) return cached;
    return fresh;
  }

  String _dedupKey(MealEntity meal) =>
      '${meal.source.name}:${meal.code ?? meal.name ?? ''}';

  List<MealEntity> _deduplicateMeals(List<MealEntity> meals) {
    final seenKeys = <String>{};
    final uniqueMeals = <MealEntity>[];

    for (final meal in meals) {
      if (seenKeys.add(_dedupKey(meal))) {
        uniqueMeals.add(meal);
      }
    }

    return uniqueMeals;
  }
}
