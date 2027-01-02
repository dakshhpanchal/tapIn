import 'package:flutter/material.dart';
import 'package:opennutritracker/core/domain/entity/saved_meal_entity.dart';
import 'package:opennutritracker/core/domain/usecase/compute_recipe_nutrition_usecase.dart';
import 'package:opennutritracker/core/presentation/widgets/food_icon.dart';
import 'package:opennutritracker/core/presentation/widgets/food_row_text.dart';
import 'package:opennutritracker/core/presentation/widgets/intake_card.dart';
import 'package:opennutritracker/core/presentation/widgets/meal_value_unit_text.dart';
import 'package:opennutritracker/core/styles/app_palette.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/core/utils/calc/unit_calc.dart';
import 'package:opennutritracker/core/utils/energy_display.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/recipes/presentation/widgets/ingredient_quantity_dialog.dart';
import 'package:opennutritracker/generated/l10n.dart';

/// Servings in [item], or null when it is measured by weight or volume.
double? _servingsOf(SavedMealItem item) {
  final size = item.meal.scalableServingQuantity;
  return item.unit == 'serving' && size != null ? item.amount / size : null;
}

/// Asks how much of [meal]; [current] is filled in when there is one.
Future<SavedMealItem?> askSavedMealAmount(
  BuildContext context,
  MealEntity meal, {
  SavedMealItem? current,
  required bool usesImperialUnits,
}) async {
  String? unit;
  double? amount;
  if (current != null) {
    final servings = _servingsOf(current);
    if (servings != null) {
      (amount, unit) = (servings, 'serving');
    } else if (meal.isLiquid) {
      (amount, unit) = usesImperialUnits
          ? (UnitCalc.mlToFlOz(current.amount), 'fl.oz')
          : (current.amount, 'ml');
    } else {
      (amount, unit) = usesImperialUnits
          ? (UnitCalc.gToOz(current.amount), 'oz')
          : (current.amount, 'g');
    }
  }
  final picked = await showIngredientQuantityDialog(
    context,
    meal: meal,
    initialAmount: amount,
    initialUnit: unit,
  );
  if (picked == null) return null;
  final base = ComputeRecipeNutritionUseCase().convertAmountToGrams(
    amount: picked.amount,
    unit: picked.unit,
    servingQuantityG: meal.scalableServingQuantity,
  );
  if (base == null) return null;
  // Kept in the base unit, the way the Diary keeps an entry.
  final kept = picked.unit == 'serving'
      ? 'serving'
      : meal.isLiquid
      ? 'ml'
      : 'g';
  return current?.copyWith(amount: base, unit: kept) ??
      SavedMealItem(meal: meal, amount: base, unit: kept);
}

/// One food of a saved meal: picture, name, and how much with its calories.
class SavedMealFoodRow extends StatelessWidget {
  final SavedMealItem item;
  final bool usesImperialUnits;
  final VoidCallback onTap;
  final Widget trailing;

  /// Greyed when it is left out this time.
  final bool enabled;

  const SavedMealFoodRow({
    super.key,
    required this.item,
    required this.usesImperialUnits,
    required this.onTap,
    required this.trailing,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    final palette = Theme.of(context).brightness == Brightness.dark
        ? AppPalette.dark
        : AppPalette.light;
    final textTheme = Theme.of(context).textTheme;
    final servings = _servingsOf(item);
    final amount = servings != null
        ? '${formatServingCount(servings)} '
              '${S.of(context).measureUnitServing(servings)}'
        : MealValueUnitText.textOf(
            context,
            value: item.amount,
            meal: item.meal,
            usesImperialUnits: usesImperialUnits,
          );
    return InkWell(
      borderRadius: Dimens.borderRadiusM,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: Dimens.spacing8),
        child: Row(
          children: [
            Expanded(
              child: Opacity(
                opacity: enabled ? 1 : 0.4,
                child: Row(
                  children: [
                    FoodThumbnail.of(item.meal),
                    const SizedBox(width: Dimens.spacing12),
                    Expanded(
                      child: FoodRowText(
                        name: item.meal.name ?? '?',
                        brand: item.meal.brands,
                        nameStyle: textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                        detailStyle: textTheme.bodySmall,
                        detail: FoodDetailText(
                          '$amount · '
                          '${EnergyDisplay.formatWithUnit(context, item.totalKcal)}',
                          style: textTheme.bodySmall?.copyWith(
                            color: palette.textMuted,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            trailing,
          ],
        ),
      ),
    );
  }
}
