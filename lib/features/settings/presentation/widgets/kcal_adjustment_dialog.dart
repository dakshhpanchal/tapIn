import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:opennutritracker/core/domain/entity/calories_profile_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_gender_entity.dart';
import 'package:opennutritracker/core/presentation/widgets/calories_profile_info_dialog.dart';
import 'package:opennutritracker/core/utils/calc/calorie_goal_calc.dart';
import 'package:opennutritracker/core/utils/calc/unit_calc.dart';
import 'package:opennutritracker/core/utils/energy_unit_provider.dart';
import 'package:opennutritracker/core/utils/reload_diary_and_trends.dart';
import 'package:opennutritracker/features/home/presentation/bloc/home_bloc.dart';
import 'package:opennutritracker/features/profile/presentation/bloc/profile_bloc.dart';
import 'package:opennutritracker/features/settings/presentation/bloc/settings_bloc.dart';
import 'package:opennutritracker/generated/l10n.dart';
import 'package:provider/provider.dart';

/// Daily kcal/kJ adjustment slider, paired with the TDEE reference and
/// (for non-binary users) the calorie-profile picker that decides which
/// reference equation is used. Everything in this dialog is about how
/// the daily kcal goal is computed — macro distribution, per-meal split,
/// and nutrient goals each live behind their own Settings entries.
class KcalAdjustmentDialog extends StatefulWidget {
  final SettingsBloc settingsBloc;
  final ProfileBloc profileBloc;
  final HomeBloc homeBloc;

  const KcalAdjustmentDialog({
    super.key,
    required this.settingsBloc,
    required this.profileBloc,
    required this.homeBloc,
  });

  @override
  State<KcalAdjustmentDialog> createState() => _KcalAdjustmentDialogState();
}

class _KcalAdjustmentDialogState extends State<KcalAdjustmentDialog> {
  static const double _minKcalAdjustment = -1000;
  static const double _maxKcalAdjustment = 1000;

  double _kcalAdjustment = 0;
  UserEntity? _user;
  bool _loaded = false;

  late final TextEditingController _kcalController;

  /// The daily total, typed in instead of the adjustment.
  final _totalController = TextEditingController();
  final _totalFocusNode = FocusNode();

  /// The goal before the user's adjustment and activities, from the weight.
  double? _base;

  /// Whether the total was typed in since it was last filled in.
  bool _totalEdited = false;

  /// The total stays as it is when the weight changes.
  bool _locked = false;

  /// Whether the user has typed into the field since it was last filled
  /// in. Untouched kJ text is a rounded conversion (100 kcal shows as
  /// 418 kJ), so re-parsing it would drift the stored value (#1371).
  bool _kcalTextEdited = false;

  /// A typed value is also applied when the field loses focus, so the
  /// slider follows it once the keyboard closes: the iOS number pad has no
  /// return key, so a submit never comes (#1324).
  late final FocusNode _kcalFocusNode;

  @override
  void initState() {
    super.initState();
    _kcalController = TextEditingController(text: '0');
    _kcalFocusNode = FocusNode()..addListener(_onKcalFocusChanged);
    _load();
  }

  @override
  void dispose() {
    _kcalController.dispose();
    _kcalFocusNode.dispose();
    _totalController.dispose();
    _totalFocusNode.dispose();
    super.dispose();
  }

  void _onKcalFocusChanged() {
    if (!mounted || _kcalFocusNode.hasFocus) return;
    _applyKcalInput();
  }

  Future<void> _load() async {
    var kcal = await widget.settingsBloc.getKcalAdjustment();
    final user = await widget.profileBloc.getUser();
    final locked = await widget.settingsBloc.getLockedKcalGoal();
    final base = CalorieGoalCalc.getBaseKcalGoal(user);
    // Locked, the adjustment is whatever keeps the total there today.
    if (locked != null) kcal = locked - base;
    if (!mounted) return;
    final usesKj = Provider.of<EnergyUnitProvider>(
      context,
      listen: false,
    ).usesKilojoules;
    final display = usesKj ? UnitCalc.kcalToKj(kcal) : kcal;
    setState(() {
      _kcalAdjustment = kcal;
      _user = user;
      _base = base;
      _locked = locked != null;
      _kcalController.text = display.round().toString();
      _loaded = true;
    });
  }

  void _applyKcalInput() {
    if (!_kcalTextEdited) return;
    _kcalTextEdited = false;
    // The text field always reads in whichever unit the user is
    // seeing; convert back to kcal once for storage so the persisted
    // value stays consistent across unit toggles.
    final usesKj = Provider.of<EnergyUnitProvider>(
      context,
      listen: false,
    ).usesKilojoules;
    final parsed = int.tryParse(_kcalController.text);
    if (parsed == null) {
      // Bad input — snap the field back to the last good value.
      final display = usesKj
          ? UnitCalc.kcalToKj(_kcalAdjustment)
          : _kcalAdjustment;
      _kcalController.text = display.round().toString();
      return;
    }
    final asKcal = usesKj
        ? UnitCalc.kjToKcal(parsed.toDouble())
        : parsed.toDouble();
    final clamped = asKcal
        .clamp(_minKcalAdjustment, _maxKcalAdjustment)
        .toDouble();
    final clampedDisplay = usesKj ? UnitCalc.kcalToKj(clamped) : clamped;
    setState(() => _kcalAdjustment = clamped);
    _kcalController.text = clampedDisplay.round().toString();
  }

  /// Applies whatever is typed as soon as it parses, so the slider and the
  /// saved value follow every keystroke instead of waiting for the field to
  /// lose focus. A lone '-' (mid-typing a negative number) is ignored.
  void _applyLive(String text) {
    _kcalTextEdited = true;
    final parsed = int.tryParse(text);
    if (parsed == null) return;
    final usesKj = Provider.of<EnergyUnitProvider>(
      context,
      listen: false,
    ).usesKilojoules;
    final asKcal = usesKj
        ? UnitCalc.kjToKcal(parsed.toDouble())
        : parsed.toDouble();
    setState(
      () => _kcalAdjustment = asKcal.clamp(
        _minKcalAdjustment,
        _maxKcalAdjustment,
      ),
    );
  }

  /// Moves the adjustment by [delta] in the unit on screen (kcal or kJ).
  void _nudge(int delta, {bool negate = false}) {
    final usesKj = Provider.of<EnergyUnitProvider>(
      context,
      listen: false,
    ).usesKilojoules;
    final shown =
        (usesKj ? UnitCalc.kcalToKj(_kcalAdjustment) : _kcalAdjustment).round();
    final next = negate ? -shown : shown + delta;
    final asKcal = usesKj
        ? UnitCalc.kjToKcal(next.toDouble())
        : next.toDouble();
    final clamped = asKcal.clamp(_minKcalAdjustment, _maxKcalAdjustment);
    setState(() => _kcalAdjustment = clamped);
    final clampedShown = usesKj ? UnitCalc.kcalToKj(clamped) : clamped;
    _kcalController.text = clampedShown.round().toString();
    _kcalTextEdited = false;
  }

  /// The daily total in the unit on screen.
  double _totalShown(bool usesKj) {
    final total = (_base ?? 0) + _kcalAdjustment;
    return usesKj ? UnitCalc.kcalToKj(total) : total;
  }

  /// A typed total becomes the adjustment that reaches it. It is not held to
  /// the slider's range.
  void _applyTotal() {
    if (!_totalEdited) return;
    _totalEdited = false;
    final base = _base;
    final typed = int.tryParse(_totalController.text.trim());
    if (base == null || typed == null || typed <= 0) return;
    final usesKj = Provider.of<EnergyUnitProvider>(
      context,
      listen: false,
    ).usesKilojoules;
    final kcal = usesKj
        ? UnitCalc.kjToKcal(typed.toDouble())
        : typed.toDouble();
    if ((kcal - (base + _kcalAdjustment)).abs() < 0.5) return;
    setState(() => _kcalAdjustment = kcal - base);
    final shown = usesKj ? UnitCalc.kcalToKj(_kcalAdjustment) : _kcalAdjustment;
    _kcalController.text = shown.round().toString();
    _kcalTextEdited = false;
  }

  Widget _totalSection(BuildContext context, bool usesKj, String unitLabel) {
    if (!_totalFocusNode.hasFocus) {
      final text = _totalShown(usesKj).round().toString();
      if (_totalController.text != text) _totalController.text = text;
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(height: 32),
        Row(
          children: [
            Expanded(
              child: Text(
                'Daily Total',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            SizedBox(
              width: MediaQuery.textScalerOf(context).scale(128),
              child: Semantics(
                identifier: 'kcal-total-input',
                child: TextField(
                  controller: _totalController,
                  focusNode: _totalFocusNode,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  textAlign: TextAlign.right,
                  decoration: InputDecoration(
                    suffixText: unitLabel,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 12,
                    ),
                  ),
                  onChanged: (_) => _totalEdited = true,
                  onSubmitted: (_) => _applyTotal(),
                  onEditingComplete: () {
                    _applyTotal();
                    _totalFocusNode.unfocus();
                  },
                  onTapOutside: (_) {
                    _applyTotal();
                    _totalFocusNode.unfocus();
                  },
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          'Before activities, which add to it.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        Semantics(
          identifier: 'kcal-total-lock',
          child: SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Lock Daily Total'),
            subtitle: const Text(
              'Keeps this total when you log a new weight. Off, it follows '
              'your weight.',
            ),
            value: _locked,
            onChanged: (v) {
              _applyTotal();
              setState(() => _locked = v);
            },
          ),
        ),
      ],
    );
  }

  Future<void> _openCaloriesProfileDialog() async {
    final user = _user;
    if (user == null) return;
    final selected = await showDialog<CaloriesProfileEntity>(
      context: context,
      builder: (ctx) => CaloriesProfileInfoDialog(
        initialProfile: user.caloriesProfile ?? CaloriesProfileEntity.averaged,
      ),
    );
    if (selected == null) return;
    user.caloriesProfile = selected;
    await widget.profileBloc.updateUser(user);
    if (!mounted) return;
    setState(() => _user = user);
  }

  Future<void> _save() async {
    // Apply any value still sitting in the text field. Without this,
    // typing a number and tapping OK (without pressing the keyboard's
    // Done key first) silently saved the slider's last value instead.
    // Same fix as the macro split dialog (#525).
    _applyKcalInput();
    // round(), not toInt(): a kJ slider step converts to kcal with float
    // noise (209.2 / 4.184 = 49.999…) that truncation turns into 49.
    _applyTotal();
    final adjustment = _kcalAdjustment.round().toDouble();
    await widget.settingsBloc.setKcalAdjustment(adjustment);
    final base = _base;
    await widget.settingsBloc.setLockedKcalGoal(
      _locked && base != null ? (base + adjustment).roundToDouble() : null,
    );
    widget.settingsBloc.add(LoadSettingsEvent());
    widget.homeBloc.add(const LoadItemsEvent());
    // Recompute today's stored kcal goal so the diary card reflects
    // the new adjustment immediately instead of waiting for tomorrow.
    await widget.settingsBloc.updateTrackedDay(
      await widget.settingsBloc.getCurrentLogicalDay(),
    );
    reloadDiaryAndTrends();
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return AlertDialog(
      title: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              context.watch<EnergyUnitProvider>().usesKilojoules
                  ? s.settingsKjAdjustmentLabel
                  : s.settingsKcalAdjustmentLabel,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 8),
          TextButton(
            onPressed: _loaded
                ? () {
                    setState(() => _kcalAdjustment = 0);
                    _kcalController.text = '0';
                    _kcalTextEdited = false;
                  }
                : null,
            child: Text(s.buttonResetLabel),
          ),
        ],
      ),
      content: !_loaded
          ? const SizedBox(
              height: 80,
              child: Center(child: CircularProgressIndicator()),
            )
          : SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // The TDEE equation is fixed (IOM 2005 is what every
                  // build currently ships) but kept visible here as a
                  // read-only reference so the source of the kcal target
                  // doesn't feel hidden.
                  DropdownButtonFormField(
                    isExpanded: true,
                    itemHeight: null,
                    decoration: InputDecoration(
                      enabled: false,
                      filled: false,
                      labelText: s.calculationsTDEELabel,
                    ),
                    items: [
                      DropdownMenuItem(
                        child: Text(
                          '${s.calculationsTDEEIOM2006Label} ${s.calculationsRecommendedLabel}',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                    onChanged: null,
                  ),
                  // The calorie reference picker only shows for non-binary
                  // users since the male/female equations are unambiguous
                  // for binary ones — the picker has nothing to offer them.
                  if (_user?.gender == UserGenderEntity.nonBinary) ...[
                    const SizedBox(height: 16),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.tune_outlined),
                      title: Text(s.caloriesProfileInfoTitle),
                      subtitle: Text(
                        (_user?.caloriesProfile ??
                                CaloriesProfileEntity.averaged)
                            .getName(context),
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: _openCaloriesProfileDialog,
                    ),
                  ],
                  const SizedBox(height: 24),
                  Builder(
                    builder: (context) {
                      final usesKj = context
                          .watch<EnergyUnitProvider>()
                          .usesKilojoules;
                      final unitLabel = usesKj ? s.kjLabel : s.kcalLabel;
                      final headingLabel = usesKj
                          ? s.dailyKjAdjustmentLabel
                          : s.dailyKcalAdjustmentLabel;
                      final display = usesKj
                          ? UnitCalc.kcalToKj(_kcalAdjustment)
                          : _kcalAdjustment;
                      final displayMin = usesKj
                          ? UnitCalc.kcalToKj(_minKcalAdjustment)
                          : _minKcalAdjustment;
                      final displayMax = usesKj
                          ? UnitCalc.kcalToKj(_maxKcalAdjustment)
                          : _maxKcalAdjustment;
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  headingLabel,
                                  style: Theme.of(
                                    context,
                                  ).textTheme.titleMedium,
                                ),
                              ),
                              SizedBox(
                                // Scale with the user's text setting so the value
                                // and unit suffix stay readable at large fonts.
                                width: MediaQuery.textScalerOf(
                                  context,
                                ).scale(128),
                                child: Semantics(
                                  identifier: 'kcal-adjustment-input',
                                  child: TextField(
                                    controller: _kcalController,
                                    focusNode: _kcalFocusNode,
                                    keyboardType:
                                        const TextInputType.numberWithOptions(
                                          signed: true,
                                          decimal: false,
                                        ),
                                    inputFormatters: [
                                      FilteringTextInputFormatter.allow(
                                        RegExp(r'^-?\d*'),
                                      ),
                                    ],
                                    textAlign: TextAlign.right,
                                    decoration: InputDecoration(
                                      suffixText: unitLabel,
                                      isDense: true,
                                      contentPadding:
                                          const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 12,
                                          ),
                                    ),
                                    onChanged: _applyLive,
                                    onSubmitted: (_) => _applyKcalInput(),
                                    onEditingComplete: _applyKcalInput,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          Semantics(
                            identifier: 'kcal-adjustment-slider',
                            child: Slider(
                              min: displayMin,
                              max: displayMax,
                              value: display.clamp(displayMin, displayMax),
                              label: '${display.round()} $unitLabel',
                              onChanged: (value) {
                                // Whole kcal/kJ steps, not 10s: the slider is
                                // continuous and rounded here.
                                final shown = value.roundToDouble();
                                final asKcal = usesKj
                                    ? UnitCalc.kjToKcal(shown)
                                    : shown;
                                setState(() => _kcalAdjustment = asKcal);
                                _kcalController.text = shown.round().toString();
                                _kcalTextEdited = false;
                              },
                            ),
                          ),
                          Wrap(
                            alignment: WrapAlignment.center,
                            spacing: 8,
                            runSpacing: 4,
                            children: [
                              for (final d in const [-100, -10, -1, 1, 10, 100])
                                ActionChip(
                                  label: Text(d > 0 ? '+$d' : '$d'),
                                  visualDensity: VisualDensity.compact,
                                  onPressed: () => _nudge(d),
                                ),
                              ActionChip(
                                avatar: const Icon(
                                  Icons.swap_vert_rounded,
                                  size: 16,
                                ),
                                label: const Text('+/−'),
                                visualDensity: VisualDensity.compact,
                                onPressed: () => _nudge(0, negate: true),
                              ),
                            ],
                          ),
                          _totalSection(context, usesKj, unitLabel),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(s.dialogCancelLabel),
        ),
        Semantics(
          identifier: 'kcal-adjustment-save',
          child: TextButton(
            onPressed: _loaded ? _save : null,
            child: Text(s.dialogOKLabel),
          ),
        ),
      ],
    );
  }
}
