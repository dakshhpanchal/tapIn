import 'dart:async';

import 'package:flutter/material.dart';
import 'package:logging/logging.dart';
import 'package:opennutritracker/core/data/data_source/config_data_source.dart';
import 'package:opennutritracker/core/domain/entity/intake_type_entity.dart';
import 'package:opennutritracker/core/domain/usecase/get_config_usecase.dart';
import 'package:opennutritracker/core/presentation/widgets/empty_hint.dart';
import 'package:opennutritracker/core/presentation/widgets/meal_type_sheet.dart';
import 'package:opennutritracker/core/presentation/widgets/page_title.dart';
import 'package:opennutritracker/core/styles/app_palette.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/core/utils/navigation_options.dart';
import 'package:opennutritracker/features/add_meal/presentation/add_meal_type.dart';
import 'package:opennutritracker/features/add_meal/presentation/widgets/meal_item_card.dart';
import 'package:opennutritracker/features/meal_detail/meal_detail_screen.dart';
import 'package:opennutritracker/features/recipes/domain/my_foods.dart';
import 'package:opennutritracker/features/recipes/domain/saved_meals.dart';
import 'package:opennutritracker/features/recipes/presentation/food_actions.dart';
import 'package:opennutritracker/features/recipes/presentation/screens/recipe_detail_screen.dart';
import 'package:opennutritracker/features/recipes/presentation/screens/saved_meal_screen.dart';
import 'package:opennutritracker/features/recipes/presentation/widgets/new_food_mode_switch.dart';
import 'package:opennutritracker/features/recipes/presentation/widgets/saved_meal_card.dart';
import 'package:opennutritracker/generated/l10n.dart';

class RecipesPageArguments {
  /// The Diary day to add to; today when null.
  final DateTime? day;

  const RecipesPageArguments({this.day});
}

/// "My Foods": everything the user made or saved, by kind. Foods with their
/// nutrition typed in, recipes, and meals of several foods.
class RecipesPage extends StatefulWidget {
  const RecipesPage({super.key});

  @override
  State<RecipesPage> createState() => _RecipesPageState();
}

class _RecipesPageState extends State<RecipesPage>
    with SingleTickerProviderStateMixin {
  final _log = Logger('RecipesPage');
  final _myFoods = locator<MyFoods>();
  final _config = locator<ConfigDataSource>();
  final _search = TextEditingController();
  late final TabController _tabs;
  late final StreamSubscription<void> _changes;
  late MyFoodsSort _sort;
  late MyFoodsTab _rememberedTab;
  bool _usesImperialUnits = false;

  List<MyFoodItem>? _items;
  bool _failed = false;
  int _loads = 0;
  String? _tag;
  final Set<String> _selected = {};

  @override
  void initState() {
    super.initState();
    final config = _config.getConfigNow();
    _sort = MyFoodsSort.named(config.myFoodsSort);
    _rememberedTab = MyFoodsTab.named(config.myFoodsTab);
    _tabs = TabController(
      length: MyFoodsTab.values.length,
      initialIndex: _rememberedTab.index,
      vsync: this,
    )..addListener(_onTab);
    _changes = _myFoods.watch().listen((_) => _load());
    unawaited(_load());
    unawaited(_loadUnits());
  }

  Future<void> _loadUnits() async {
    final config = await locator<GetConfigUsecase>().getConfig();
    if (mounted) {
      setState(() => _usesImperialUnits = config.usesImperialFoodUnits);
    }
  }

  @override
  void dispose() {
    unawaited(_changes.cancel());
    _tabs.dispose();
    _search.dispose();
    super.dispose();
  }

  void _onTab() {
    final tab = MyFoodsTab.values[_tabs.index];
    if (tab == _rememberedTab) return;
    _rememberedTab = tab;
    unawaited(_config.setConfigMyFoodsView(tab: tab.name));
    // What was ticked on the other tab is no longer in view.
    setState(_selected.clear);
  }

  Future<void> _load() async {
    final load = ++_loads;
    List<MyFoodItem>? items;
    try {
      items = await _myFoods.load();
    } catch (e, st) {
      _log.severe('Could not load My Foods', e, st);
    }
    // A later change is already being loaded.
    if (!mounted || load != _loads) return;
    setState(() {
      _failed = items == null;
      _items = items ?? _items;
      final keys = {for (final item in _items ?? const <MyFoodItem>[]) item.key};
      _selected.retainAll(keys);
    });
  }

  /// Opens a screen that can add to My Foods. What was added there is shown,
  /// also when it belongs on another tab than the open one.
  Future<void> _addThrough(Future<Object?> Function() open) async {
    final before = {for (final item in _items ?? const <MyFoodItem>[]) item.key};
    await open();
    await _load();
    if (!mounted) return;
    final added = [
      for (final item in _items ?? const <MyFoodItem>[])
        if (!before.contains(item.key)) item,
    ];
    if (added.isEmpty || added.any(_rememberedTab.holds)) return;
    // A food made on the way to a recipe or a meal is not the one to show.
    _tabs.animateTo(
      [
        MyFoodsTab.meals,
        MyFoodsTab.recipes,
        MyFoodsTab.foods,
      ].firstWhere((tab) => added.any(tab.holds)).index,
    );
  }

  DateTime? get _day =>
      (ModalRoute.of(context)?.settings.arguments as RecipesPageArguments?)
          ?.day;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final palette = Theme.of(context).brightness == Brightness.dark
        ? AppPalette.dark
        : AppPalette.light;
    final items = _items;
    return Scaffold(
      appBar: AppBar(
        title: PageTitle(s.myFoodsLabel),
        actions: [
          _sortButton(s),
          Semantics(
            identifier: 'my-foods-import',
            child: IconButton(
              tooltip: s.importRecipeLabel,
              icon: const Icon(Icons.qr_code_scanner_outlined),
              onPressed: () => _addThrough(
                () => Navigator.of(
                  context,
                ).pushNamed(NavigationOptions.importRecipeScannerRoute),
              ),
            ),
          ),
          Semantics(
            identifier: 'my-foods-new',
            child: IconButton(
              tooltip: s.newFoodLabel,
              icon: const Icon(Icons.add),
              onPressed: () => _addThrough(
                () => openNewFood(
                  context,
                  // The form for what is on screen.
                  switch (_rememberedTab) {
                    MyFoodsTab.recipes => NewFoodMode.ingredients,
                    MyFoodsTab.meals => NewFoodMode.meal,
                    _ => NewFoodMode.nutrition,
                  },
                  usesImperialUnits: _usesImperialUnits,
                ),
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              Dimens.spacing16,
              Dimens.spacing12,
              Dimens.spacing16,
              Dimens.spacing4,
            ),
            child: _searchField(s, palette),
          ),
          TabBar(
            controller: _tabs,
            indicatorSize: TabBarIndicatorSize.tab,
            labelPadding: const EdgeInsets.symmetric(
              horizontal: Dimens.spacing4,
            ),
            tabs: [
              for (final tab in MyFoodsTab.values)
                Semantics(
                  identifier: 'my-foods-tab-${tab.name}',
                  child: Tab(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(_tabName(s, tab)),
                    ),
                  ),
                ),
            ],
          ),
          if (_selected.isNotEmpty) _selectionBar(s),
          Expanded(
            child: items == null
                ? Center(
                    child: _failed
                        ? Padding(
                            padding: const EdgeInsets.all(Dimens.spacing32),
                            child: Text(
                              s.recipesLoadErrorLabel,
                              textAlign: TextAlign.center,
                            ),
                          )
                        : const CircularProgressIndicator(),
                  )
                : TabBarView(
                    controller: _tabs,
                    children: [
                      for (final tab in MyFoodsTab.values)
                        _tabView(tab, items, s),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  static String _tabName(S s, MyFoodsTab tab) => switch (tab) {
    MyFoodsTab.all => s.recipesFilterAllLabel,
    MyFoodsTab.foods => s.myFoodsTabFoods,
    MyFoodsTab.recipes => s.recipesLabel,
    MyFoodsTab.meals => s.myFoodsTabMeals,
  };

  Widget _sortButton(S s) => Semantics(
    identifier: 'my-foods-sort',
    child: PopupMenuButton<MyFoodsSort>(
      tooltip: s.diarySortByLabel,
      icon: const Icon(Icons.sort_rounded),
      shape: Dimens.shapeM,
      initialValue: _sort,
      onSelected: (sort) {
        setState(() => _sort = sort);
        unawaited(_config.setConfigMyFoodsView(sort: sort.name));
      },
      itemBuilder: (_) => [
        for (final sort in MyFoodsSort.values)
          CheckedPopupMenuItem(
            value: sort,
            checked: sort == _sort,
            child: Text(switch (sort) {
              MyFoodsSort.added => s.sortRecentlyAdded,
              MyFoodsSort.eaten => s.sortRecentlyEaten,
              MyFoodsSort.mostEaten => s.sortMostEaten,
              MyFoodsSort.nameAsc => s.sortNameAsc,
              MyFoodsSort.nameDesc => s.sortNameDesc,
            }),
          ),
      ],
    ),
  );

  Widget _searchField(S s, AppPalette palette) {
    const border = OutlineInputBorder(
      borderRadius: Dimens.borderRadiusM,
      borderSide: BorderSide.none,
    );
    return TextField(
      controller: _search,
      onChanged: (_) => setState(() {}),
      decoration: InputDecoration(
        isDense: true,
        filled: true,
        fillColor: palette.surfaceMuted,
        hintText: s.searchLabel,
        prefixIcon: Icon(Icons.search_rounded, color: palette.textMuted),
        suffixIcon: _search.text.isNotEmpty
            ? IconButton(
                icon: Icon(Icons.clear_rounded, color: palette.textMuted),
                onPressed: () => setState(_search.clear),
              )
            : null,
        border: border,
        enabledBorder: border,
      ),
    );
  }

  Widget _tabView(MyFoodsTab tab, List<MyFoodItem> items, S s) {
    final held = items.where(tab.holds).toList();
    if (held.isEmpty) return _emptyTab(tab, s);

    final tags = tab == MyFoodsTab.recipes
        ? ({for (final item in held) ...item.recipe!.tags}.toList()..sort())
        : const <String>[];
    final tag = tags.contains(_tag) ? _tag : null;
    final query = _search.text.trim();
    final shown = _sort.apply(
      held.where(
        (item) =>
            (query.isEmpty || item.matches(query)) &&
            (tag == null || item.recipe!.tags.contains(tag)),
      ),
    );
    return Column(
      children: [
        if (tags.isNotEmpty) _tagChips(tags, tag, s),
        Expanded(
          child: shown.isEmpty
              ? Center(
                  child: SingleChildScrollView(
                    child: EmptyHint(
                      icon: Icons.search_off_rounded,
                      title: s.noResultsFound,
                    ),
                  ),
                )
              : Semantics(
                  identifier: 'my-foods-list',
                  container: true,
                  child: ListView.builder(
                    key: PageStorageKey('my-foods-${tab.name}'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: Dimens.spacing16,
                      vertical: Dimens.spacing8,
                    ),
                    itemCount: shown.length,
                    itemBuilder: (_, i) => _row(shown[i]),
                  ),
                ),
        ),
      ],
    );
  }

  Widget _tagChips(List<String> tags, String? active, S s) {
    Widget chip(String label, String? tag) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: Dimens.spacing4),
      child: ChoiceChip(
        label: Text(label),
        showCheckmark: false,
        selected: active == tag,
        onSelected: (_) => setState(() => _tag = tag),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(top: Dimens.spacing8),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: Dimens.spacing12),
        child: Row(
          children: [
            chip(s.recipesFilterAllLabel, null),
            for (final tag in tags) chip(tag, tag),
          ],
        ),
      ),
    );
  }

  Widget _emptyTab(MyFoodsTab tab, S s) {
    final (icon, title, hint) = switch (tab) {
      MyFoodsTab.all => (
        Icons.restaurant_rounded,
        s.myFoodsEmptyLabel,
        s.myFoodsEmptyHint,
      ),
      MyFoodsTab.foods => (
        Icons.restaurant_rounded,
        s.myFoodsEmptyLabel,
        s.myFoodsNoFoodsHint,
      ),
      MyFoodsTab.recipes => (
        Icons.menu_book_rounded,
        s.myFoodsNoRecipesLabel,
        s.recipesEmptyHint,
      ),
      MyFoodsTab.meals => (
        Icons.dining_rounded,
        s.myFoodsNoMealsLabel,
        s.myFoodsNoMealsHint,
      ),
    };
    return Center(
      child: SingleChildScrollView(
        child: EmptyHint(icon: icon, title: title, subtitle: hint),
      ),
    );
  }

  Widget _row(MyFoodItem item) {
    final selecting = _selected.isNotEmpty;
    void toggle() => setState(() {
      if (!_selected.remove(item.key)) _selected.add(item.key);
    });
    final selected = selecting ? _selected.contains(item.key) : null;
    final saved = item.savedMeal;
    if (saved != null) {
      return SavedMealCard(
        key: ValueKey(item.key),
        meal: saved,
        selected: selected,
        onTap: selecting ? toggle : () => _open(item),
        onAdd: () => _add(item),
        onLongPress: toggle,
      );
    }
    return MealItemCard(
      key: ValueKey(item.key),
      day: _day ?? DateTime.now(),
      mealEntity: item.meal!,
      addMealType: AddMealType.breakfastType,
      usesImperialUnits: _usesImperialUnits,
      selected: selected,
      onTap: selecting ? toggle : () => _open(item),
      onAdd: () => _add(item),
      onLongPress: toggle,
    );
  }

  /// The + of a row: asks which meal, then how much.
  Future<void> _add(MyFoodItem item) async {
    final type = await pickMealType(context);
    if (type != null && mounted) _openToAdd(item, type);
  }

  void _open(MyFoodItem item) {
    final recipe = item.recipe;
    if (recipe == null) return _openToAdd(item, null);
    Navigator.of(context).pushNamed(
      NavigationOptions.recipeDetailRoute,
      arguments: RecipeDetailArguments(recipeId: recipe.id, day: _day),
    );
  }

  void _openToAdd(MyFoodItem item, IntakeTypeEntity? type) {
    final saved = item.savedMeal;
    if (saved != null) {
      Navigator.of(context).pushNamed(
        NavigationOptions.savedMealRoute,
        arguments: SavedMealArguments(
          mealId: saved.id,
          intakeType: type,
          day: _day,
        ),
      );
      return;
    }
    Navigator.of(context).pushNamed(
      NavigationOptions.mealDetailRoute,
      arguments: MealDetailScreenArguments(
        item.meal!,
        type ?? IntakeTypeEntity.breakfast,
        _day ?? DateTime.now(),
        _usesImperialUnits,
        pickMeal: type == null,
      ),
    );
  }

  Widget _selectionBar(S s) {
    final accent = Theme.of(context).colorScheme.primary;
    return Container(
      margin: const EdgeInsets.fromLTRB(
        Dimens.spacing16,
        Dimens.spacing8,
        Dimens.spacing16,
        0,
      ),
      padding: const EdgeInsets.symmetric(
        horizontal: Dimens.spacing8,
        vertical: Dimens.spacing4,
      ),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.12),
        borderRadius: Dimens.borderRadiusM,
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: s.dialogCancelLabel,
            icon: Icon(Icons.close_rounded, color: accent),
            onPressed: () => setState(_selected.clear),
          ),
          Expanded(
            child: Text(
              s.selectionCountLabel(_selected.length),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: Theme.of(context).colorScheme.primaryText,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Semantics(
            identifier: 'my-foods-delete-selected',
            child: IconButton(
              tooltip: s.dialogDeleteLabel,
              icon: Icon(Icons.delete_outline_rounded, color: accent),
              onPressed: _deleteSelected,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _deleteSelected() async {
    final chosen = [
      for (final item in _items ?? const <MyFoodItem>[])
        if (_selected.contains(item.key)) item,
    ];
    if (!await confirmDeleteFoods(context, chosen.length)) return;
    for (final item in chosen) {
      final saved = item.savedMeal;
      if (saved != null) {
        await locator<SavedMeals>().delete(saved.id);
      } else {
        await deleteFood(item.meal!);
      }
    }
    if (mounted) setState(_selected.clear);
  }
}
