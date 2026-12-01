import 'package:flutter/material.dart';
import 'package:opennutritracker/core/styles/app_palette.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/util/food_emoji_resolver.dart';

/// The emoji for [meal], when its name says plainly what it is. Database foods
/// ("Potato, brown skin") and the user's own ("Banana") do; a packaged
/// product's name is a brand's, where a match would often mislead, and a
/// recipe has its own icon.
String? foodEmojiOf(MealEntity meal) => switch (meal.source) {
  MealSourceEntity.fdc ||
  MealSourceEntity.custom => resolveFoodEmoji(meal.name),
  _ => null,
};

/// What stands in for a food without a picture, the same on every screen.
/// Fills the space it is given unless [size] is set.
class FoodIcon extends StatelessWidget {
  final MealEntity meal;
  final double? size;

  const FoodIcon({super.key, required this.meal, this.size});

  @override
  Widget build(BuildContext context) {
    final palette = Theme.of(context).brightness == Brightness.dark
        ? AppPalette.dark
        : AppPalette.light;
    final accent = Theme.of(context).colorScheme.primary;
    final isRecipe = meal.source == MealSourceEntity.recipe;
    final emoji = foodEmojiOf(meal);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      color: isRecipe ? accent.withValues(alpha: 0.16) : palette.surfaceMuted,
      child: FractionallySizedBox(
        widthFactor: 0.5,
        heightFactor: 0.5,
        child: FittedBox(
          child: emoji != null
              ? ExcludeSemantics(child: Text(emoji))
              : Icon(
                  isRecipe
                      ? Icons.menu_book_rounded
                      : Icons.restaurant_rounded,
                  color: isRecipe ? accent : palette.textMuted,
                ),
        ),
      ),
    );
  }
}
