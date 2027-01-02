import 'dart:async';

import 'package:flutter/material.dart';
import 'package:opennutritracker/core/data/data_source/custom_meal_data_source.dart';
import 'package:opennutritracker/core/data/repository/recipe_repository.dart';
import 'package:opennutritracker/core/domain/entity/intake_type_entity.dart';
import 'package:opennutritracker/core/domain/entity/recipe_entity.dart';
import 'package:opennutritracker/core/domain/entity/saved_meal_entity.dart';
import 'package:opennutritracker/core/domain/usecase/delete_recipe_usecase.dart';
import 'package:opennutritracker/core/presentation/widgets/share_qr_dialog.dart';
import 'package:opennutritracker/core/styles/app_palette.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/core/utils/id_generator.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/core/utils/navigation_options.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/edit_meal/presentation/edit_meal_screen.dart';
import 'package:opennutritracker/features/home/domain/entity/shared_meal_payload.dart';
import 'package:opennutritracker/features/meal_detail/presentation/bloc/meal_detail_bloc.dart';
import 'package:opennutritracker/features/recipes/domain/entity/shared_recipe_payload.dart';
import 'package:opennutritracker/features/recipes/domain/saved_meals.dart';
import 'package:opennutritracker/features/recipes/presentation/bloc/recipes_bloc.dart';
import 'package:opennutritracker/features/recipes/presentation/screens/recipe_builder_screen.dart';
import 'package:opennutritracker/features/recipes/presentation/screens/saved_meal_editor_screen.dart';
import 'package:opennutritracker/features/settings/presentation/bloc/custom_meals_bloc.dart';
import 'package:opennutritracker/generated/l10n.dart';

/// What the ⋮ menu of a food offers, in the order it is shown.
enum FoodAction {
  edit(Icons.edit_outlined),
  saveToMyFoods(Icons.bookmark_add_outlined),
  duplicate(Icons.copy_outlined),
  share(Icons.share_outlined),
  delete(Icons.delete_outline_rounded),
  removeFromRecents(Icons.history_toggle_off_rounded);

  final IconData icon;
  const FoodAction(this.icon);

  String label(S s) => switch (this) {
    edit => s.editAction,
    saveToMyFoods => s.saveToMyFoodsAction,
    duplicate => s.duplicateRecipeLabel,
    share => s.shareAction,
    delete => s.dialogDeleteLabel,
    removeFromRecents => s.recentRemoveLabel,
  };

  /// For one of the user's own: a food, a recipe or a saved meal.
  static const own = [edit, duplicate, share, delete];
}

/// The saved recipe behind [meal], or null when it is not one.
RecipeEntity? savedRecipeOf(MealEntity meal) {
  final id = meal.code;
  return meal.source == MealSourceEntity.recipe &&
          id != null &&
          locator.isRegistered<RecipeRepository>()
      ? locator<RecipeRepository>().getRecipeById(id)
      : null;
}

/// Whether [meal] is in My Foods: one of the user's own foods or recipes that
/// has not been deleted. A Quick Add is only in the Diary.
bool isInMyFoods(MealEntity meal) => switch (meal.source) {
  MealSourceEntity.recipe => savedRecipeOf(meal) != null,
  MealSourceEntity.custom =>
    locator.isRegistered<CustomMealDataSource>() &&
        locator<CustomMealDataSource>().getCustomMeal(
              meal.code ?? meal.name ?? '',
            ) !=
            null,
  _ => false,
};

List<FoodAction> foodActionsFor(
  MealEntity meal, {
  bool canRemoveFromRecents = false,
}) => [
  if (isInMyFoods(meal)) ...FoodAction.own else FoodAction.saveToMyFoods,
  if (canRemoveFromRecents) FoodAction.removeFromRecents,
];

/// The ⋮ button of a food, on every screen that shows one.
class FoodMenuButton extends StatelessWidget {
  final List<FoodAction> Function() actions;
  final ValueChanged<FoodAction> onSelected;

  const FoodMenuButton({
    super.key,
    required this.actions,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final palette = Theme.of(context).brightness == Brightness.dark
        ? AppPalette.dark
        : AppPalette.light;
    return Semantics(
      identifier: 'food-menu',
      child: PopupMenuButton<FoodAction>(
        tooltip: MaterialLocalizations.of(context).showMenuTooltip,
        icon: const Icon(Icons.more_vert_rounded),
        iconColor: palette.textMuted,
        shape: Dimens.shapeM,
        onSelected: onSelected,
        itemBuilder: (context) => [
          for (final action in actions())
            PopupMenuItem(
              value: action,
              child: Semantics(
                identifier: 'food-action-${action.name}',
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(action.icon),
                    const SizedBox(width: Dimens.spacing12),
                    Flexible(child: Text(action.label(S.of(context)))),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// What came of an action on a food.
class FoodActionResult {
  /// The food after an edit, or the user's own version just saved of it.
  final MealEntity? saved;
  final bool deleted;

  const FoodActionResult({this.saved, this.deleted = false});
}

/// Carries out [action] on [meal]. Removing from Recents is the list's own
/// affair, so it is not handled here.
Future<FoodActionResult> runFoodAction(
  BuildContext context,
  FoodAction action,
  MealEntity meal, {
  required bool usesImperialUnits,
}) async {
  final recipe = savedRecipeOf(meal);
  switch (action) {
    case FoodAction.edit:
      if (recipe != null) {
        await _openRecipe(context, recipe);
        final now = savedRecipeOf(meal);
        return FoodActionResult(saved: now?.toMealEntity());
      }
      return FoodActionResult(
        saved: await _openFood(context, meal, usesImperialUnits),
      );
    case FoodAction.saveToMyFoods:
      final full = await _withAllDetails(context, meal);
      if (full == null || !context.mounted) return const FoodActionResult();
      return FoodActionResult(
        saved: await _openFood(context, full, usesImperialUnits),
      );
    case FoodAction.duplicate:
      if (recipe != null) {
        await _openRecipe(
          context,
          // An empty id has the editor save it as a new recipe.
          recipe.copyWith(
            id: '',
            name: '${recipe.name} ${S.of(context).duplicateRecipeNameSuffix}',
            createdAt: DateTime.now(),
            clearImagePath: true,
          ),
        );
      } else {
        await _openFood(
          context,
          _copyOf(meal, S.of(context).duplicateRecipeNameSuffix),
          usesImperialUnits,
          isNew: true,
        );
      }
    case FoodAction.share:
      await showDialog<void>(
        context: context,
        builder: (context) => ShareQrDialog(
          title: recipe != null
              ? S.of(context).shareRecipeLabel
              : S.of(context).shareFoodLabel,
          code: recipe != null
              ? SharedRecipePayload.fromRecipe(recipe).toJsonString()
              : SharedMealPayload.ofFood(meal).toJsonString(),
          fileBaseName: recipe != null ? 'recipe_qr' : 'food_qr',
        ),
      );
    case FoodAction.delete:
      if (!await confirmDeleteFoods(context, 1)) {
        return const FoodActionResult();
      }
      await deleteFood(meal);
      return const FoodActionResult(deleted: true);
    case FoodAction.removeFromRecents:
      break;
  }
  return const FoodActionResult();
}

/// Carries out [action] on a saved meal. True when it was deleted.
Future<bool> runSavedMealAction(
  BuildContext context,
  FoodAction action,
  SavedMealEntity meal,
) async {
  switch (action) {
    case FoodAction.edit:
      await Navigator.of(context).pushNamed(
        NavigationOptions.savedMealEditorRoute,
        arguments: SavedMealEditorArguments(existing: meal),
      );
    case FoodAction.duplicate:
      await Navigator.of(context).pushNamed(
        NavigationOptions.savedMealEditorRoute,
        arguments: SavedMealEditorArguments(
          template: meal.copyWith(
            name: '${meal.name} ${S.of(context).duplicateRecipeNameSuffix}',
          ),
        ),
      );
    case FoodAction.share:
      await showDialog<void>(
        context: context,
        builder: (context) => ShareQrDialog(
          title: S.of(context).shareMealLabel,
          code: SharedMealPayload.ofSavedMeal(
            meal,
            recipeRepository: locator<RecipeRepository>(),
          ).toJsonString(),
          fileBaseName: 'meal_qr',
        ),
      );
    case FoodAction.delete:
      if (!await confirmDeleteFoods(context, 1)) return false;
      await locator<SavedMeals>().delete(meal.id);
      return true;
    case FoodAction.saveToMyFoods || FoodAction.removeFromRecents:
      break;
  }
  return false;
}

/// The one question asked before anything in My Foods is deleted.
Future<bool> confirmDeleteFoods(BuildContext context, int count) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(S.of(context).deleteSelectedRecipesConfirmTitle(count)),
        content: Text(S.of(context).foodDeleteKeepsDiaryHint),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(S.of(context).dialogCancelLabel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(S.of(context).dialogDeleteLabel),
          ),
        ],
      ),
    ) ??
    false;

/// Deletes a food or recipe from My Foods; its Diary entries stay.
Future<void> deleteFood(MealEntity meal) async {
  if (meal.source == MealSourceEntity.recipe) {
    await locator<DeleteRecipeUseCase>().delete(meal.code!);
    locator<RecipesBloc>().add(const LoadRecipesEvent());
  } else {
    locator<CustomMealsBloc>().add(
      DeleteCustomMealEvent(meal.code ?? meal.name ?? ''),
    );
  }
}

Future<void> _openRecipe(BuildContext context, RecipeEntity recipe) =>
    Navigator.of(context).pushNamed(
      NavigationOptions.recipeBuilderRoute,
      arguments: RecipeBuilderArguments(existing: recipe),
    );

Future<MealEntity?> _openFood(
  BuildContext context,
  MealEntity meal,
  bool usesImperialUnits, {
  bool isNew = false,
}) async {
  final saved = await Navigator.of(context).pushNamed(
    NavigationOptions.editMealRoute,
    arguments: EditMealScreenArguments(
      DateTime.now(),
      // A recipe that was deleted is saved as a plain food. A photo of one of
      // its ingredients stays with that: removing it here would delete it.
      meal.source == MealSourceEntity.recipe
          ? meal.asOwnFood(
              withPhoto:
                  meal.localImagePath?.contains(meal.code ?? '/') ?? false,
            )
          : meal,
      IntakeTypeEntity.breakfast,
      usesImperialUnits,
      editOnly: true,
      newFood: isNew,
      showModeSwitch: false,
    ),
  );
  return saved is MealEntity ? saved : null;
}

/// A product from a search has only its calories and macros. Its serving and
/// other nutrients are fetched first, so that the saved copy has them too.
/// Null when the user did not want to wait.
Future<MealEntity?> _withAllDetails(
  BuildContext context,
  MealEntity meal,
) async {
  if (meal.source != MealSourceEntity.off ||
      meal.detailed ||
      (meal.code ?? '').isEmpty) {
    return meal;
  }
  final navigator = Navigator.of(context);
  final wait = DialogRoute<void>(
    context: context,
    builder: (_) => const Center(child: CircularProgressIndicator()),
  );
  final bloc = locator<MealDetailBloc>();
  final full = Completer<MealEntity?>();
  void done(MealEntity? value) {
    if (!full.isCompleted) full.complete(value);
  }

  unawaited(navigator.push(wait).then((_) => done(null)));
  unawaited(
    bloc
        .withAllDetails(meal)
        .timeout(const Duration(seconds: 15))
        // Offline, or not found: what is known can still be saved.
        .catchError((_) => meal)
        .then(done),
  );
  final result = await full.future;
  if (wait.isActive) navigator.removeRoute(wait);
  unawaited(bloc.close());
  return result;
}

MealEntity _copyOf(MealEntity meal, String suffix) => MealEntity(
  // Not its barcode: that one belongs to the food it was copied from.
  code: IdGenerator.getUniqueID(),
  name: '${meal.name ?? ''} $suffix',
  brands: meal.brands,
  thumbnailImageUrl: meal.thumbnailImageUrl,
  mainImageUrl: meal.mainImageUrl,
  url: meal.url,
  mealQuantity: meal.mealQuantity,
  mealUnit: meal.mealUnit,
  servingQuantity: meal.servingQuantity,
  servingUnit: meal.servingUnit,
  servingSize: meal.servingSize,
  nutriments: meal.nutriments,
  source: MealSourceEntity.custom,
  detailed: meal.detailed,
);
