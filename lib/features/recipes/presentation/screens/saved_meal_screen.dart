import 'dart:async';

import 'package:flutter/material.dart';
import 'package:opennutritracker/core/data/data_source/config_data_source.dart';
import 'package:opennutritracker/core/domain/entity/intake_type_entity.dart';
import 'package:opennutritracker/core/domain/entity/saved_meal_entity.dart';
import 'package:opennutritracker/core/domain/usecase/get_config_usecase.dart';
import 'package:opennutritracker/core/presentation/widgets/meal_type_sheet.dart';
import 'package:opennutritracker/core/presentation/widgets/page_title.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/core/utils/navigation_options.dart';
import 'package:opennutritracker/core/utils/navigation_predicates.dart';
import 'package:opennutritracker/core/utils/tracked_day_lock.dart';
import 'package:opennutritracker/features/diary/presentation/bloc/calendar_day_bloc.dart';
import 'package:opennutritracker/features/diary/presentation/bloc/diary_bloc.dart';
import 'package:opennutritracker/features/home/presentation/bloc/home_bloc.dart';
import 'package:opennutritracker/features/meal_detail/presentation/bloc/meal_detail_bloc.dart';
import 'package:opennutritracker/features/recipes/domain/saved_meals.dart';
import 'package:opennutritracker/features/recipes/presentation/food_actions.dart';
import 'package:opennutritracker/features/recipes/presentation/widgets/add_to_diary_bar.dart';
import 'package:opennutritracker/features/recipes/presentation/widgets/recipe_nutrition_summary.dart';
import 'package:opennutritracker/features/recipes/presentation/widgets/saved_meal_favourite_button.dart';
import 'package:opennutritracker/features/recipes/presentation/widgets/saved_meal_food_row.dart';
import 'package:opennutritracker/generated/l10n.dart';

class SavedMealArguments {
  final String mealId;

  /// The meal to add to, when that is already known.
  final IntakeTypeEntity? intakeType;

  /// Today when null.
  final DateTime? day;

  const SavedMealArguments({required this.mealId, this.intakeType, this.day});
}

/// A saved meal: its foods, and adding them to the Diary. What is unticked or
/// changed here is for this time only; Edit changes the meal itself.
class SavedMealScreen extends StatefulWidget {
  const SavedMealScreen({super.key});

  @override
  State<SavedMealScreen> createState() => _SavedMealScreenState();
}

class _SavedMealScreenState extends State<SavedMealScreen> {
  final _savedMeals = locator<SavedMeals>();
  late final SavedMealArguments _args;
  late final StreamSubscription<void> _changes;
  SavedMealEntity? _meal;
  List<SavedMealItem> _items = const [];
  Set<int> _leftOut = {};
  bool _usesImperialUnits = false;
  bool _started = false;
  bool _adding = false;

  @override
  void initState() {
    super.initState();
    _changes = _savedMeals.watch().listen((_) => _load());
    if (locator.isRegistered<ConfigDataSource>()) unawaited(_loadUnits());
  }

  Future<void> _loadUnits() async {
    final config = await locator<GetConfigUsecase>().getConfig();
    if (mounted) {
      setState(() => _usesImperialUnits = config.usesImperialFoodUnits);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _args = ModalRoute.of(context)!.settings.arguments! as SavedMealArguments;
    _load();
  }

  @override
  void dispose() {
    unawaited(_changes.cancel());
    super.dispose();
  }

  void _load() {
    if (!mounted || _adding || !_started) return;
    final meal = _savedMeals.getById(_args.mealId);
    // Deleted: the menu that did it closes this page.
    if (meal == null) return;
    setState(() {
      _meal = meal;
      _items = meal.items;
      _leftOut = {};
    });
  }

  List<SavedMealItem> get _chosen => [
    for (final (i, item) in _items.indexed)
      if (!_leftOut.contains(i)) item,
  ];

  @override
  Widget build(BuildContext context) {
    final meal = _meal;
    if (meal == null) return const Scaffold();
    final chosen = meal.copyWith(items: _chosen);
    return PopScope(
      canPop: !_adding,
      child: Scaffold(
        appBar: AppBar(
          title: PageTitle(meal.name),
          actions: [
            SavedMealFavouriteButton(mealId: meal.id),
            FoodMenuButton(
              actions: () => FoodAction.own,
              onSelected: (action) async {
                final deleted = await runSavedMealAction(context, action, meal);
                if (deleted && context.mounted) Navigator.of(context).pop();
              },
            ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.all(Dimens.spacing16),
          children: [
            RecipeNutritionSummary.ofMeal(chosen),
            const SizedBox(height: Dimens.spacing24),
            Text(
              S.of(context).myFoodsTabFoods,
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: Dimens.spacing8),
            for (final (i, item) in _items.indexed)
              SavedMealFoodRow(
                item: item,
                usesImperialUnits: _usesImperialUnits,
                enabled: !_leftOut.contains(i),
                onTap: () => _changeAmount(i),
                trailing: Semantics(
                  identifier: 'saved-meal-tick',
                  child: Checkbox(
                    value: !_leftOut.contains(i),
                    onChanged: (_) => _toggle(i),
                  ),
                ),
              ),
          ],
        ),
        bottomNavigationBar: AddToDiaryBar(
          identifier: 'saved-meal-add',
          onPressed: _adding || _chosen.isEmpty ? null : _addToDiary,
        ),
      ),
    );
  }

  void _toggle(int i) => setState(() {
    if (!_leftOut.remove(i)) _leftOut.add(i);
  });

  Future<void> _changeAmount(int i) async {
    final before = _items;
    final changed = await askSavedMealAmount(
      context,
      _items[i].meal,
      current: _items[i],
      usesImperialUnits: _usesImperialUnits,
    );
    if (changed == null || !mounted || !identical(before, _items)) return;
    setState(() {
      _items = [..._items]..[i] = changed;
      _leftOut.remove(i);
    });
  }

  Future<void> _addToDiary() async {
    if (_adding) return;
    final type = _args.intakeType ?? await pickMealType(context);
    if (type == null || !mounted || _adding) return;
    setState(() => _adding = true);
    final items = _chosen;
    final day = _args.day ?? DateTime.now();
    final bloc = locator<MealDetailBloc>();
    try {
      // All of them under one lock, so that a profile switch cannot come
      // between two foods of one meal.
      await withTrackedDayLockOnProfile(() async {
        for (final item in items) {
          if (!mounted) return;
          await bloc.addIntake(
            context,
            item.unit,
            item.amount.toString(),
            type,
            item.meal,
            day,
            ingredients: item.ingredients,
          );
        }
      });
      await _savedMeals.markLogged(_args.mealId);
    } finally {
      unawaited(bloc.close());
      locator<HomeBloc>().add(const LoadItemsEvent());
      locator<DiaryBloc>().add(const LoadDiaryYearEvent());
      locator<CalendarDayBloc>().add(const RefreshCalendarDayEvent());
      if (mounted) setState(() => _adding = false);
    }
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(S.of(context).infoAddedIntakeLabel)));
    Navigator.of(
      context,
    ).popUntil(namedRouteOrFirst(NavigationOptions.mainRoute));
  }
}
