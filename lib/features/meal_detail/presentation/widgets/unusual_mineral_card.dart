import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/core/utils/calc/mineral_check.dart';
import 'package:opennutritracker/core/utils/food_nutrient_fix.dart';
import 'package:opennutritracker/core/utils/hive_db_provider.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/diary/presentation/bloc/calendar_day_bloc.dart';
import 'package:opennutritracker/features/diary/presentation/bloc/diary_bloc.dart';
import 'package:opennutritracker/features/home/presentation/bloc/home_bloc.dart';
import 'package:opennutritracker/generated/l10n.dart';

/// Says when a food has an exceptionally high mineral (usually a label typed
/// in mg where g was asked), with a way to correct it everywhere.
class UnusualMineralCard extends StatelessWidget {
  final MealEntity meal;

  /// Called after a fix is saved, so the page can close or reload.
  final VoidCallback? onFixed;

  /// The food's name as logged, shown first; for the Diary, where several
  /// foods can be listed.
  final String? foodName;

  const UnusualMineralCard({
    super.key,
    required this.meal,
    this.onFixed,
    this.foodName,
    this.canFix = true,
  });

  /// False hides Fix, for a warning with no one food to correct.
  final bool canFix;

  @override
  Widget build(BuildContext context) {
    final flags = unusualMinerals(meal.nutriments);
    if (flags.isEmpty) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    final number = NumberFormat.decimalPattern(
      Localizations.localeOf(context).toString(),
    );
    final canFix = this.canFix && (meal.code ?? '').isNotEmpty;
    return Semantics(
      identifier: 'meal-detail-mineral-warning',
      container: true,
      child: Card(
        color: scheme.errorContainer,
        margin: const EdgeInsets.only(bottom: Dimens.spacing16),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final f in flags)
                Row(
                  children: [
                    Icon(
                      Icons.warning_amber_rounded,
                      color: scheme.onErrorContainer,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        foodName == null
                            ? S.of(context).mineralHighBody(
                                f.name,
                                '${number.format(f.value.round())} mg',
                              )
                            : S.of(context).mineralHighFoodBody(
                                foodName!,
                                f.name,
                                '${number.format(f.value.round())} mg',
                              ),
                        style: TextStyle(color: scheme.onErrorContainer),
                      ),
                    ),
                    if (canFix)
                      TextButton(
                        onPressed: () => _fix(context, f),
                        child: Text(S.of(context).mineralFixAction),
                      ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _fix(BuildContext context, MineralFlag f) async {
    final value = await showMineralFixDialog(context, f);
    if (value == null || !context.mounted) return;
    final db = locator<HiveDBProvider>();
    await FoodNutrientFix(code: meal.code!, key: f.key, value: value).apply(
      intakes: db.intakeBox,
      recipes: db.recipeBox,
      customMeals: db.customMealBox,
      cachedProducts: db.searchCacheOpen ? db.cachedOffMealBox : null,
      favourites: db.favouriteMealBox,
    );
    locator<HomeBloc>().add(const LoadItemsEvent());
    locator<DiaryBloc>().add(const LoadDiaryYearEvent());
    locator<CalendarDayBloc>().add(const RefreshCalendarDayEvent());
    if (!context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(S.of(context).mineralFixed(f.name))));
    onFixed?.call();
  }
}

/// Asks for the right amount of [f], in mg per 100 g; suggests a thousandth,
/// the usual mistake. Null when cancelled.
Future<double?> showMineralFixDialog(BuildContext context, MineralFlag f) {
  final suggested = f.value / 1000;
  final controller = TextEditingController(
    text: suggested.toStringAsFixed(suggested < 10 ? 2 : 0),
  );
  String? error;
  return showDialog<double>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) {
        void save() {
          final v = double.tryParse(
            controller.text.trim().replaceAll(',', '.'),
          );
          if (v == null || v < 0 || v >= f.value) {
            setState(() => error = S.of(context).mineralFixInvalid);
            return;
          }
          Navigator.of(context).pop(v);
        }

        return AlertDialog(
          scrollable: true,
          title: Text(S.of(context).mineralFixTitle(f.name)),
          content: TextField(
            controller: controller,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
            ],
            decoration: InputDecoration(
              labelText: S.of(context).mineralFixLabel,
              errorText: error,
            ),
            onSubmitted: (_) => save(),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(S.of(context).dialogCancelLabel),
            ),
            FilledButton(
              onPressed: save,
              child: Text(S.of(context).weighSaveAction),
            ),
          ],
        );
      },
    ),
  );
}
