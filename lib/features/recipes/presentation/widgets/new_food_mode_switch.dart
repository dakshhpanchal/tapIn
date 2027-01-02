import 'dart:async';

import 'package:flutter/material.dart';
import 'package:opennutritracker/core/domain/entity/intake_type_entity.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/core/utils/navigation_options.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/edit_meal/presentation/edit_meal_screen.dart';
import 'package:opennutritracker/features/recipes/presentation/screens/recipe_builder_screen.dart';
import 'package:opennutritracker/features/recipes/presentation/screens/saved_meal_editor_screen.dart';
import 'package:opennutritracker/generated/l10n.dart';

enum NewFoodMode { nutrition, ingredients, meal }

/// The one "New food" screen is three forms behind a toggle: type in nutrition
/// values, build the food from ingredients, or put foods together as a meal.
/// The creation screens show
/// this under their app bar while a new food is being made; picking the other
/// mode swaps the screen in place.
class NewFoodModeSwitch extends StatelessWidget implements PreferredSizeWidget {
  final NewFoodMode current;
  final bool usesImperialUnits;

  const NewFoodModeSwitch({
    super.key,
    required this.current,
    this.usesImperialUnits = false,
  });

  @override
  Size get preferredSize => const Size.fromHeight(56);

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        Dimens.spacing16,
        0,
        Dimens.spacing16,
        Dimens.spacing8,
      ),
      child: SizedBox(
        width: double.infinity,
        child: SegmentedButton<NewFoodMode>(
          showSelectedIcon: false,
          segments: [
            ButtonSegment(
              value: NewFoodMode.nutrition,
              label: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(s.foodModeNutritionLabel),
              ),
            ),
            ButtonSegment(
              value: NewFoodMode.ingredients,
              label: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(s.foodModeIngredientsLabel),
              ),
            ),
            ButtonSegment(
              value: NewFoodMode.meal,
              label: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(s.foodModeMealLabel),
              ),
            ),
          ],
          selected: {current},
          onSelectionChanged: (picked) {
            if (picked.first == current) return;
            openNewFood(
              context,
              picked.first,
              usesImperialUnits: usesImperialUnits,
              replace: true,
            );
          },
        ),
      ),
    );
  }
}

/// Opens the New food screen in [mode]; [replace] swaps the current screen
/// instead of stacking another on top. [showModeSwitch] hides the toggle for
/// callers that cannot swap to the other mode, like the ingredient picker.
/// With [intakeType] the nutrition form carries on to log the new food to that
/// meal on [day] after saving; without it the food is only saved to My foods.
/// Completes with the saved food when the nutrition form saves one, and only
/// once New food is closed: not when the user swaps to the other mode.
Future<Object?> openNewFood(
  BuildContext context,
  NewFoodMode mode, {
  bool usesImperialUnits = false,
  bool replace = false,
  bool showModeSwitch = true,
  DateTime? day,
  IntakeTypeEntity? intakeType,
}) async {
  final navigator = Navigator.of(context);
  final (String route, Object arguments) = switch (mode) {
    NewFoodMode.ingredients => (
      NavigationOptions.recipeBuilderRoute,
      const RecipeBuilderArguments(newFood: true),
    ),
    NewFoodMode.meal => (
      NavigationOptions.savedMealEditorRoute,
      const SavedMealEditorArguments(newFood: true),
    ),
    NewFoodMode.nutrition => (
      NavigationOptions.editMealRoute,
      EditMealScreenArguments(
        day ?? DateTime.now(),
        MealEntity.empty(),
        intakeType ?? IntakeTypeEntity.breakfast,
        usesImperialUnits,
        editOnly: intakeType == null,
        newFood: true,
        showModeSwitch: showModeSwitch && intakeType == null,
      ),
    ),
  };
  if (replace) {
    final closed = Completer<Object?>();
    final result = navigator.pushReplacementNamed<Object?, Object?>(
      route,
      arguments: arguments,
      result: _SwappedMode(closed.future),
    );
    closed.complete(result);
    return result;
  }
  var result = await navigator.pushNamed<Object?>(route, arguments: arguments);
  while (result is _SwappedMode) {
    result = await result.closed;
  }
  return result;
}

/// What a New food screen returns when the other mode takes its place.
class _SwappedMode {
  final Future<Object?> closed;

  const _SwappedMode(this.closed);
}
