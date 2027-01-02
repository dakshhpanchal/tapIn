import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:opennutritracker/core/data/data_source/config_data_source.dart';
import 'package:opennutritracker/core/presentation/widgets/empty_hint.dart';
import 'package:opennutritracker/core/presentation/widgets/food_icon.dart';
import 'package:opennutritracker/core/presentation/widgets/food_row_text.dart';
import 'package:opennutritracker/core/presentation/widgets/app_card.dart';
import 'package:opennutritracker/core/presentation/widgets/error_dialog.dart';
import 'package:opennutritracker/core/styles/app_palette.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/presentation/bloc/food_bloc.dart';
import 'package:opennutritracker/features/add_meal/presentation/bloc/products_bloc.dart';
import 'package:opennutritracker/features/add_meal/presentation/bloc/recent_meal_bloc.dart';
import 'package:opennutritracker/features/add_meal/presentation/bloc/search_debounce.dart';
import 'package:opennutritracker/features/add_meal/presentation/widgets/default_results_widget.dart';
import 'package:opennutritracker/features/add_meal/presentation/widgets/meal_search_bar.dart';
import 'package:opennutritracker/features/add_meal/presentation/widgets/no_results_widget.dart';
import 'package:opennutritracker/features/recipes/domain/my_foods.dart';
import 'package:opennutritracker/generated/l10n.dart';

enum _SearchTab { myFoods, products, food, recent }

/// Food search (My Foods / Products / Food / Recent) that delegates the
/// "selected" action to a callback rather than pushing MealDetailScreen.
/// Used by the recipe builder to add ingredients without touching the
/// existing AddMealScreen flow.
class FoodSearchTabView extends StatefulWidget {
  final void Function(MealEntity meal) onMealSelected;
  // When non-null, the search bar shows a barcode-scan suffix icon and
  // taps are forwarded here. The recipe builder uses this to push the
  // scanner in pick mode and feed the result back through [onMealSelected].
  final VoidCallback? onBarcodePressed;
  // When non-null, a "Create custom ingredient" button sits under the search
  // bar for foods that are in none of the databases.
  final VoidCallback? onCreateCustomPressed;
  final String? createLabel;

  const FoodSearchTabView({
    super.key,
    required this.onMealSelected,
    this.onBarcodePressed,
    this.onCreateCustomPressed,
    this.createLabel,
  });

  @override
  State<FoodSearchTabView> createState() => _FoodSearchTabViewState();
}

class _FoodSearchTabViewState extends State<FoodSearchTabView>
    with SingleTickerProviderStateMixin {
  final ValueNotifier<String> _searchStringListener = ValueNotifier('');

  late ProductsBloc _productsBloc;
  late FoodBloc _foodBloc;
  late RecentMealBloc _recentMealBloc;
  late TabController _tabController;

  final _tabs = [
    if (locator.isRegistered<MyFoods>()) _SearchTab.myFoods,
    _SearchTab.products,
    _SearchTab.food,
    _SearchTab.recent,
  ];
  _SearchTab get _tab => _tabs[_tabController.index];

  /// The user's own foods and recipes. Null until loaded.
  List<MyFoodItem>? _myFoods;

  @override
  void initState() {
    super.initState();
    _productsBloc = locator<ProductsBloc>();
    _foodBloc = locator<FoodBloc>();
    _recentMealBloc = locator<RecentMealBloc>();
    _tabController = TabController(
      length: _tabs.length,
      // Plain foods first: a recipe is mostly made of those.
      initialIndex: _tabs.indexOf(_SearchTab.food),
      vsync: this,
    );
    if (_tabs.contains(_SearchTab.myFoods)) unawaited(_loadMyFoods());
    _tabController.addListener(() {
      _onSearchSubmit(_searchStringListener.value);
    });
  }

  Future<void> _loadMyFoods() async {
    final items = await locator<MyFoods>().load();
    if (!mounted) return;
    final sort = MyFoodsSort.named(
      locator<ConfigDataSource>().getConfigNow().myFoodsSort,
    );
    setState(() {
      // A saved meal is several foods, so it cannot be one of them.
      _myFoods = sort.apply(items.where((i) => i.savedMeal == null));
    });
    // Open on them, unless something else was already being looked for.
    if (_myFoods!.isNotEmpty &&
        _tab == _SearchTab.food &&
        _searchStringListener.value.isEmpty) {
      _tabController.index = _tabs.indexOf(_SearchTab.myFoods);
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Column(
        children: [
          MealSearchBar(
            searchStringListener: _searchStringListener,
            onSearchSubmit: _onSearchSubmit,
            onSearchChanged: _onSearchChanged,
            onBarcodePressed: widget.onBarcodePressed,
          ),
          if (widget.onCreateCustomPressed != null)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Semantics(
                identifier: 'recipe-ingredient-create-custom',
                child: TextButton.icon(
                  onPressed: widget.onCreateCustomPressed,
                  icon: const Icon(Icons.add_rounded),
                  label: Text(
                    widget.createLabel ??
                        S.of(context).recipeCreateCustomIngredientLabel,
                  ),
                ),
              ),
            )
          else
            const SizedBox(height: 16),
          TabBar(
            labelPadding: const EdgeInsets.symmetric(
              horizontal: Dimens.spacing4,
            ),
            tabs: [
              for (final tab in _tabs)
                _tabLabel(switch (tab) {
                  _SearchTab.myFoods => S.of(context).myFoodsLabel,
                  _SearchTab.products => S.of(context).searchProductsPage,
                  _SearchTab.food => S.of(context).searchFoodPage,
                  _SearchTab.recent => S.of(context).recentlyAddedLabel,
                }),
            ],
            controller: _tabController,
            indicatorSize: TabBarIndicatorSize.tab,
          ),
          const SizedBox(height: 16),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                for (final tab in _tabs)
                  switch (tab) {
                    _SearchTab.myFoods => _buildMyFoodsTab(context),
                    _SearchTab.products => _buildProductsTab(context),
                    _SearchTab.food => _buildFoodTab(context),
                    _SearchTab.recent => _buildRecentTab(context),
                  },
              ],
            ),
          ),
        ],
      ),
    );
  }

  static Widget _tabLabel(String label) => Tab(
    child: FittedBox(fit: BoxFit.scaleDown, child: Text(label)),
  );

  static const _pendingSpinner = Center(
    child: Padding(
      padding: EdgeInsets.only(top: 32),
      child: SizedBox(
        width: 36,
        height: 36,
        child: CircularProgressIndicator(),
      ),
    ),
  );

  Widget _buildMyFoodsTab(BuildContext context) =>
      ValueListenableBuilder<String>(
        valueListenable: _searchStringListener,
        builder: (context, query, _) {
          final all = _myFoods;
          if (all == null) return _pendingSpinner;
          final shown = all.where((i) => i.matches(query.trim())).toList();
          if (shown.isEmpty) {
            return SingleChildScrollView(
              child: EmptyHint(
                icon: all.isEmpty
                    ? Icons.restaurant_rounded
                    : Icons.search_off_rounded,
                title: all.isEmpty
                    ? S.of(context).myFoodsEmptyLabel
                    : S.of(context).noResultsFound,
              ),
            );
          }
          return Semantics(
            identifier: 'ingredient-my-foods-list',
            container: true,
            child: ListView.builder(
              itemCount: shown.length,
              itemBuilder: (context, index) => _PickableMealCard(
                meal: shown[index].meal!,
                onTap: widget.onMealSelected,
              ),
            ),
          );
        },
      );

  Widget _buildProductsTab(BuildContext context) {
    // Rebuild on keystrokes so an empty list can tell "no results for this
    // query" apart from "the search for it is still debouncing/in flight"
    // (loaded-state query lags behind the field) — the latter spins.
    return ValueListenableBuilder<String>(
      valueListenable: _searchStringListener,
      builder: (context, query, _) => BlocBuilder<ProductsBloc, ProductsState>(
        bloc: _productsBloc,
        builder: (context, state) {
        if (state is ProductsInitial) {
          return query.trim().length >= minQueryLength
              ? _pendingSpinner
              : const DefaultsResultsWidget();
        }
        if (state is ProductsLoadingState) {
          return _pendingSpinner;
        }
        if (state is ProductsLoadedState) {
          if (state.products.isEmpty) {
            return query.trim().length >= minQueryLength &&
                    state.query != query
                ? _pendingSpinner
                : const NoResultsWidget();
          }
          return ListView.builder(
            itemCount:
                state.products.length + (state.remoteSourceEmpty ? 1 : 0),
            itemBuilder: (context, index) {
              if (index == state.products.length) {
                return const NoResultsWidget();
              }
              return _PickableMealCard(
                meal: state.products[index],
                onTap: widget.onMealSelected,
              );
            },
          );
        }
        if (state is ProductsFailedState) {
          return ErrorDialog(
            errorText: S.of(context).errorFetchingProductData,
            onRefreshPressed: () =>
                _productsBloc.add(const RefreshProductsEvent()),
          );
        }
        return const SizedBox.shrink();
        },
      ),
    );
  }

  Widget _buildFoodTab(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: _searchStringListener,
      builder: (context, query, _) => BlocBuilder<FoodBloc, FoodState>(
        bloc: _foodBloc,
        builder: (context, state) {
        if (state is FoodInitial) {
          return query.trim().length >= minQueryLength
              ? _pendingSpinner
              : const DefaultsResultsWidget();
        }
        if (state is FoodLoadingState) {
          return _pendingSpinner;
        }
        if (state is FoodLoadedState) {
          if (state.food.isEmpty) {
            return query.trim().length >= minQueryLength &&
                    state.query != query
                ? _pendingSpinner
                : const NoResultsWidget();
          }
          return ListView.builder(
            itemCount: state.food.length + (state.remoteSourceEmpty ? 1 : 0),
            itemBuilder: (context, index) {
              if (index == state.food.length) return const NoResultsWidget();
              return _PickableMealCard(
                meal: state.food[index],
                onTap: widget.onMealSelected,
              );
            },
          );
        }
        if (state is FoodFailedState) {
          return ErrorDialog(
            errorText: S.of(context).errorFetchingProductData,
            onRefreshPressed: () => _foodBloc.add(const RefreshFoodEvent()),
          );
        }
        return const SizedBox.shrink();
        },
      ),
    );
  }

  Widget _buildRecentTab(BuildContext context) {
    return BlocBuilder<RecentMealBloc, RecentMealState>(
      bloc: _recentMealBloc,
      builder: (context, state) {
        if (state is RecentMealInitial) {
          _recentMealBloc.add(const LoadRecentMealEvent(searchString: ''));
          return const SizedBox.shrink();
        }
        if (state is RecentMealLoadingState) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.only(top: 32),
              child: SizedBox(
                width: 36,
                height: 36,
                child: CircularProgressIndicator(),
              ),
            ),
          );
        }
        if (state is RecentMealLoadedState) {
          if (state.recentMeals.isEmpty) return const NoResultsWidget();
          return ListView.builder(
            itemCount: state.recentMeals.length,
            itemBuilder: (context, index) => _PickableMealCard(
              meal: state.recentMeals[index],
              onTap: widget.onMealSelected,
              onRemoveFromRecents: () => _recentMealBloc.add(
                RemoveRecentMealEvent(state.recentMeals[index]),
              ),
            ),
          );
        }
        if (state is RecentMealFailedState) {
          return ErrorDialog(
            errorText: S.of(context).noMealsRecentlyAddedLabel,
            onRefreshPressed: () => _recentMealBloc.add(
              const LoadRecentMealEvent(searchString: ''),
            ),
          );
        }
        return const SizedBox.shrink();
      },
    );
  }

  void _onSearchSubmit(String inputText) {
    switch (_tab) {
      case _SearchTab.products:
        _productsBloc.add(LoadProductsEvent(searchString: inputText));
      case _SearchTab.food:
        _foodBloc.add(LoadFoodEvent(searchString: inputText));
      case _SearchTab.recent:
        _recentMealBloc.add(LoadRecentMealEvent(searchString: inputText));
      case _SearchTab.myFoods:
        break; // Filtered as it is typed.
    }
  }

  /// Debounced search-as-you-type for the ingredient picker. Recent-added
  /// stays submit-only — local-history filter, nothing to debounce.
  void _onSearchChanged(String inputText) {
    switch (_tab) {
      case _SearchTab.products:
        _productsBloc.add(SearchInputChangedEvent(searchString: inputText));
      case _SearchTab.food:
        _foodBloc.add(SearchFoodInputChangedEvent(searchString: inputText));
      case _SearchTab.myFoods || _SearchTab.recent:
        break;
    }
  }
}

class _PickableMealCard extends StatelessWidget {
  final MealEntity meal;
  final void Function(MealEntity meal) onTap;

  /// Set on the Recently tab: adds a menu that takes the food off it.
  final VoidCallback? onRemoveFromRecents;

  const _PickableMealCard({
    required this.meal,
    required this.onTap,
    this.onRemoveFromRecents,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final palette = isDark ? AppPalette.dark : AppPalette.light;
    final accent = Theme.of(context).colorScheme.primary;
    final textTheme = Theme.of(context).textTheme;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Dimens.spacing8, vertical: Dimens.spacing4),
      child: AppCard(
        padding: EdgeInsets.zero,
        child: InkWell(
          borderRadius: Dimens.borderRadiusL,
          onTap: () => onTap(meal),
          child: Padding(
            padding: const EdgeInsets.all(Dimens.spacing12),
            child: Row(
              children: [
                FoodThumbnail.of(meal),
                const SizedBox(width: Dimens.spacing12),
                Expanded(
                  child: FoodRowText(
                    name: meal.name ?? '?',
                    brand: meal.brands,
                    nameStyle: textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                    detailStyle: textTheme.bodySmall,
                    detail: FoodDetailText(
                      foodEnergyText(context, meal),
                      style: textTheme.bodySmall?.copyWith(
                        color: palette.textMuted,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: Dimens.spacing8),
                if (onRemoveFromRecents != null)
                  Semantics(
                    identifier: 'ingredient-recent-menu',
                    child: PopupMenuButton<String>(
                      tooltip: MaterialLocalizations.of(
                        context,
                      ).showMenuTooltip,
                      icon: Icon(
                        Icons.more_vert_rounded,
                        color: palette.textMuted,
                      ),
                      onSelected: (_) => onRemoveFromRecents!(),
                      itemBuilder: (_) => [
                        PopupMenuItem(
                          value: 'remove',
                          child: Text(S.of(context).recentRemoveLabel),
                        ),
                      ],
                    ),
                  ),
                Icon(Icons.add_circle_outline_rounded, color: accent, size: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
