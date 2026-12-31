import 'package:flutter/material.dart';
import 'package:opennutritracker/core/data/repository/recipe_repository.dart';
import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/core/utils/navigation_options.dart';
import 'package:opennutritracker/features/meal_detail/meal_detail_screen.dart';
import 'package:opennutritracker/features/recipes/presentation/screens/recipe_detail_screen.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/recipes/domain/entity/entry_ingredients.dart';
import 'package:opennutritracker/features/recipes/presentation/screens/entry_ingredients_screen.dart';
import 'package:opennutritracker/core/presentation/widgets/intake_card.dart';
import 'package:opennutritracker/core/utils/calc/unit_calc.dart';
import 'package:opennutritracker/core/utils/custom_text_input_formatter.dart';
import 'package:opennutritracker/generated/l10n.dart';

/// Edits a logged entry: its amount or, for a recipe, its ingredients.
/// Returns the fields to update, or null when nothing was changed.
Future<Map<String, dynamic>?> showEditIntake(
  BuildContext context,
  IntakeEntity intake,
  bool usesImperialUnits,
) async {
  final editable = EntryIngredients.of(
    intake,
    intake.meal.source == MealSourceEntity.recipe && intake.meal.code != null
        ? locator<RecipeRepository>().getRecipeById(intake.meal.code!)
        : null,
  );
  final navigator = Navigator.of(context);
  final result = await showDialog<Object>(
    context: context,
    builder: (_) => EditDialog(
      intakeEntity: intake,
      usesImperialUnits: usesImperialUnits,
      canEditIngredients: editable != null,
    ),
  );
  if (result is double) return {'amount': result};
  if (result == EditDialog.open) {
    final recipeId = intake.meal.source == MealSourceEntity.recipe
        ? intake.meal.code
        : null;
    if (recipeId != null &&
        locator<RecipeRepository>().getRecipeById(recipeId) != null) {
      await navigator.pushNamed(
        NavigationOptions.recipeDetailRoute,
        arguments: RecipeDetailArguments(recipeId: recipeId),
      );
    } else {
      await navigator.pushNamed(
        NavigationOptions.mealDetailRoute,
        arguments: MealDetailScreenArguments(
          intake.meal,
          intake.type,
          intake.dateTime,
          usesImperialUnits,
        ),
      );
    }
    return null;
  }
  if (result != EditDialog.editIngredients || editable == null) return null;
  return navigator.push<Map<String, dynamic>>(
    MaterialPageRoute(builder: (_) => EntryIngredientsScreen(entry: editable)),
  );
}

class EditDialog extends StatefulWidget {
  /// Popped when the user asks for the ingredients instead of the amount.
  static const editIngredients = 'ingredients';

  /// Popped when the user wants to see the food or recipe itself.
  static const open = 'open';

  final bool canEditIngredients;
  final IntakeEntity intakeEntity;
  final bool usesImperialUnits;

  const EditDialog({
    super.key,
    required this.intakeEntity,
    required this.usesImperialUnits,
    this.canEditIngredients = false,
  });

  @override
  State<StatefulWidget> createState() => _EditDialogState();
}

class _EditDialogState extends State<EditDialog> {
  late TextEditingController amountEditingController;

  /// Grams per serving when the intake was logged in servings, else null.
  double? get _servingSize => intakeServingCount(widget.intakeEntity) == null
      ? null
      : widget.intakeEntity.meal.servingQuantity;

  @override
  void initState() {
    super.initState();
    // Logged in servings: edit in servings, the way it was logged.
    final servings = intakeServingCount(widget.intakeEntity);
    double initialAmount =
        servings ??
        _convertValue(
          widget.intakeEntity.amount,
          widget.intakeEntity.meal.mealUnit,
        );
    amountEditingController = TextEditingController(
      text: initialAmount.toStringAsFixed(2),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      title: Text(S.of(context).editItemDialogTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextFormField(
            controller: amountEditingController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: CustomTextInputFormatter.doubleOnly(),
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: S.of(context).quantityLabel,
              suffixText: _servingSize == null
                  ? _convertUnit(widget.intakeEntity.meal.mealUnit ?? '')
                  : S
                        .of(context)
                        .measureUnitServing(
                          double.tryParse(
                                amountEditingController.text.replaceAll(
                                  ',',
                                  '.',
                                ),
                              ) ??
                              1,
                        ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: Dimens.spacing16),
            child: Semantics(
              identifier: 'edit-intake-open',
              child: OutlinedButton.icon(
                icon: const Icon(Icons.open_in_new_rounded),
                label: Text(
                  widget.intakeEntity.meal.source == MealSourceEntity.recipe
                      ? S.of(context).openRecipeAction
                      : S.of(context).openFoodAction,
                ),
                onPressed: () => Navigator.of(context).pop(EditDialog.open),
              ),
            ),
          ),
          if (widget.canEditIngredients)
            Padding(
              padding: const EdgeInsets.only(top: Dimens.spacing16),
              child: Semantics(
                identifier: 'edit-intake-ingredients',
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.tune_rounded),
                  label: Text(S.of(context).editIngredientsAction),
                  onPressed: () =>
                      Navigator.of(context).pop(EditDialog.editIngredients),
                ),
              ),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () {
            Navigator.of(context).pop();
          },
          child: Text(S.of(context).dialogCancelLabel),
        ),
        FilledButton(
          onPressed: () {
            final newAmount = double.tryParse(
              amountEditingController.text.replaceAll(',', '.'),
            );
            if (newAmount == null) return;
            final servingSize = _servingSize;
            if (servingSize != null) {
              // The caller stores grams; servings are amount / serving size.
              Navigator.of(context).pop(newAmount * servingSize);
              return;
            }
            Navigator.of(context).pop(
              _convertBackToMetricValue(
                newAmount,
                widget.intakeEntity.meal.mealUnit,
              ),
            );
          },
          child: Text(S.of(context).dialogOKLabel),
        ),
      ],
    );
  }

  double _convertValue(double value, String? unit) {
    switch (unit) {
      case 'g':
        return widget.usesImperialUnits ? UnitCalc.gToOz(value) : value;
      case 'ml':
        return widget.usesImperialUnits ? UnitCalc.mlToFlOz(value) : value;
      default:
        return value;
    }
  }

  double _convertBackToMetricValue(double value, String? unit) {
    switch (unit) {
      case 'g':
        return widget.usesImperialUnits ? UnitCalc.ozToG(value) : value;
      case 'ml':
        return widget.usesImperialUnits ? UnitCalc.flOzToMl(value) : value;
      default:
        return value;
    }
  }

  String _convertUnit(String unit) {
    switch (unit) {
      case 'g':
        return widget.usesImperialUnits ? 'oz' : 'g';
      case 'ml':
        return widget.usesImperialUnits ? 'fl.oz' : 'ml';
      default:
        return unit;
    }
  }
}
