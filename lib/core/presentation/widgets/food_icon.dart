import 'package:flutter/material.dart';
import 'package:opennutritracker/core/presentation/widgets/meal_photo.dart';
import 'package:opennutritracker/core/styles/app_palette.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/util/food_emoji_resolver.dart';

/// The emoji for [meal], when its name says plainly what it is. Database foods
/// ("Potato, brown skin") and the user's own foods and recipes ("Banana") do;
/// a packaged product's name is a brand's, where a match would often mislead.
String? foodEmojiOf(MealEntity meal) => switch (meal.source) {
  MealSourceEntity.fdc ||
  MealSourceEntity.custom ||
  MealSourceEntity.recipe => resolveFoodEmoji(meal.name),
  _ => null,
};

/// What stands in for a food without a picture, the same on every screen: a
/// grey box with its emoji, or with a sign for what kind of food it is.
/// Fills the space it is given unless [size] is set.
class FoodIcon extends StatelessWidget {
  final String? emoji;
  final IconData icon;
  final double? size;

  FoodIcon({super.key, required MealEntity meal, this.size})
    : emoji = foodEmojiOf(meal),
      icon = meal.source == MealSourceEntity.recipe
          ? Icons.menu_book_rounded
          : Icons.restaurant_rounded;

  /// For a saved meal called [name].
  FoodIcon.savedMeal({super.key, required String name, this.size})
    : emoji = resolveFoodEmoji(name),
      icon = Icons.dining_rounded;

  @override
  Widget build(BuildContext context) {
    final palette = Theme.of(context).brightness == Brightness.dark
        ? AppPalette.dark
        : AppPalette.light;
    final emoji = this.emoji;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      color: palette.surfaceMuted,
      child: FractionallySizedBox(
        widthFactor: 0.5,
        heightFactor: 0.5,
        child: FittedBox(
          child: emoji != null
              ? ExcludeSemantics(child: Text(emoji))
              : Icon(icon, color: palette.textMuted),
        ),
      ),
    );
  }
}

/// The picture at the start of a food row: one size and shape on every screen.
class FoodThumbnail extends StatelessWidget {
  final String? localImagePath;
  final String? imageUrl;
  final Widget fallback;

  const FoodThumbnail({
    super.key,
    this.localImagePath,
    this.imageUrl,
    required this.fallback,
  });

  FoodThumbnail.of(MealEntity meal, {super.key})
    : localImagePath = meal.localImagePath,
      imageUrl = (meal.thumbnailImageUrl ?? '').isNotEmpty
          ? meal.thumbnailImageUrl
          : meal.mainImageUrl,
      fallback = FoodIcon(meal: meal);

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: Dimens.borderRadiusS,
    child: SizedBox.square(
      dimension: Dimens.mealThumb,
      child: MealPhoto(
        localImagePath: localImagePath,
        imageUrl: imageUrl,
        width: Dimens.mealThumb,
        height: Dimens.mealThumb,
        fallback: fallback,
      ),
    ),
  );
}
