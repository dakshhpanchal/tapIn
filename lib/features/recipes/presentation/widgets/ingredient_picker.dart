import 'package:flutter/material.dart';
import 'package:opennutritracker/core/presentation/widgets/page_title.dart';
import 'package:opennutritracker/core/utils/navigation_options.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/recipes/presentation/widgets/food_search_tab_view.dart';
import 'package:opennutritracker/features/recipes/presentation/widgets/new_food_mode_switch.dart';
import 'package:opennutritracker/features/scanner/scanner_screen.dart';
import 'package:opennutritracker/generated/l10n.dart';

/// Lets the user search, scan or create one ingredient, or with [forMeal] one
/// food of a saved meal.
Future<MealEntity?> pickIngredient(
  BuildContext context, {
  bool forMeal = false,
}) {
  // Otherwise the field typed in before gets the keyboard back on return.
  FocusManager.instance.primaryFocus?.unfocus();
  final s = S.of(context);
  return Navigator.of(context).push<MealEntity>(
    MaterialPageRoute(
      builder: (searchContext) => Scaffold(
        appBar: AppBar(
          title: PageTitle(
            forMeal ? s.savedMealAddFoodAction : s.recipeAddIngredientLabel,
          ),
        ),
        body: FoodSearchTabView(
          createLabel: forMeal
              ? s.newFoodLabel
              : s.recipeCreateCustomIngredientLabel,
          onMealSelected: (meal) => Navigator.of(searchContext).pop(meal),
          onCreateCustomPressed: () async {
            final created = await openNewFood(
              searchContext,
              NewFoodMode.nutrition,
              showModeSwitch: false,
            );
            if (created is MealEntity && searchContext.mounted) {
              Navigator.of(searchContext).pop(created);
            }
          },
          onBarcodePressed: () async {
            // Push the scanner in pick-mode — it pops a MealEntity back to
            // us instead of routing into the meal-detail logging flow. We
            // then thread the scanned meal through the same code path the
            // tap-to-pick handler uses, so the quantity dialog runs
            // identically whether the user typed or scanned.
            final scannedMeal = await Navigator.of(searchContext).pushNamed(
              NavigationOptions.scannerRoute,
              arguments: ScannerScreenArguments.pick(),
            );
            if (scannedMeal is MealEntity && searchContext.mounted) {
              Navigator.of(searchContext).pop(scannedMeal);
            }
          },
        ),
      ),
    ),
  );
}
