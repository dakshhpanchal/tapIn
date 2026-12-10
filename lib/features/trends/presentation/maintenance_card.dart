import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:opennutritracker/core/domain/entity/body_weight_unit_entity.dart';
import 'package:opennutritracker/core/domain/entity/tracked_day_entity.dart';
import 'package:opennutritracker/core/domain/entity/weight_log_entity.dart';
import 'package:opennutritracker/core/domain/usecase/add_config_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_config_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_kcal_goal_breakdown_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_tracked_day_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_weight_log_usecase.dart';
import 'package:opennutritracker/core/presentation/widgets/app_card.dart';
import 'package:opennutritracker/core/styles/app_palette.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/core/utils/calc/unit_calc.dart';
import 'package:opennutritracker/core/utils/energy_display.dart';
import 'package:opennutritracker/core/utils/energy_unit_provider.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/core/utils/reload_diary_and_trends.dart';
import 'package:opennutritracker/features/home/presentation/bloc/home_bloc.dart';
import 'package:opennutritracker/features/settings/presentation/bloc/settings_bloc.dart';
import 'package:opennutritracker/features/trends/presentation/trends_calc.dart';
import 'package:opennutritracker/features/trends/presentation/weekly_checkin.dart';
import 'package:opennutritracker/generated/l10n.dart';
import 'package:provider/provider.dart';

/// What the card shows, read once.
class _MaintenanceData {
  final ({MaintenanceEstimate? estimate, MaintenanceShortfall shortfall})
  result;
  final double? formulaKcal;
  final double plannedDailyChange;
  final double? suggestion;
  final BodyWeightUnit unit;

  const _MaintenanceData({
    required this.result,
    required this.formulaKcal,
    required this.plannedDailyChange,
    required this.suggestion,
    required this.unit,
  });
}

/// Maintenance worked out from the logs, beside the formula's estimate, and
/// a suggested change to the daily goal when it is off. The change is made
/// only when Apply is tapped.
class MaintenanceCard extends StatefulWidget {
  /// Days and weights already loaded (Trends); read here when null (the
  /// goal screen).
  final List<TrackedDayEntity>? days;
  final List<WeightLogEntity>? weights;

  const MaintenanceCard({super.key, this.days, this.weights});

  @override
  State<MaintenanceCard> createState() => _MaintenanceCardState();
}

class _MaintenanceCardState extends State<MaintenanceCard> {
  late Future<_MaintenanceData> _data = _load();
  bool _applying = false;

  @override
  void didUpdateWidget(MaintenanceCard old) {
    super.didUpdateWidget(old);
    if (!identical(old.days, widget.days) ||
        !identical(old.weights, widget.weights)) {
      _data = _load();
    }
  }

  Future<_MaintenanceData> _load() async {
    final lastDay = trendsEndDay();
    final config = await locator<GetConfigUsecase>().getConfig();
    final days =
        widget.days ??
        await locator<GetTrackedDayUsecase>().getTrackedDaysByRange(
          DateTime(lastDay.year, lastDay.month, lastDay.day - 40),
          DateTime(lastDay.year, lastDay.month, lastDay.day, 23, 59, 59),
        );
    final weights =
        widget.weights ?? await locator<GetWeightLogUsecase>().getAllEntries();
    final breakdown = locator.isRegistered<GetKcalGoalBreakdownUsecase>()
        ? await locator<GetKcalGoalBreakdownUsecase>().getBreakdown()
        : null;
    final result = estimateMaintenance(
      days: [
        for (final d in days)
          (
            day: d.day,
            kcal: d.caloriesTracked,
            goal: d.calorieGoal,
            carbs: d.carbsTracked ?? 0,
            fat: d.fatTracked ?? 0,
            protein: d.proteinTracked ?? 0,
          ),
      ],
      weights: weights,
      lastDay: lastDay,
    );
    // The plan is how far the goal sits from the formula's maintenance,
    // whatever set it: the goal type, a manual adjustment or a locked total.
    final planned = breakdown == null
        ? 0.0
        : breakdown.totalKcalGoal -
              breakdown.activityKcal -
              breakdown.tdeeKcal;
    final estimate = result.estimate;
    return _MaintenanceData(
      result: result,
      formulaKcal: breakdown?.tdeeKcal,
      plannedDailyChange: planned,
      suggestion: estimate == null
          ? null
          : suggestKcalChange(
              estimate: estimate,
              plannedDailyChange: planned,
              lastApplied: config.lastKcalSuggestionApplied,
              now: DateTime.now(),
            ),
      unit: config.bodyWeightUnit,
    );
  }

  /// [listen] false outside build, as from a tap.
  String _energy(
    BuildContext context,
    double kcal, {
    bool signed = false,
    bool listen = true,
  }) {
    final kj = Provider.of<EnergyUnitProvider>(
      context,
      listen: listen,
    ).usesKilojoules;
    final v = (kj ? UnitCalc.kcalToKj(kcal) : kcal).round();
    final n = NumberFormat.decimalPattern(
      Localizations.localeOf(context).toString(),
    ).format(v.abs());
    final sign = !signed ? (v < 0 ? '−' : '') : (v > 0 ? '+' : (v < 0 ? '−' : '±'));
    final unit = listen
        ? EnergyDisplay.unitLabel(context)
        : EnergyDisplay.unitLabelStatic(context);
    return '$sign$n $unit';
  }

  String _weightChange(BuildContext context, double kg, BodyWeightUnit unit) {
    final (v, label) = unit == BodyWeightUnit.kg
        ? (kg, S.of(context).kgLabel)
        : (kg * 2.20462, S.of(context).lbsLabel);
    final shown = v.abs().toStringAsFixed(1);
    if (double.parse(shown) == 0) return '±$shown $label';
    return '${v > 0 ? '+' : '−'}$shown $label';
  }

  Future<void> _apply(double change) async {
    setState(() => _applying = true);
    final s = S.of(context);
    final shown = _energy(context, change, signed: true, listen: false);
    final messenger = ScaffoldMessenger.maybeOf(context);
    final config = await locator<GetConfigUsecase>().getConfig();
    final add = locator<AddConfigUsecase>();
    final locked = config.lockedKcalGoal;
    if (locked != null) {
      // A locked goal ignores the adjustment: the lock moves instead.
      await add.setConfigLockedKcalGoal((locked + change).roundToDouble());
    } else {
      await add.setConfigKcalAdjustment(
        ((config.userKcalAdjustment ?? 0) + change).roundToDouble(),
      );
    }
    await add.setConfigLastKcalSuggestionApplied(DateTime.now());
    if (locator.isRegistered<SettingsBloc>()) {
      final settings = locator<SettingsBloc>();
      await settings.updateTrackedDay(await settings.getCurrentLogicalDay());
      settings.add(LoadSettingsEvent());
    }
    if (locator.isRegistered<HomeBloc>()) {
      locator<HomeBloc>().add(const LoadItemsEvent());
    }
    reloadDiaryAndTrends();
    messenger?.showSnackBar(
      SnackBar(content: Text(s.suggestionApplied(shown))),
    );
    if (!mounted) return;
    setState(() {
      _applying = false;
      _data = _load();
    });
  }

  @override
  Widget build(BuildContext context) {
    // Nothing to read from (widget tests of other cards).
    if (!locator.isRegistered<GetConfigUsecase>()) {
      return const SizedBox.shrink();
    }
    final s = S.of(context);
    final text = Theme.of(context).textTheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final palette = isDark ? AppPalette.dark : AppPalette.light;
    final note = text.bodySmall?.copyWith(color: palette.textMuted);
    return Semantics(
      identifier: 'maintenance-card',
      container: true,
      child: AppCard(
        padding: const EdgeInsets.all(Dimens.spacing20),
        child: FutureBuilder<_MaintenanceData>(
          future: _data,
          builder: (context, snapshot) {
            final data = snapshot.data;
            if (snapshot.hasError) return const SizedBox.shrink();
            final children = <Widget>[
              Text(s.maintenanceTitle, style: text.titleMedium),
              const SizedBox(height: Dimens.spacing8),
            ];
            if (data == null) {
              children.add(const LinearProgressIndicator());
            } else {
              final e = data.result.estimate;
              if (e == null) {
                final short = data.result.shortfall;
                children.add(
                  Text(
                    short.moreLoggedDays > 0
                        ? s.maintenanceNeedsDays(short.moreLoggedDays)
                        : s.maintenanceNeedsWeights,
                    style: text.bodyMedium,
                  ),
                );
              } else {
                children.addAll([
                  Text(
                    s.maintenanceValue(_energy(context, e.kcal)),
                    style: text.headlineSmall?.copyWith(
                      color: palette.textStrong,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: Dimens.spacing4),
                  Text(
                    s.maintenanceBasis(
                      e.loggedDays,
                      _weightChange(context, e.weightChangeKg, data.unit),
                      e.spanDays,
                    ),
                    style: note,
                  ),
                  Text(s.maintenanceAssumption, style: note),
                ]);
              }
              if (data.formulaKcal != null) {
                children.addAll([
                  const SizedBox(height: Dimens.spacing8),
                  Text(
                    s.maintenanceFormula(_energy(context, data.formulaKcal!)),
                    style: text.bodyMedium,
                  ),
                ]);
              }
              final change = data.suggestion;
              if (e != null && change != null) {
                children.addAll([
                  const Divider(height: Dimens.spacing24),
                  Text(s.suggestionTitle, style: text.titleSmall),
                  const SizedBox(height: Dimens.spacing4),
                  Text(
                    s.suggestionBody(
                      _energy(context, e.avgGoal),
                      _energy(context, data.plannedDailyChange, signed: true),
                      _energy(context, e.kcal + data.plannedDailyChange),
                      _energy(context, change, signed: true),
                    ),
                    style: text.bodyMedium,
                  ),
                  const SizedBox(height: Dimens.spacing8),
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: Semantics(
                      identifier: 'maintenance-apply',
                      container: true,
                      child: FilledButton(
                        onPressed: _applying ? null : () => _apply(change),
                        child: Text(s.suggestionApply),
                      ),
                    ),
                  ),
                ]);
              }
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            );
          },
        ),
      ),
    );
  }
}
