import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:opennutritracker/core/presentation/widgets/title_with_reset.dart';
import 'package:opennutritracker/core/domain/entity/config_entity.dart';
import 'package:opennutritracker/core/domain/usecase/get_user_usecase.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/core/utils/reload_diary_and_trends.dart';
import 'package:opennutritracker/core/utils/water_display.dart';
import 'package:opennutritracker/features/home/presentation/bloc/home_bloc.dart';
import 'package:opennutritracker/features/profile/presentation/bloc/profile_bloc.dart';
import 'package:opennutritracker/features/settings/presentation/bloc/settings_bloc.dart';
import 'package:opennutritracker/generated/l10n.dart';

/// #32: focused entry for the daily water goal. Follows the same single-
/// purpose-dialog pattern as the other Calculations entries split out in
/// the #414 refactor — one number to change, a clear reset back to the
/// default, save closes the dialog and reloads the home chip so the new
/// goal shows up without restarting the app.
class WaterGoalDialog extends StatefulWidget {
  final SettingsBloc settingsBloc;
  final HomeBloc homeBloc;

  const WaterGoalDialog({
    super.key,
    required this.settingsBloc,
    required this.homeBloc,
  });

  @override
  State<WaterGoalDialog> createState() => _WaterGoalDialogState();
}

class _WaterGoalDialogState extends State<WaterGoalDialog> {
  static const int _minGoalMl = 100;
  static const int _maxGoalMl = 10000;
  static const int _stepMl = 100;

  // The same in fluid ounces.
  static const int _minGoalFlOz = 4;
  static const int _maxGoalFlOz = 336;
  static const int _stepFlOz = 4;

  /// Whether the field and the slider are in fluid ounces. The goal itself
  /// stays in ml.
  bool _flOz = false;

  int _shown(int ml) => WaterDisplay.fromMl(ml, fluidOunces: _flOz);

  bool _loaded = false;
  int _goalMl = ConfigEntity.defaultDailyWaterGoalMl;
  int _seedGoalMl = ConfigEntity.defaultDailyWaterGoalMl;
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController();
    _load();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final flOz = WaterDisplay.usesFluidOunces(context);
    if (flOz == _flOz) return;
    _flOz = flOz;
    if (_loaded) _controller.text = _shown(_goalMl).toString();
  }

  Future<void> _load() async {
    final stored = await widget.settingsBloc.getDailyWaterGoalMl();
    final user = await locator<GetUserUsecase>().getUserData();
    final seed = ConfigEntity.seedWaterGoalForGender(
      user.gender,
      caloriesProfile: user.caloriesProfile,
    );
    if (!mounted) return;
    final initial = stored ?? seed;
    setState(() {
      _goalMl = initial;
      _seedGoalMl = seed;
      _controller.text = _shown(initial).toString();
      _loaded = true;
    });
  }

  void _applyTextInput() {
    final parsed = int.tryParse(_controller.text);
    if (parsed == null) {
      _controller.text = _shown(_goalMl).toString();
      return;
    }
    // Left as it was: a goal set in ml is not rounded to whole ounces.
    if (parsed == _shown(_goalMl) && _goalMl >= _minGoalMl) return;
    final goalMl = WaterDisplay.toMl(
      parsed,
      fluidOunces: _flOz,
    ).clamp(_minGoalMl, _maxGoalMl);
    setState(() => _goalMl = goalMl);
    _controller.text = _shown(goalMl).toString();
  }

  Future<void> _save() async {
    // Apply any value still sitting in the text field, so typing a
    // number and tapping OK works without pressing Done first.
    // Same fix as the macro split dialog (#525).
    _applyTextInput();
    await widget.settingsBloc.setDailyWaterGoalMl(_goalMl);
    widget.homeBloc.add(const LoadItemsEvent());
    locator<ProfileBloc>().add(LoadProfileEvent());
    reloadDiaryAndTrends();
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final min = _flOz ? _minGoalFlOz : _minGoalMl;
    final max = _flOz ? _maxGoalFlOz : _maxGoalMl;
    return AlertDialog(
      scrollable: true,
      title: TitleWithReset(
        title: s.settingsWaterGoalLabel,
        action: Semantics(
          identifier: 'water-goal-reset',
          container: true,
          child: TextButton(
            onPressed: _loaded
                ? () {
                    setState(() => _goalMl = _seedGoalMl);
                    _controller.text = _shown(_goalMl).toString();
                  }
                : null,
            child: Text(s.buttonResetLabel),
          ),
        ),
      ),
      content: !_loaded
          ? const SizedBox(
              height: 80,
              child: Center(child: CircularProgressIndicator()),
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  s.settingsWaterGoalDescription,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 16),
                Semantics(
                  identifier: 'water-goal-input',
                  child: TextField(
                    controller: _controller,
                    keyboardType: const TextInputType.numberWithOptions(
                      signed: false,
                      decimal: false,
                    ),
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    textAlign: TextAlign.right,
                    decoration: InputDecoration(
                      suffixText: WaterDisplay.unitLabel(context),
                      isDense: true,
                    ),
                    onSubmitted: (_) => _applyTextInput(),
                    onEditingComplete: _applyTextInput,
                  ),
                ),
                Semantics(
                  identifier: 'water-goal-slider',
                  child: Slider(
                    min: min.toDouble(),
                    max: max.toDouble(),
                    divisions: (max - min) ~/ (_flOz ? _stepFlOz : _stepMl),
                    value: _shown(
                      _goalMl,
                    ).toDouble().clamp(min.toDouble(), max.toDouble()),
                    label: WaterDisplay.formatWithUnit(context, _goalMl),
                    onChanged: (value) {
                      setState(
                        () => _goalMl = WaterDisplay.toMl(
                          value.round(),
                          fluidOunces: _flOz,
                        ),
                      );
                      _controller.text = _shown(_goalMl).toString();
                    },
                  ),
                ),
              ],
            ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(s.dialogCancelLabel),
        ),
        Semantics(
          identifier: 'water-goal-save',
          child: FilledButton(
            onPressed: _loaded ? _save : null,
            child: Text(s.dialogOKLabel),
          ),
        ),
      ],
    );
  }
}
