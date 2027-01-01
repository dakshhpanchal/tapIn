import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:opennutritracker/core/styles/app_palette.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/home/presentation/bloc/home_bloc.dart';
import 'package:opennutritracker/core/utils/water_display.dart';
import 'package:opennutritracker/generated/l10n.dart';

/// #32: simple "how much did you just drink?" dialog. A slider feels
/// kinder than a numeric keypad for the common case where the person
/// already knows roughly how much they had — half a glass, a regular
/// glass, a large bottle — and only needs to land on the nearest
/// 50 ml. "Undo last" handles the more frustrating case where you tap
/// the wrong amount and want to take it back without doing the
/// mental arithmetic of "subtract X from the running total".
class LogWaterDialog extends StatefulWidget {
  static const int sliderMaxMl = 1000;
  static const int sliderStepMl = 50;
  static const int sliderDivisions = sliderMaxMl ~/ sliderStepMl;
  static const int sliderDefaultMl = 250;

  // The same in fluid ounces: up to about a litre, an ounce at a time, from
  // a cup.
  static const int sliderMaxFlOz = 34;
  static const int sliderDefaultFlOz = 8;

  const LogWaterDialog({super.key});

  @override
  State<LogWaterDialog> createState() => _LogWaterDialogState();
}

class _LogWaterDialogState extends State<LogWaterDialog> {
  /// The amount on the slider, in the unit shown; null until it is moved.
  double? _selected;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final flOz = WaterDisplay.usesFluidOunces(context);
    final selected =
        _selected ??
        (flOz
                ? LogWaterDialog.sliderDefaultFlOz
                : LogWaterDialog.sliderDefaultMl)
            .toDouble();
    final max = flOz
        ? LogWaterDialog.sliderMaxFlOz
        : LogWaterDialog.sliderMaxMl;
    final amount = NumberFormat.decimalPattern(
      Localizations.localeOf(context).toString(),
    ).format(selected.round());
    return AlertDialog(
      scrollable: true,
      shape: Dimens.shapeL,
      title: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(s.logWaterDialogTitle),
          Semantics(
            identifier: 'log-water-reset',
            container: true,
            child: TextButton(
              onPressed: selected == 0
                  ? null
                  : () => setState(() => _selected = 0),
              child: Text(s.buttonResetLabel),
            ),
          ),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            WaterDisplay.withUnit(
              context,
              s
                  .logWaterAmountLabel(selected.round())
                  .replaceFirst('${selected.round()}', amount),
            ),
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  color: Theme.of(context).colorScheme.primaryText,
                  fontWeight: FontWeight.w800,
                ),
          ),
          const SizedBox(height: 8),
          Semantics(
            identifier: 'log-water-slider',
            child: Slider(
              value: selected,
              min: 0,
              max: max.toDouble(),
              divisions: flOz ? max : LogWaterDialog.sliderDivisions,
              label: '$amount ${WaterDisplay.unitLabel(context)}',
              onChanged: (value) {
                setState(() => _selected = value);
              },
            ),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: Semantics(
              identifier: 'log-water-undo',
              child: TextButton.icon(
                icon: const Icon(Icons.undo_rounded),
                label: Text(s.logWaterUndoLabel),
                onPressed: _onUndoPressed,
              ),
            ),
          ),
        ],
      ),
      actions: [
        Semantics(
          identifier: 'log-water-cancel',
          child: TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(s.dialogCancelLabel),
          ),
        ),
        Semantics(
          identifier: 'log-water-save',
          child: FilledButton(
            onPressed: () => _onSavePressed(
              WaterDisplay.toMl(selected.round(), fluidOunces: flOz),
            ),
            child: Text(s.dialogOKLabel),
          ),
        ),
      ],
    );
  }

  Future<void> _onSavePressed(int amount) async {
    final navigator = Navigator.of(context);
    if (amount > 0) {
      await locator<HomeBloc>().addWaterIntake(amount);
    }
    if (mounted) {
      navigator.pop();
    }
  }

  Future<void> _onUndoPressed() async {
    final messenger = ScaffoldMessenger.of(context);
    final undone = await locator<HomeBloc>().undoLastWaterIntake();
    if (!mounted) return;
    if (!undone) {
      messenger.showSnackBar(
        SnackBar(content: Text(S.of(context).logWaterNothingToUndoLabel)),
      );
    }
  }
}
