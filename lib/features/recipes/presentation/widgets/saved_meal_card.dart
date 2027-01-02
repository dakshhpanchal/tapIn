import 'package:flutter/material.dart';
import 'package:opennutritracker/core/domain/entity/saved_meal_entity.dart';
import 'package:opennutritracker/core/presentation/widgets/food_card.dart';
import 'package:opennutritracker/core/presentation/widgets/food_icon.dart';
import 'package:opennutritracker/core/utils/energy_display.dart';
import 'package:opennutritracker/features/recipes/presentation/food_actions.dart';
import 'package:opennutritracker/features/recipes/presentation/widgets/saved_meal_favourite_button.dart';
import 'package:opennutritracker/generated/l10n.dart';

/// The row of a saved meal, beside the foods and recipes.
class SavedMealCard extends StatelessWidget {
  final SavedMealEntity meal;
  final VoidCallback onTap;
  final VoidCallback onAdd;
  final VoidCallback? onLongPress;
  final bool? selected;

  const SavedMealCard({
    super.key,
    required this.meal,
    required this.onTap,
    required this.onAdd,
    this.onLongPress,
    this.selected,
  });

  @override
  Widget build(BuildContext context) => FoodCard(
    thumbnail: FoodThumbnail(fallback: FoodIcon.savedMeal(name: meal.name)),
    name: meal.name,
    detail:
        '${EnergyDisplay.formatWithUnit(context, meal.totalKcal)} / '
        '${S.of(context).savedMealFoodCount(meal.items.length)}',
    label: S.of(context).mealKindLabel,
    favourite: SavedMealFavouriteButton(
      key: ValueKey(meal.id),
      mealId: meal.id,
    ),
    menu: FoodMenuButton(
      actions: () => FoodAction.own,
      onSelected: (action) => runSavedMealAction(context, action, meal),
    ),
    onTap: onTap,
    onAdd: onAdd,
    onLongPress: onLongPress,
    selected: selected,
  );
}
