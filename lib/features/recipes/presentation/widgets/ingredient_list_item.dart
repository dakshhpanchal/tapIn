import 'package:flutter/material.dart';
import 'package:opennutritracker/core/presentation/widgets/food_icon.dart';
import 'package:opennutritracker/core/domain/entity/recipe_ingredient_entity.dart';
import 'package:opennutritracker/core/presentation/widgets/meal_photo.dart';
import 'package:opennutritracker/core/styles/app_palette.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/core/utils/energy_display.dart';

class IngredientListItem extends StatelessWidget {
  final RecipeIngredientEntity ingredient;
  final VoidCallback? onEdit;
  final VoidCallback? onRemove;

  const IngredientListItem({
    super.key,
    required this.ingredient,
    this.onEdit,
    this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final palette = isDark ? AppPalette.dark : AppPalette.light;
    final textTheme = Theme.of(context).textTheme;

    final meal = ingredient.snapshotMeal;
    final kcalPer100 = meal.nutriments.energyKcal100 ?? 0;
    final contributionKcal = kcalPer100 * ingredient.convertedAmountG / 100;
    final amountStr = ingredient.amount % 1 == 0
        ? ingredient.amount.toStringAsFixed(0)
        : ingredient.amount.toStringAsFixed(1);

    return Material(
      color: Colors.transparent,
      borderRadius: Dimens.borderRadiusM,
      child: InkWell(
        borderRadius: Dimens.borderRadiusM,
        onTap: onEdit,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: Dimens.spacing8, vertical: Dimens.spacing12),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: Dimens.borderRadiusS,
                child: MealPhoto(
                  localImagePath: meal.localImagePath,
                  imageUrl: meal.thumbnailImageUrl,
                  width: 40,
                  height: 40,
                  fallback: FoodIcon(meal: meal, size: 40),
                ),
              ),
              const SizedBox(width: Dimens.spacing12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      meal.name ?? '?',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$amountStr ${ingredient.unit} · '
                      '${EnergyDisplay.formatWithUnit(context, contributionKcal)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodySmall?.copyWith(color: palette.textMuted),
                    ),
                  ],
                ),
              ),
              if (onRemove != null)
                IconButton(
                  icon: Icon(Icons.delete_outline_rounded, color: palette.textMuted, size: 22),
                  onPressed: onRemove,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
