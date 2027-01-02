import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:opennutritracker/core/domain/entity/recipe_entity.dart';
import 'package:opennutritracker/core/presentation/widgets/intake_card.dart';
import 'package:opennutritracker/core/presentation/widgets/meal_value_unit_text.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/core/utils/energy_display.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/home/domain/entity/shared_meal_payload.dart';
import 'package:opennutritracker/generated/l10n.dart';

/// Asks for the text of a shared code, and closes only with one that can be
/// read: its [SharedMealPayload], or the text itself when [accepts] is given.
class SharedMealCodeDialog extends StatefulWidget {
  final bool Function(String code)? accepts;

  const SharedMealCodeDialog({super.key, this.accepts});

  @override
  State<SharedMealCodeDialog> createState() => _SharedMealCodeDialogState();
}

class _SharedMealCodeDialogState extends State<SharedMealCodeDialog> {
  final _scroll = ScrollController();
  String _code = '';
  String? _error;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _parse() {
    final code = _code.trim();
    final accepts = widget.accepts;
    if (accepts != null) {
      if (accepts(code)) return Navigator.of(context).pop(code);
      return _showError();
    }
    try {
      Navigator.of(context).pop(SharedMealPayload.fromJsonString(code));
    } on SharedMealParseException {
      _showError();
    }
  }

  void _showError() {
    setState(() => _error = S.of(context).sharedMealInvalidCodeLabel);
    // With the keyboard open on a small phone it can be out of sight.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: Dimens.shapeL,
      title: Text(S.of(context).pasteCodeLabel),
      content: SingleChildScrollView(
        controller: _scroll,
        child: Semantics(
          identifier: 'import-meal-code-input',
          child: TextField(
            onChanged: (value) => _code = value,
            minLines: 2,
            maxLines: 2,
            autofocus: true,
            decoration: InputDecoration(
              hintText: S.of(context).pasteCodeHint,
              errorText: _error,
              errorMaxLines: 3,
              border: const OutlineInputBorder(
                borderRadius: Dimens.borderRadiusS,
              ),
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(S.of(context).dialogCancelLabel),
        ),
        Semantics(
          identifier: 'import-meal-code-parse',
          child: FilledButton(
            onPressed: _parse,
            child: Text(S.of(context).sharedMealParseLabel),
          ),
        ),
      ],
    );
  }
}

class SharedMealPreviewItem {
  final MealEntity? meal;
  final RecipeEntity? recipe;

  /// Whether [recipe]'s total weight was entered by hand on the sender's
  /// side (#1194). Passed to SaveRecipeUseCase.save so the import keeps it.
  final bool totalWeightOverridden;
  final double amount;
  final String unit;
  final String? barcode;

  const SharedMealPreviewItem({
    required this.meal,
    required this.amount,
    required this.unit,
    this.recipe,
    this.totalWeightOverridden = false,
    this.barcode,
  });

  double? get energyKcal {
    final energy = meal?.nutriments.energyPerUnit;
    return energy == null ? null : amount * energy;
  }
}

class SharedMealPreviewDialog extends StatelessWidget {
  final List<SharedMealPreviewItem> items;

  /// The meal they are added to, or the saved meal's name with [toMyFoods].
  final String mealType;
  final bool toMyFoods;
  final bool usesImperialUnits;

  const SharedMealPreviewDialog({
    super.key,
    required this.items,
    required this.mealType,
    this.usesImperialUnits = false,
    this.toMyFoods = false,
  });

  @override
  Widget build(BuildContext context) {
    final available = items.where((item) => item.meal != null).toList();
    final total =
        available.fold<double>(0, (sum, item) => sum + (item.energyKcal ?? 0));
    // A skipped row (failed lookup) is missing from the sum too, so it makes
    // the total incomplete just like a food without energy data.
    final incomplete = items.any((item) => item.energyKcal == null);
    final numbers =
        NumberFormat('0.##', Localizations.localeOf(context).toString());
    final textTheme = Theme.of(context).textTheme;
    final amountStyle = textTheme.bodySmall?.copyWith(
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    );
    const totalStyle = TextStyle(fontWeight: FontWeight.w700);
    return AlertDialog(
      shape: Dimens.shapeL,
      title: Text(S.of(context).importMealConfirmTitle(items.length)),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!toMyFoods) ...[
                Text(S.of(context).importMealConfirmContent(mealType)),
                const SizedBox(height: Dimens.spacing16),
              ],
              Text(mealType, style: Theme.of(context).textTheme.titleMedium),
              for (final item in items)
                Padding(
                  padding:
                      const EdgeInsets.symmetric(vertical: Dimens.spacing8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.meal?.name?.trim().isNotEmpty == true
                                  ? item.meal!.name!
                                  : item.barcode ??
                                        S.of(context).sharedMealUnnamedLabel,
                            ),
                            _amount(context, item, numbers, amountStyle),
                            if (item.meal == null)
                              Text(
                                S.of(context).sharedMealUnavailableLabel,
                                style: amountStyle,
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: Dimens.spacing16),
                      _energy(context, item.energyKcal),
                    ],
                  ),
                ),
              const Divider(),
              const SizedBox(height: Dimens.spacing4),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      incomplete
                          ? S.of(context).sharedMealPartialTotalLabel
                          : S.of(context).sharedMealTotalLabel,
                      style: totalStyle,
                    ),
                  ),
                  const SizedBox(width: Dimens.spacing16),
                  _energy(context, total, totalStyle),
                ],
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(S.of(context).dialogCancelLabel),
        ),
        Semantics(
          identifier: 'import-meal-preview-import',
          child: FilledButton(
            onPressed: available.isEmpty
                ? null
                : () => Navigator.of(context).pop(true),
            child: Text(S.of(context).importAction),
          ),
        ),
      ],
    );
  }

  /// Calories at the end of a row. Large text shrinks here rather than
  /// pushing the name out.
  Widget _energy(BuildContext context, double? kcal, [TextStyle? style]) =>
      ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 112),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            kcal == null ? '—' : EnergyDisplay.formatWithUnit(context, kcal),
            style: style,
          ),
        ),
      );

  /// The amount the way the Diary shows it: in servings when it was logged so,
  /// else in the food's base unit (a "4 oz" intake is stored as 113.4 g).
  Widget _amount(
    BuildContext context,
    SharedMealPreviewItem item,
    NumberFormat numbers,
    TextStyle? style,
  ) {
    final meal = item.meal;
    if (meal == null) {
      return Text(
        '${numbers.format(item.amount)} ${_baseUnit(context, item.unit)}',
        style: style,
      );
    }
    final servings = servingCountOf(meal, item.amount, item.unit);
    if (servings != null) {
      return Text(
        '${formatServingCount(servings)} '
        '${S.of(context).measureUnitServing(servings)}',
        style: style,
      );
    }
    return MealValueUnitText(
      value: item.amount,
      meal: meal,
      usesImperialUnits: usesImperialUnits,
      textStyle: style,
    );
  }

  /// Without the food we cannot tell its base unit from the meal, so derive
  /// it from the unit the amount was entered in.
  static String _baseUnit(BuildContext context, String unit) {
    switch (sharedBaseUnitOf(unit)) {
      case 'g':
        return S.of(context).gramUnit;
      case 'ml':
        return S.of(context).milliliterUnit;
      default:
        return S.of(context).gramMilliliterUnit;
    }
  }
}
