import 'package:flutter/material.dart';
import 'package:opennutritracker/core/presentation/widgets/page_title.dart';
import 'package:opennutritracker/core/domain/entity/recipe_ingredient_entity.dart';
import 'package:opennutritracker/core/domain/usecase/compute_recipe_nutrition_usecase.dart';
import 'package:opennutritracker/core/presentation/widgets/app_bar_save_button.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/recipes/domain/entity/entry_ingredients.dart';
import 'package:opennutritracker/features/recipes/presentation/widgets/ingredient_list_item.dart';
import 'package:opennutritracker/features/recipes/presentation/widgets/ingredient_picker.dart';
import 'package:opennutritracker/features/recipes/presentation/widgets/ingredient_quantity_dialog.dart';
import 'package:opennutritracker/features/recipes/presentation/widgets/recipe_nutrition_summary.dart';
import 'package:opennutritracker/generated/l10n.dart';

/// Changes the ingredients of one logged recipe. Pops the fields to store on
/// the entry.
class EntryIngredientsScreen extends StatefulWidget {
  final EntryIngredients entry;

  const EntryIngredientsScreen({super.key, required this.entry});

  @override
  State<EntryIngredientsScreen> createState() => _EntryIngredientsScreenState();
}

class _EntryIngredientsScreenState extends State<EntryIngredientsScreen> {
  late final List<RecipeIngredientEntity> _list = [...widget.entry.ingredients];
  bool _changed = false;

  /// An ingredient in grams, or null (with a message) when [unit] has no
  /// weight for this food.
  RecipeIngredientEntity? _make(
    MealEntity meal,
    IngredientQuantitySelection picked,
  ) {
    final grams = ComputeRecipeNutritionUseCase().convertAmountToGrams(
      amount: picked.amount,
      unit: picked.unit,
      servingQuantityG: meal.servingQuantity,
    );
    if (grams == null || grams <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(S.of(context).amountInvalidError)),
      );
      return null;
    }
    return RecipeIngredientEntity(
      snapshotMeal: meal,
      amount: picked.amount,
      unit: picked.unit,
      convertedAmountG: grams,
    );
  }

  Future<void> _edit(int index) async {
    final current = _list[index];
    final picked = await showIngredientQuantityDialog(
      context,
      meal: current.snapshotMeal,
      initialAmount: current.amount,
      initialUnit: current.unit,
    );
    if (picked == null || !mounted) return;
    final next = _make(current.snapshotMeal, picked);
    if (next == null) return;
    setState(() {
      _list[index] = next;
      _changed = true;
    });
  }

  Future<void> _add() async {
    final meal = await pickIngredient(context);
    if (meal == null || !mounted) return;
    final picked = await showIngredientQuantityDialog(context, meal: meal);
    if (picked == null || !mounted) return;
    final next = _make(meal, picked);
    if (next == null) return;
    setState(() {
      _list.add(next);
      _changed = true;
    });
  }

  Future<void> _onBack() async {
    final s = S.of(context);
    final discard = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: Text(s.discardChangesTitle),
        content: Text(s.discardChangesContent),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(s.dialogCancelLabel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(s.discardChangesConfirmLabel),
          ),
        ],
      ),
    );
    if (discard == true && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final entry = widget.entry;
    final result = entry.nutritionOf(_list);
    return PopScope(
      canPop: !_changed,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _onBack();
      },
      child: Scaffold(
        appBar: AppBar(
          title: PageTitle(entry.intake.meal.name ?? s.recipeIngredientsLabel),
          actions: [
            AppBarSaveButton(
              identifier: 'entry-ingredients-save',
              onPressed: !_changed || _list.isEmpty
                  ? null
                  : () => Navigator.of(context).pop(entry.fieldsFor(_list)),
            ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.all(Dimens.spacing16),
          children: [
            Text(s.editIngredientsEntryHint),
            if (entry.recipeChangedSince) ...[
              const SizedBox(height: Dimens.spacing8),
              Text(s.editIngredientsRecipeChangedHint),
            ],
            const SizedBox(height: Dimens.spacing16),
            RecipeNutritionSummary(
              nutrimentsPer100: result.perHundredG,
              totalWeightG: result.totalWeightG,
            ),
            const SizedBox(height: Dimens.spacing16),
            for (var i = 0; i < _list.length; i++)
              IngredientListItem(
                ingredient: _list[i],
                onEdit: () => _edit(i),
                onRemove: () => setState(() {
                  _list.removeAt(i);
                  _changed = true;
                }),
              ),
            const SizedBox(height: Dimens.spacing8),
            Semantics(
              identifier: 'entry-ingredients-add',
              child: OutlinedButton.icon(
                icon: const Icon(Icons.add_rounded),
                label: Text(s.recipeAddIngredientLabel),
                onPressed: _add,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
