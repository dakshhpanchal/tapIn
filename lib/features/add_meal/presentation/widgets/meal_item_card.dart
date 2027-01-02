import 'package:flutter/material.dart';
import 'package:opennutritracker/core/presentation/widgets/food_card.dart';
import 'package:opennutritracker/core/presentation/widgets/food_icon.dart';
import 'package:opennutritracker/core/presentation/widgets/food_row_text.dart';
import 'package:opennutritracker/core/utils/navigation_options.dart';
import 'package:opennutritracker/core/utils/off_const.dart';
import 'package:opennutritracker/features/add_meal/data/dto/sp/sp_const.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/presentation/add_meal_type.dart';
import 'package:opennutritracker/features/add_meal/presentation/widgets/favourite_toggle_button.dart';
import 'package:opennutritracker/features/meal_detail/meal_detail_screen.dart';
import 'package:opennutritracker/features/recipes/presentation/food_actions.dart';
import 'package:opennutritracker/generated/l10n.dart';

/// The row of a food or recipe, with the same buttons and menu in search, in
/// the add sheet and in My Foods.
class MealItemCard extends StatelessWidget {
  final DateTime day;
  final AddMealType addMealType;
  final MealEntity mealEntity;
  final bool usesImperialUnits;
  final String? favouriteSemanticsIdentifier;

  /// Set where the food has been logged: adds "Remove from Recents".
  final VoidCallback? onRemoveFromRecents;

  /// Called after the menu changed or deleted the food.
  final VoidCallback? onChanged;

  /// In My Foods no meal has been picked yet, so a tap and the + go elsewhere
  /// than to the food page for [addMealType].
  final VoidCallback? onTap;
  final VoidCallback? onAdd;
  final VoidCallback? onLongPress;
  final bool? selected;

  const MealItemCard({
    super.key,
    required this.day,
    required this.mealEntity,
    required this.addMealType,
    required this.usesImperialUnits,
    this.favouriteSemanticsIdentifier,
    this.onRemoveFromRecents,
    this.onChanged,
    this.onTap,
    this.onAdd,
    this.onLongPress,
    this.selected,
  });

  @override
  Widget build(BuildContext context) => FoodCard(
    thumbnail: FoodThumbnail.of(mealEntity),
    name: mealEntity.name ?? '?',
    brand: mealEntity.brands,
    detail: foodEnergyText(context, mealEntity),
    label: _sourceLabel(context),
    favourite: FavouriteToggleButton(
      meal: mealEntity,
      semanticsIdentifier: favouriteSemanticsIdentifier,
    ),
    menu: FoodMenuButton(
      actions: () => foodActionsFor(
        mealEntity,
        canRemoveFromRecents: onRemoveFromRecents != null,
      ),
      onSelected: (action) async {
        if (action == FoodAction.removeFromRecents) {
          onRemoveFromRecents!();
          return;
        }
        await runFoodAction(
          context,
          action,
          mealEntity,
          usesImperialUnits: usesImperialUnits,
        );
        onChanged?.call();
      },
    ),
    onTap: onTap ?? () => _openFood(context),
    onAdd: onAdd ?? () => _openFood(context),
    onLongPress: onLongPress,
    selected: selected,
  );

  /// Where the food comes from, the same way on every row. The pack size is on
  /// the food's own page: most foods have none.
  String _sourceLabel(BuildContext context) {
    final s = S.of(context);
    if (mealEntity.isQuickAdd) return s.quickAddDefaultName;
    return SPConst.foodSourceShortNames[mealEntity.backendSource] ??
        switch (mealEntity.source) {
          MealSourceEntity.off => OFFConst.offSourceName,
          MealSourceEntity.recipe => s.additionalInfoLabelRecipe,
          MealSourceEntity.custom => s.additionalInfoLabelCustom,
          MealSourceEntity.fdc => 'FDC',
          MealSourceEntity.unknown => s.additionalInfoLabelUnknown,
        };
  }

  void _openFood(BuildContext context) {
    Navigator.of(context).pushNamed(
      NavigationOptions.mealDetailRoute,
      arguments: MealDetailScreenArguments(
        mealEntity,
        addMealType.getIntakeType(),
        day,
        usesImperialUnits,
      ),
    );
  }
}
