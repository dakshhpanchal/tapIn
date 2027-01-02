import 'package:flutter/material.dart';
import 'package:opennutritracker/core/presentation/widgets/food_icon.dart';
import 'package:opennutritracker/core/presentation/widgets/food_row_text.dart';
import 'package:opennutritracker/features/edit_meal/presentation/edit_meal_screen.dart';
import 'package:opennutritracker/features/recipes/presentation/screens/recipe_detail_screen.dart';
import 'package:opennutritracker/core/presentation/widgets/app_card.dart';
import 'package:opennutritracker/core/presentation/widgets/meal_photo.dart';
import 'package:opennutritracker/core/styles/app_palette.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/core/utils/off_const.dart';
import 'package:opennutritracker/core/utils/navigation_options.dart';
import 'package:opennutritracker/features/add_meal/data/dto/sp/sp_const.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/presentation/add_meal_type.dart';
import 'package:opennutritracker/features/add_meal/presentation/widgets/favourite_toggle_button.dart';
import 'package:opennutritracker/features/meal_detail/meal_detail_screen.dart';
import 'package:opennutritracker/generated/l10n.dart';

class MealItemCard extends StatelessWidget {
  final DateTime day;
  final AddMealType addMealType;
  final MealEntity mealEntity;
  final bool usesImperialUnits;
  final String? favouriteSemanticsIdentifier;

  /// Set only where the card is a Recents row: adds a menu with "Remove from
  /// recents".
  final VoidCallback? onRemoveFromRecents;

  const MealItemCard({
    super.key,
    required this.day,
    required this.mealEntity,
    required this.addMealType,
    required this.usesImperialUnits,
    this.favouriteSemanticsIdentifier,
    this.onRemoveFromRecents,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final palette = isDark ? AppPalette.dark : AppPalette.light;
    final accent = Theme.of(context).colorScheme.primary;
    final nameStyle = Theme.of(context).textTheme.titleMedium?.copyWith(
      fontWeight: FontWeight.w700,
      color: palette.textStrong,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Dimens.spacing8),
      child: AppCard(
        onTap: () => _onItemPressed(context),
        padding: const EdgeInsets.all(Dimens.spacing12),
        child: Row(
          children: [
            _buildThumbnail(),
            const SizedBox(width: Dimens.spacing16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    height: linesHeight(context, nameStyle, 2),
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: FoodNameText(
                        name: mealEntity.name ?? '?',
                        brand: mealEntity.brands,
                        style: nameStyle,
                      ),
                    ),
                  ),
                  // The buttons sit under the name, so that it has the whole
                  // width of the card.
                  LayoutBuilder(
                    builder: (context, box) {
                      final details = _details(context, palette);
                      final buttons = _buttons(context, palette, accent);
                      // Room for three buttons on every row, also where there
                      // are two, so that all rows are laid out alike.
                      final room = box.maxWidth - 3 * kMinInteractiveDimension;
                      // Large text on a small phone: the buttons go below.
                      if (room < MediaQuery.textScalerOf(context).scale(80)) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            details,
                            Align(
                              alignment: AlignmentDirectional.centerEnd,
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Row(children: buttons),
                              ),
                            ),
                          ],
                        );
                      }
                      return Row(
                        children: [
                          SizedBox(width: room, child: details),
                          const Spacer(),
                          ...buttons,
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _details(BuildContext context, AppPalette palette) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      FoodDetailText(
        foodEnergyText(context, mealEntity),
        style: Theme.of(context).textTheme.bodySmall,
      ),
      const SizedBox(height: Dimens.spacing4),
      _sourceChip(context, palette),
    ],
  );

  List<Widget> _buttons(
    BuildContext context,
    AppPalette palette,
    Color accent,
  ) => [
    // A builder row leaves the identifier out and its list carries
    // one (AGENTS.md, "Dynamic lists"); the add-item sheet's fixed
    // recent rows pass their own.
    if (_isOwnFood && onRemoveFromRecents == null)
      Semantics(
        identifier: 'meal-item-edit',
        child: IconButton(
          tooltip: S.of(context).editItemDialogTitle,
          icon: Icon(Icons.edit_outlined, color: palette.textMuted),
          onPressed: () => _onEditPressed(context),
        ),
      ),
    FavouriteToggleButton(
      meal: mealEntity,
      semanticsIdentifier: favouriteSemanticsIdentifier,
    ),
    if (onRemoveFromRecents != null)
      Semantics(
        identifier: 'meal-item-recent-menu',
        child: PopupMenuButton<String>(
          tooltip: MaterialLocalizations.of(context).showMenuTooltip,
          icon: Icon(Icons.more_vert_rounded, color: palette.textMuted),
          onSelected: (value) => value == 'edit'
              ? _onEditPressed(context)
              : onRemoveFromRecents!(),
          itemBuilder: (_) => [
            if (_isOwnFood)
              PopupMenuItem(
                value: 'edit',
                child: Semantics(
                  identifier: 'meal-item-edit',
                  child: Text(S.of(context).editItemDialogTitle),
                ),
              ),
            PopupMenuItem(
              value: 'remove',
              child: Text(S.of(context).recentRemoveLabel),
            ),
          ],
        ),
      ),
    Semantics(
      identifier: 'meal-item-add',
      child: IconButton(
        style: IconButton.styleFrom(
          foregroundColor: Theme.of(context).colorScheme.onPrimary,
          backgroundColor: accent,
          shape: const RoundedRectangleBorder(borderRadius: Dimens.borderRadiusM),
        ),
        icon: const Icon(Icons.add_rounded, size: 24),
        onPressed: () => _onItemPressed(context),
      ),
    ),
  ];

  Widget _buildThumbnail() {
    final radius = BorderRadius.circular(Dimens.radiusM);
    return ClipRRect(
      borderRadius: radius,
      child: MealPhoto(
        localImagePath: mealEntity.localImagePath,
        imageUrl: mealEntity.thumbnailImageUrl,
        width: Dimens.mealThumb,
        height: Dimens.mealThumb,
        fallback: FoodIcon(meal: mealEntity, size: Dimens.mealThumb),
      ),
    );
  }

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

  Widget _sourceChip(BuildContext context, AppPalette palette) {
    final style = Theme.of(context).textTheme.labelSmall?.copyWith(
      color: palette.textMuted,
      fontWeight: FontWeight.w700,
    );
    return Container(
      height: linesHeight(context, style) + 2 * Dimens.spacing4,
      padding: const EdgeInsets.symmetric(
        horizontal: Dimens.spacing8,
        vertical: Dimens.spacing4,
      ),
      decoration: BoxDecoration(
        color: palette.textMuted.withValues(alpha: 0.12),
        borderRadius: Dimens.borderRadiusS,
      ),
      // Shrinks beside the buttons rather than reading "Open Fo…".
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(_sourceLabel(context), maxLines: 1, style: style),
      ),
    );
  }

  /// Recipes and custom foods are the user's own, so they can be edited
  /// straight from the results instead of via Settings or a profile page.
  bool get _isOwnFood =>
      mealEntity.source == MealSourceEntity.recipe ||
      mealEntity.source == MealSourceEntity.custom;

  void _onEditPressed(BuildContext context) {
    if (mealEntity.source == MealSourceEntity.recipe) {
      final id = mealEntity.code;
      if (id == null) return;
      Navigator.of(context).pushNamed(
        NavigationOptions.recipeDetailRoute,
        arguments: RecipeDetailArguments(recipeId: id),
      );
    } else {
      Navigator.of(context).pushNamed(
        NavigationOptions.editMealRoute,
        arguments: EditMealScreenArguments(
          day,
          mealEntity,
          addMealType.getIntakeType(),
          usesImperialUnits,
          editOnly: true,
        ),
      );
    }
  }

  void _onItemPressed(BuildContext context) {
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
