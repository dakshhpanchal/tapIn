import 'package:auto_size_text/auto_size_text.dart';
import 'package:flutter/material.dart';
import 'package:opennutritracker/core/utils/calc/unit_calc.dart';
import 'package:opennutritracker/core/utils/energy_unit_provider.dart';
import 'package:provider/provider.dart';
import 'package:opennutritracker/core/presentation/widgets/food_icon.dart';
import 'package:opennutritracker/features/edit_meal/presentation/edit_meal_screen.dart';
import 'package:opennutritracker/features/recipes/presentation/screens/recipe_detail_screen.dart';
import 'package:opennutritracker/core/presentation/widgets/app_card.dart';
import 'package:opennutritracker/core/presentation/widgets/meal_photo.dart';
import 'package:opennutritracker/core/presentation/widgets/meal_value_unit_text.dart';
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
    final isRecipe = mealEntity.source == MealSourceEntity.recipe;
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
                  Text.rich(
                    TextSpan(
                      text: mealEntity.name ?? "?",
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: palette.textStrong,
                      ),
                      children: [
                        TextSpan(
                          text: ' ${mealEntity.brands ?? ""}',
                          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                color: palette.textMuted,
                              ),
                        ),
                      ],
                    ),
                  ),
                  // The buttons sit under the name, so that it has the whole
                  // width of the card.
                  LayoutBuilder(
                    builder: (context, box) {
                      final details = _details(
                        context,
                        palette,
                        accent,
                        isRecipe,
                      );
                      final buttons = _buttons(context, palette, accent);
                      final room =
                          box.maxWidth - buttons.length * kMinInteractiveDimension;
                      // Large text on a small phone: the buttons go below.
                      if (room < MediaQuery.textScalerOf(context).scale(95)) {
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
                          Expanded(child: details),
                          const SizedBox(width: Dimens.spacing4),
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

  Widget _details(
    BuildContext context,
    AppPalette palette,
    Color accent,
    bool isRecipe,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (_energy(context) case final energy?)
        AutoSizeText(
          energy,
          maxLines: 1,
          minFontSize: 9,
          stepGranularity: 0.5,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      const SizedBox(height: Dimens.spacing4),
      _buildSubtitle(context, palette, accent, isRecipe),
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
    if (_isOwnFood)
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
          onSelected: (_) => onRemoveFromRecents!(),
          itemBuilder: (_) => [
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

  /// "130 kcal / 100 g", so raw and cooked rice can be told apart before one
  /// is opened. Null when it is not known, or for a Quick add, which has no
  /// weight.
  String? _energy(BuildContext context) {
    final kcal = mealEntity.nutriments.energyKcal100;
    if (kcal == null || mealEntity.isQuickAdd) return null;
    final useKj =
        context.watch<EnergyUnitProvider?>()?.usesKilojoules ?? false;
    final s = S.of(context);
    final value = useKj
        ? '${UnitCalc.kcalToKj(kcal).round()} ${s.kjLabel}'
        : '${kcal.round()} ${s.kcalLabel}';
    return '$value / 100 ${mealEntity.isLiquid ? s.milliliterUnit : s.gramUnit}';
  }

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

  Widget _buildSubtitle(BuildContext context, AppPalette palette, Color accent, bool isRecipe) {
    if (isRecipe) {
      return _labelChip(
        context,
        S.of(context).additionalInfoLabelRecipe,
        background: accent.withValues(alpha: 0.16),
        foreground: accent,
      );
    }

    // Remote foods carry their database of origin; show it as a muted chip
    // (Open Food Facts, BLS, FDC SR Legacy...) so users can tell sources
    // apart. OFF products may additionally have a package quantity — keep
    // it visible next to the chip.
    final sourceLabel = _sourceLabel();
    final chip = sourceLabel != null
        ? _labelChip(
            context,
            sourceLabel,
            background: palette.textMuted.withValues(alpha: 0.12),
            foreground: palette.textMuted,
          )
        : null;
    // Foods edited in ounces were once saved with a pack size of 0.
    final packQuantity = double.tryParse(mealEntity.mealQuantity ?? '') ?? 0;
    // A Quick add has no weight: "100 g/ml" would be made up, so it reads as
    // one serving.
    final quantity = mealEntity.isQuickAdd
        ? Text(
            '1 ${S.of(context).measureUnitServing(1)}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          )
        : packQuantity > 0
        ? MealValueUnitText(
            value: packQuantity,
            meal: mealEntity,
            usesImperialUnits: usesImperialUnits,
          )
        : null;

    if (chip != null && quantity != null) {
      return Wrap(
        spacing: Dimens.spacing8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [chip, quantity],
      );
    }
    return chip ?? quantity ?? const SizedBox();
  }

  /// Database-of-origin label: the Supabase backend source (BLS, FDC SR
  /// Legacy...) when known, Open Food Facts for OFF products, null for the
  /// user's own custom meals.
  String? _sourceLabel() {
    final backendLabel = SPConst.foodSourceShortNames[mealEntity.backendSource];
    if (backendLabel != null) return backendLabel;
    if (mealEntity.source == MealSourceEntity.off) {
      return OFFConst.offSourceName;
    }
    return null;
  }

  Widget _labelChip(
    BuildContext context,
    String label, {
    required Color background,
    required Color foreground,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: Dimens.spacing8, vertical: Dimens.spacing4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: Dimens.borderRadiusS,
      ),
      // Shrinks beside the buttons rather than reading "Open Fo…".
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          label,
          maxLines: 1,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: foreground,
            fontWeight: FontWeight.w700,
          ),
        ),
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
