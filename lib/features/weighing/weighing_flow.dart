import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:opennutritracker/core/domain/entity/intake_type_entity.dart';
import 'package:opennutritracker/core/utils/calc/density_calc.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/diary/presentation/bloc/calendar_day_bloc.dart';
import 'package:opennutritracker/features/diary/presentation/bloc/diary_bloc.dart';
import 'package:opennutritracker/features/home/presentation/bloc/home_bloc.dart';
import 'package:opennutritracker/features/meal_detail/presentation/bloc/meal_detail_bloc.dart';
import 'package:opennutritracker/features/weighing/pending_weighing.dart';
import 'package:opennutritracker/features/weighing/weighing_store.dart';
import 'package:opennutritracker/generated/l10n.dart';

/// The most a single use can plausibly take from a container. Anything
/// above it is far more likely a typo than a meal.
const maxWeighedUseGrams = 3000.0;

String _grams(BuildContext context, double g) =>
    '${NumberFormat.decimalPattern(Localizations.localeOf(context).toString()).format(double.parse(g.toStringAsFixed(1)))} g';

/// Asks for the container's weight; null when cancelled.
Future<double?> showContainerWeightDialog(
  BuildContext context, {
  required String title,
  required String body,
  required String identifier,
}) {
  final s = S.of(context);
  final controller = TextEditingController();
  return showDialog<double>(
    context: context,
    builder: (dialogContext) {
      String? error;
      return StatefulBuilder(
        builder: (dialogContext, setState) {
          void save() {
            final value = double.tryParse(
              controller.text.trim().replaceAll(',', '.'),
            );
            if (value == null || value <= 0 || value > 50000) {
              setState(() => error = s.weighInvalidWeight);
              return;
            }
            Navigator.of(dialogContext).pop(value);
          }

          return AlertDialog(
            scrollable: true,
            title: Text(title),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(body),
                const SizedBox(height: 16),
                Semantics(
                  identifier: '$identifier-field',
                  child: TextField(
                    controller: controller,
                    autofocus: true,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                    ],
                    decoration: InputDecoration(
                      labelText: s.weighWeightLabel,
                      suffixText: 'g',
                      errorText: error,
                    ),
                    onSubmitted: (_) => save(),
                  ),
                ),
              ],
            ),
            actions: [
              Semantics(
                identifier: '$identifier-cancel',
                container: true,
                child: TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: Text(s.dialogCancelLabel),
                ),
              ),
              Semantics(
                identifier: '$identifier-save',
                container: true,
                child: FilledButton(
                  onPressed: save,
                  child: Text(s.weighSaveAction),
                ),
              ),
            ],
          );
        },
      );
    },
  );
}

/// Weighs [meal]'s container before use and keeps the weight until the
/// after-weight comes in. Returns whether it was saved.
Future<bool> startWeighing(
  BuildContext context, {
  required MealEntity meal,
  required IntakeTypeEntity type,
  required DateTime day,
}) async {
  final s = S.of(context);
  final messenger = ScaffoldMessenger.maybeOf(context);
  final before = await showContainerWeightDialog(
    context,
    title: s.weighBeforeTitle,
    body: s.weighBeforeBody,
    identifier: 'weigh-before',
  );
  if (before == null) return false;
  await locator<WeighingStore>().put(
    PendingWeighing(
      meal: meal,
      type: type,
      day: DateTime(day.year, day.month, day.day),
      beforeGrams: before,
      weighedAt: DateTime.now(),
    ),
  );
  messenger?.showSnackBar(SnackBar(content: Text(s.weighBeforeSaved)));
  return true;
}

/// Asks for the weight after use and logs the difference. Returns whether
/// an intake was logged.
Future<bool> finishWeighing(
  BuildContext context,
  PendingWeighing weighing,
) async {
  final s = S.of(context);
  final messenger = ScaffoldMessenger.maybeOf(context);
  final name = weighing.meal.name ?? '';
  final after = await showContainerWeightDialog(
    context,
    title: s.weighAfterTitle,
    body: s.weighAfterBody(name, _grams(context, weighing.beforeGrams)),
    identifier: 'weigh-after',
  );
  if (after == null || !context.mounted) return false;
  final used = double.parse((weighing.beforeGrams - after).toStringAsFixed(1));
  if (used <= 0) {
    messenger?.showSnackBar(SnackBar(content: Text(s.weighAfterNotLess)));
    return false;
  }
  if (used > maxWeighedUseGrams) {
    messenger?.showSnackBar(
      SnackBar(content: Text(s.weighTooMuch(_grams(context, used)))),
    );
    return false;
  }
  final meal = weighing.meal;
  // Weighed in grams; a drink measured per millilitre is logged in ml, so
  // the grams are turned into ml with its density (honey 1.42 g/ml).
  final byVolume = meal.isLiquid && !meal.isSolid;
  final unit = byVolume
      ? UnitDropdownItem.ml.toString()
      : UnitDropdownItem.g.toString();
  final amount = byVolume
      ? double.parse((used / densityOf(meal)).toStringAsFixed(1))
      : used;
  final usedLabel = _grams(context, used);
  await locator<MealDetailBloc>().addIntake(
    context,
    unit,
    amount.toString(),
    weighing.type,
    meal,
    weighing.day,
  );
  await locator<WeighingStore>().remove(weighing.key);
  locator<HomeBloc>().add(const LoadItemsEvent());
  locator<DiaryBloc>().add(const LoadDiaryYearEvent());
  locator<CalendarDayBloc>().add(const RefreshCalendarDayEvent());
  messenger?.showSnackBar(
    SnackBar(content: Text(s.weighLogged(usedLabel, name))),
  );
  return true;
}
