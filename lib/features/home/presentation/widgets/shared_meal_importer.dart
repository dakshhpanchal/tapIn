import 'dart:async';

import 'package:flutter/material.dart';
import 'package:opennutritracker/core/data/data_source/custom_meal_data_source.dart';
import 'package:opennutritracker/core/data/data_source/remote_search_cache_data_source.dart';
import 'package:opennutritracker/core/data/dbo/meal_dbo.dart';
import 'package:opennutritracker/core/domain/entity/intake_type_entity.dart';
import 'package:opennutritracker/core/domain/usecase/get_config_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/save_recipe_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/compute_recipe_nutrition_usecase.dart';
import 'package:opennutritracker/core/utils/id_generator.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/presentation/add_meal_type.dart';
import 'package:opennutritracker/features/diary/presentation/bloc/calendar_day_bloc.dart';
import 'package:opennutritracker/features/diary/presentation/bloc/diary_bloc.dart';
import 'package:opennutritracker/features/home/domain/entity/shared_meal_payload.dart';
import 'package:opennutritracker/features/home/presentation/bloc/home_bloc.dart';
import 'package:opennutritracker/features/meal_detail/presentation/bloc/meal_detail_bloc.dart';
import 'package:opennutritracker/features/recipes/presentation/bloc/recipes_bloc.dart';
import 'package:opennutritracker/features/scanner/domain/usecase/search_product_by_barcode_usecase.dart';
import 'package:opennutritracker/features/settings/presentation/bloc/custom_meals_bloc.dart';
import 'package:opennutritracker/features/home/presentation/widgets/shared_meal_import_dialogs.dart';
import 'package:opennutritracker/core/domain/entity/saved_meal_entity.dart';
import 'package:opennutritracker/features/recipes/domain/saved_meals.dart';
import 'package:opennutritracker/features/recipes/presentation/widgets/saved_meal_name_dialog.dart';
import 'package:opennutritracker/generated/l10n.dart';

class SharedMealImporter {
  final BuildContext context;

  /// Where they are logged; null when they are only saved to My Foods.
  final IntakeTypeEntity? _intakeTypeEntity;
  final AddMealType? _addMealType;
  final DateTime? _day;
  final MealDetailBloc _mealDetailBloc = locator<MealDetailBloc>();
  final SearchProductByBarcodeUseCase _searchProductByBarcodeUseCase =
      locator<SearchProductByBarcodeUseCase>();

  SharedMealImporter(
    this.context,
    this._intakeTypeEntity,
    this._addMealType,
    this._day,
  );

  SharedMealImporter.toMyFoods(this.context)
    : _intakeTypeEntity = null,
      _addMealType = null,
      _day = null;

  /// Saves [payload] to My Foods without logging it: a single food or recipe
  /// as itself, several together as a meal. True when something was saved.
  Future<bool> saveToMyFoods(SharedMealPayload payload) async {
    if (_busy || !context.mounted) return false;
    _busy = true;
    try {
      final prepared = await _prepare(payload);
      if (prepared == null || !context.mounted) return false;
      final (all, usesImperialUnits) = prepared;
      final found = [
        for (final item in all)
          if (item.meal != null) item,
      ];
      final asOne = payload.name == null && all.length == 1;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => SharedMealPreviewDialog(
          items: all,
          mealType: payload.name ?? S.of(context).myFoodsLabel,
          usesImperialUnits: usesImperialUnits,
          toMyFoods: true,
        ),
      );
      if (confirmed != true || !context.mounted || found.isEmpty) return false;
      if (asOne) {
        final one = found.single;
        if (one.recipe != null) {
          await _saveRecipe(one);
        } else {
          final foods = locator<CustomMealDataSource>();
          final meal = one.meal!;
          // Scanned twice, or back from a friend: a food already here keeps
          // what it says now, and this one goes beside it.
          final taken =
              foods.getCustomMeal(meal.code ?? meal.name ?? '') != null;
          await foods.saveCustomMeal(
            MealDBO.fromMealEntity(
              meal.asOwnFood(code: taken ? IdGenerator.getUniqueID() : null),
            ),
          );
        }
        return true;
      }
      final name =
          payload.name ??
          await askSavedMealName(context, S.of(context).mealKindLabel);
      if (name == null) return false;
      await locator<SavedMeals>().create(name, [
        for (final item in found)
          SavedMealItem(
            meal: item.meal!,
            amount: item.amount,
            unit: item.unit,
          ),
      ]);
      return true;
    } finally {
      _busy = false;
    }
  }

  Future<(List<SharedMealPreviewItem>, bool)?> _prepare(
    SharedMealPayload payload,
  ) => _withProgress(
    () async => (
      await _prepareItems(payload),
      (await locator<GetConfigUsecase>().getConfig()).usesImperialFoodUnits,
    ),
    cancellable: true,
  );

  Future<void> _saveRecipe(SharedMealPreviewItem item) =>
      locator<SaveRecipeUseCase>().save(
        item.recipe!,
        totalWeightOverridden: item.totalWeightOverridden,
      );

  Future<bool> importCode(String raw) async {
    try {
      final payload = SharedMealPayload.fromJsonString(raw);
      return await importPayload(payload);
    } on SharedMealParseException {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(S.of(context).importMealErrorLabel)),
        );
      }
      return false;
    }
  }

  bool _busy = false;

  /// Runs [action] behind a progress dialog. A [cancellable] dialog can be
  /// dismissed with Back, a tap outside or its Cancel button; that returns
  /// null at once and the action's eventual result is ignored. Writes are
  /// never cancellable, so a half-imported meal cannot be abandoned.
  Future<T?> _withProgress<T>(
    Future<T> Function() action, {
    bool cancellable = false,
  }) async {
    final navigator = Navigator.of(context);
    final route = DialogRoute<void>(
      context: context,
      barrierDismissible: cancellable,
      builder: (dialogContext) => PopScope(
        canPop: cancellable,
        child: AlertDialog(
          scrollable: true,
          content: const SizedBox(
            height: 64,
            child: Center(child: CircularProgressIndicator()),
          ),
          actions: [
            if (cancellable)
              Semantics(
                identifier: 'import-meal-prepare-cancel',
                child: TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: Text(S.of(dialogContext).dialogCancelLabel),
                ),
              ),
          ],
        ),
      ),
    );
    final result = Completer<T?>();
    unawaited(navigator.push(route).then((_) {
      if (!result.isCompleted) result.complete(null);
    }));
    action().then((value) {
      if (!result.isCompleted) result.complete(value);
    }, onError: (Object e, StackTrace st) {
      if (!result.isCompleted) result.completeError(e, st);
    });
    try {
      return await result.future;
    } finally {
      if (route.isActive) navigator.removeRoute(route);
    }
  }

  Future<bool> importPayload(SharedMealPayload payload) async {
    if (_busy || !context.mounted) return false;
    _busy = true;
    try {
      final prepared = await _prepare(payload);
      if (prepared == null || !context.mounted) return false;
      final (items, usesImperialUnits) = prepared;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (_) => SharedMealPreviewDialog(
          items: items,
          mealType: _addMealType!.getTypeName(context),
          usesImperialUnits: usesImperialUnits,
        ),
      );
      if (confirmed != true || !context.mounted) return false;
      final completed = await _withProgress(() => _importItems(items));
      if (completed != true || !context.mounted) return false;
      _refreshPages();
      return true;
    } finally {
      _busy = false;
    }
  }

  Future<List<SharedMealPreviewItem>> _prepareItems(
      SharedMealPayload payload) async {
    final items = <SharedMealPreviewItem>[
      for (final item in payload.items)
        SharedMealPreviewItem(
          meal: item.toMealEntity(),
          amount: item.amount,
          unit: item.unit,
        ),
    ];
    for (final item in payload.recipes) {
      final recipe = item.recipe.toRecipeEntity();
      final totalWeightOverridden = item.recipe.totalWeightOverridden;
      // Match SaveRecipeUseCase's calculation before showing the preview,
      // keeping a hand-entered total weight (#1194).
      final nutrition = locator<ComputeRecipeNutritionUseCase>().compute(
        recipe.ingredients,
        totalWeightOverride:
            totalWeightOverridden ? recipe.totalWeightG : null,
      );
      final prepared = recipe.copyWith(
        totalWeightG: nutrition.totalWeightG,
        aggregatedNutrimentsPer100: nutrition.perHundredG,
      );
      items.add(SharedMealPreviewItem(
        meal: prepared.toMealEntity(),
        recipe: prepared,
        totalWeightOverridden: totalWeightOverridden,
        amount: item.amount,
        unit: item.unit,
      ));
    }
    final offItems = await Future.wait(payload.offRefs.map((ref) async {
      MealEntity? meal;
      try {
        // No retry here: OFFDataSource already makes three attempts.
        meal = await _searchProductByBarcodeUseCase
            .searchProductByBarcode(ref.barcode);
      } catch (_) {
        // Keep the failed reference visible so the user can review omissions.
      }
      return SharedMealPreviewItem(
        meal: meal,
        barcode: ref.barcode,
        amount: ref.amount,
        unit: ref.unit,
      );
    }));
    return [...items, ...offItems];
  }

  Future<bool> _importItems(List<SharedMealPreviewItem> items) async {
    for (final item in items) {
      if (!context.mounted) return false;
      final meal = item.meal;
      if (meal == null) continue;
      if (item.recipe != null) {
        await _saveRecipe(item);
      } else if (item.barcode == null) {
        if (meal.source == MealSourceEntity.fdc) {
          await locator<RemoteSearchCacheDataSource>()
              .cache(MealDBO.fromMealEntity(meal));
        } else {
          await locator<CustomMealDataSource>()
              .saveCustomMeal(MealDBO.fromMealEntity(meal));
        }
      }
      if (!context.mounted) return false;
      await _mealDetailBloc.addIntake(
        context,
        item.unit,
        item.amount.toString(),
        _intakeTypeEntity!,
        meal,
        _day!,
      );
    }
    return true;
  }

  void _refreshPages() {
    locator<HomeBloc>().add(const LoadItemsEvent());
    locator<DiaryBloc>().add(const LoadDiaryYearEvent());
    locator<CalendarDayBloc>().add(RefreshCalendarDayEvent());
    // The shared meal may have populated the user's custom-meal box and/or
    // recipe box. Refresh those screens so the new entries surface
    // immediately when the user navigates back.
    locator<CustomMealsBloc>().add(LoadCustomMealsEvent());
    locator<RecipesBloc>().add(const LoadRecipesEvent());
  }
}
