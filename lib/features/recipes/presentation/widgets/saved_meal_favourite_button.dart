import 'package:flutter/material.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/recipes/domain/saved_meals.dart';
import 'package:opennutritracker/generated/l10n.dart';

/// The star of a saved meal, the same as a food's.
class SavedMealFavouriteButton extends StatelessWidget {
  final String mealId;

  const SavedMealFavouriteButton({super.key, required this.mealId});

  @override
  Widget build(BuildContext context) {
    final savedMeals = locator<SavedMeals>();
    return StatefulBuilder(
      builder: (context, refresh) {
        final starred = savedMeals.isFavourite(mealId);
        return Semantics(
          identifier: 'saved-meal-favourite',
          child: IconButton(
            isSelected: starred,
            icon: const Icon(Icons.star_outline_rounded),
            selectedIcon: Icon(
              Icons.star_rounded,
              color: Theme.of(context).colorScheme.primary,
            ),
            tooltip: starred
                ? S.of(context).favouriteRemoveTooltip
                : S.of(context).favouriteAddTooltip,
            onPressed: () async {
              await savedMeals.toggleFavourite(mealId);
              if (context.mounted) refresh(() {});
            },
          ),
        );
      },
    );
  }
}
