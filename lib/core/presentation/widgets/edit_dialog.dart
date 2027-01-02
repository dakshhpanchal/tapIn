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
import 'package:opennutritracker/core/presentation/widgets/copy_dialog.dart';
import 'package:opennutritracker/core/presentation/widgets/delete_dialog.dart';
import 'package:opennutritracker/core/presentation/widgets/intake_card.dart';
import 'package:opennutritracker/features/add_meal/presentation/add_meal_type.dart';
import 'package:opennutritracker/features/recipes/presentation/food_actions.dart';
import 'package:opennutritracker/core/utils/calc/unit_calc.dart';
import 'package:opennutritracker/core/utils/custom_text_input_formatter.dart';
import 'package:opennutritracker/generated/l10n.dart';

/// Edits a logged entry: its amount or, for a recipe, its ingredients. The
/// same dialog copies it with [onCopy], saves its food, and deletes it with
/// [onDelete]. Returns the fields to update, or null when nothing was changed.
Future<Map<String, dynamic>?> showEditIntake(
  BuildContext context,
  IntakeEntity intake,
  bool usesImperialUnits, {
  void Function(AddMealType type)? onCopy,
  VoidCallback? onDelete,
  bool isToday = true,
}) async {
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
      canCopy: onCopy != null,
      canSaveFood: !isInMyFoods(intake.meal),
      canDelete: onDelete != null,
      isToday: isToday,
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
  if (result == EditDialog.copy && context.mounted) {
    final type = await showDialog<AddMealType>(
      context: context,
      builder: (_) => CopyDialog(
        initialValue: AddMealExtension.fromIntakeTypeEntity(intake.type),
      ),
    );
    if (type != null) onCopy!(type);
    return null;
  }
  if (result == EditDialog.saveFood && context.mounted) {
    await runFoodAction(
      context,
      FoodAction.saveToMyFoods,
      intake.meal,
      usesImperialUnits: usesImperialUnits,
    );
    return null;
  }
  if (result == EditDialog.delete && context.mounted) {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => const DeleteDialog(),
    );
    if (confirmed == true) onDelete!();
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

  static const copy = 'copy';
  static const saveFood = 'save';
  static const delete = 'delete';

  final bool canEditIngredients;
  final bool canCopy;
  final bool canSaveFood;
  final bool canDelete;

  /// Whether a copy lands beside the entry or on another day than its own.
  final bool isToday;
  final IntakeEntity intakeEntity;
  final bool usesImperialUnits;

  const EditDialog({
    super.key,
    required this.intakeEntity,
    required this.usesImperialUnits,
    this.canEditIngredients = false,
    this.canCopy = false,
    this.canSaveFood = false,
    this.canDelete = false,
    this.isToday = true,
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
      text: formatServingCount(initialAmount),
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
          const SizedBox(height: Dimens.spacing8),
          _action(
            'open',
            Icons.open_in_new_rounded,
            widget.intakeEntity.meal.source == MealSourceEntity.recipe
                ? S.of(context).openRecipeAction
                : S.of(context).openFoodAction,
            EditDialog.open,
          ),
          if (widget.canEditIngredients)
            _action(
              'ingredients',
              Icons.tune_rounded,
              S.of(context).editIngredientsAction,
              EditDialog.editIngredients,
            ),
          if (widget.canCopy)
            _action(
              'copy',
              Icons.copy_outlined,
              widget.isToday
                  ? S.of(context).copyToMealAction
                  : S.of(context).dialogCopyLabel,
              EditDialog.copy,
            ),
          if (widget.canSaveFood)
            _action(
              'save-food',
              FoodAction.saveToMyFoods.icon,
              S.of(context).saveToMyFoodsAction,
              EditDialog.saveFood,
            ),
          if (widget.canDelete)
            _action(
              'delete',
              FoodAction.delete.icon,
              S.of(context).dialogDeleteLabel,
              EditDialog.delete,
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

  Widget _action(String id, IconData icon, String label, String result) =>
      Semantics(
        identifier: 'edit-intake-$id',
        child: ListTile(
          contentPadding: EdgeInsets.zero,
          visualDensity: VisualDensity.compact,
          shape: Dimens.shapeM,
          leading: Icon(icon),
          title: Text(label),
          onTap: () => Navigator.of(context).pop(result),
        ),
      );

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
