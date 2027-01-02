import 'package:auto_size_text/auto_size_text.dart';
import 'dart:math' as math;

import 'package:animated_flip_counter/animated_flip_counter.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:opennutritracker/core/presentation/widgets/app_card.dart';
import 'package:opennutritracker/core/styles/app_palette.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/core/utils/calc/unit_calc.dart';
import 'package:opennutritracker/core/utils/energy_unit_provider.dart';
import 'package:opennutritracker/features/settings/presentation/widgets/kcal_goal_info_screen.dart';
import 'package:percent_indicator/circular_percent_indicator.dart';
import 'package:opennutritracker/generated/l10n.dart';
import 'package:provider/provider.dart';

class DashboardWidget extends StatefulWidget {
  final double totalKcalDaily;
  final double totalKcalLeft;
  final double totalKcalSupplied;
  final double totalKcalBurned;
  final double totalCarbsIntake;
  final double totalFatsIntake;
  final double totalProteinsIntake;
  final double totalCarbsGoal;
  final double totalFatsGoal;
  final double totalProteinsGoal;

  /// Shown at the top right, where Burned was: the weight.
  final Widget? topRight;

  /// A subcard inside the dashboard, under the ring: the steps.
  final Widget? bottom;

  const DashboardWidget({
    super.key,
    required this.totalKcalSupplied,
    required this.totalKcalBurned,
    required this.totalKcalDaily,
    required this.totalKcalLeft,
    required this.totalCarbsIntake,
    required this.totalFatsIntake,
    required this.totalProteinsIntake,
    required this.totalCarbsGoal,
    required this.totalFatsGoal,
    required this.totalProteinsGoal,
    this.topRight,
    this.bottom,
  });

  @override
  State<DashboardWidget> createState() => _DashboardWidgetState();
}

class _DashboardWidgetState extends State<DashboardWidget> {
  /// The three macros keep one text size: the one the longest of them needs.
  final _macroLabels = AutoSizeGroup();
  final _macroValues = AutoSizeGroup();

  void _openKcalGoalInfoScreen() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const KcalGoalInfoScreen(),
      ),
    );
  }

  static const _ringRadius = 90.0;

  /// Where the ring starts: up between the two stats, and lower the less room
  /// there is beside it, so it never touches the weight.
  double _ringTop(BuildContext context, double width) {
    final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
    var top = Dimens.spacing32;
    // The inner bottom corner of "101.5 kg" with its pencil, then of the
    // label under it: how far in from the edge, and how far down.
    for (final (inset, bottom) in [
      (22 + 66 * scale, 46 + 22 * scale),
      (4 + 40 * scale, 46 + 38 * scale),
    ]) {
      final dx = width / 2 - inset;
      const reach = _ringRadius + 6;
      final dy = dx >= reach
          ? 0.0
          : math.sqrt(reach * reach - math.max(dx, 0) * math.max(dx, 0));
      top = math.max(top, bottom + dy - _ringRadius);
    }
    return top;
  }

  @override
  Widget build(BuildContext context) {
    double kcalValue = 0;
    double gaugeValue = 0;
    final usesKilojoules = context.watch<EnergyUnitProvider>().usesKilojoules;
    String kcalLabelText = usesKilojoules
        ? '${S.of(context).kjLabel} ${S.of(context).energyLeftLabel}'
        : S.of(context).kcalLeftLabel;

    // Left or over is the difference of the two whole numbers shown on screen.
    // Subtracting first and cutting off after made 2651 of 2650 read "0 too much".
    final goalWhole = widget.totalKcalDaily.roundToDouble();
    final suppliedWhole = widget.totalKcalSupplied.roundToDouble();
    final kcalLeft =
        (widget.totalKcalLeft +
                (goalWhole - widget.totalKcalDaily) -
                (suppliedWhole - widget.totalKcalSupplied))
            .roundToDouble();

    if (kcalLeft > goalWhole) {
      kcalValue = goalWhole;
      gaugeValue = 0;
    } else if (kcalLeft < 0) {
      kcalValue = kcalLeft.abs();
      gaugeValue = 1;
      kcalLabelText = usesKilojoules
          ? '${S.of(context).kjLabel} ${S.of(context).energyTooMuchLabel}'
          : S.of(context).kcalTooMuchLabel;
    } else {
      kcalValue = kcalLeft;
      gaugeValue = goalWhole > 0 ? (goalWhole - kcalLeft) / goalWhole : 0;
    }
    final number = NumberFormat.decimalPattern(
      Localizations.localeOf(context).toString(),
    );
    final displayValue = usesKilojoules ? UnitCalc.kcalToKj(kcalValue) : kcalValue;
    final displaySupplied = usesKilojoules
        ? UnitCalc.kcalToKj(widget.totalKcalSupplied)
        : widget.totalKcalSupplied;

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final palette = isDark ? AppPalette.dark : AppPalette.light;
    final textTheme = Theme.of(context).textTheme;
    final progressColor = kcalLeft < 0
        ? Theme.of(context).colorScheme.error
        : Theme.of(context).colorScheme.primary;

    return Padding(
      padding: const EdgeInsets.fromLTRB(Dimens.spacing16, Dimens.spacing8, Dimens.spacing16, Dimens.spacing4),
      child: Column(
        children: [
          AppCard(
            // Even spacing: 20 round the edge and between ring and steps.
            padding: const EdgeInsets.all(Dimens.spacing20),
            child: Column(
              children: [
                // The ring sits up between Supplied and Weight rather than
                // below them; the corners of its box are empty. Stats first,
                // so they are read first; the weight's pencil is clear of the
                // ring's box.
                LayoutBuilder(
                  builder: (context, box) => Stack(
                  children: [
                    Row(
                      children: [
                        // tapIn: the weight where Burned was. Activities are not
                        // tracked, so Burned only ever read 0.
                        Expanded(
                          child: _MiniStat(
                            icon: Icons.arrow_downward_rounded,
                            value: number.format(displaySupplied.round()),
                            label: S.of(context).suppliedLabel,
                            color: palette.proteinColor,
                          ),
                        ),
                        if (widget.topRight != null)
                          Expanded(
                            child: Align(
                              alignment: AlignmentDirectional.topEnd,
                              child: widget.topRight,
                            ),
                          ),
                      ],
                    ),
                    Padding(
                      padding: EdgeInsets.only(top: _ringTop(context, box.maxWidth)),
                      child: Center(
                        child: Semantics(
                          identifier: 'home-kcal-gauge',
                          label: '${number.format(displayValue.round())} $kcalLabelText',
                          hint: S.of(context).settingsKcalGoalInfoLabel,
                          button: true,
                          excludeSemantics: true,
                          // excludeSemantics strips the GestureDetector's semantic
                          // tap action along with the rest of the subtree, so the
                          // node needs its own onTap for screen readers to be able
                          // to activate the button it announces.
                          onTap: _openKcalGoalInfoScreen,
                          // Tapping the gauge opens the calorie-goal transparency
                          // screen, so the central number on the dashboard is one
                          // tap away from its full derivation.
                          child: Tooltip(
                            message: S.of(context).settingsKcalGoalInfoLabel,
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: _openKcalGoalInfoScreen,
                              child: CircularPercentIndicator(
                                radius: _ringRadius,
                                lineWidth: 16,
                                percent: gaugeValue.clamp(0.0, 1.0),
                                animation: true,
                                // The dashboard's first-ever build of a session (a
                                // cold start, or landing on Home right after
                                // seeding/onboarding) must show the real value
                                // immediately — animating up from 0% every time
                                // reads as the data being wrong for a beat, not as
                                // a nice reveal. Later rebuilds (e.g. logging a
                                // meal) still animate from the old percent, since
                                // that's a real, visible change worth animating.
                                animateToInitialPercent: false,
                                animationDuration: 800,
                                curve: AppMotion.emphasized,
                                circularStrokeCap: CircularStrokeCap.round,
                                backgroundColor: palette.surfaceMuted,
                                progressColor: progressColor,
                                // Inside the ring at any text size.
                                center: ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxWidth: 2 * (_ringRadius - 24),
                                  ),
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        AnimatedFlipCounter(
                                          duration: const Duration(milliseconds: 800),
                                          curve: AppMotion.emphasized,
                                          value: displayValue.round(),
                                          thousandSeparator:
                                              number.symbols.GROUP_SEP,
                                          textStyle: textTheme.displaySmall?.copyWith(height: 1),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(kcalLabelText, style: textTheme.bodyMedium?.copyWith(color: palette.textMuted)),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                  ),
                ),
                if (widget.bottom != null) ...[
                  const SizedBox(height: Dimens.spacing20),
                  widget.bottom!,
                ],
              ],
            ),
          ),
          const SizedBox(height: Dimens.spacing12),
          Row(
            children: [
              Expanded(
                child: _MacroTile(
                  label: S.of(context).carbsLabel,
                  intake: widget.totalCarbsIntake,
                  goal: widget.totalCarbsGoal,
                  color: palette.carbs,
                  palette: palette,
                  labels: _macroLabels,
                  values: _macroValues,
                ),
              ),
              const SizedBox(width: Dimens.spacing12),
              Expanded(
                child: _MacroTile(
                  label: S.of(context).fatLabel,
                  intake: widget.totalFatsIntake,
                  goal: widget.totalFatsGoal,
                  color: palette.fat,
                  palette: palette,
                  labels: _macroLabels,
                  values: _macroValues,
                ),
              ),
              const SizedBox(width: Dimens.spacing12),
              Expanded(
                child: _MacroTile(
                  label: S.of(context).proteinLabel,
                  intake: widget.totalProteinsIntake,
                  goal: widget.totalProteinsGoal,
                  color: palette.protein,
                  palette: palette,
                  labels: _macroLabels,
                  values: _macroValues,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  final IconData icon;
  final String value;
  final String label;
  final Color color;
  const _MiniStat({
    required this.icon,
    required this.value,
    required this.label,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(color: color.withValues(alpha: 0.16), shape: BoxShape.circle),
          child: Icon(icon, color: color, size: 20),
        ),
        const SizedBox(height: 6),
        Text(value,
            maxLines: 1, overflow: TextOverflow.ellipsis, style: textTheme.titleMedium),
        Text(label,
            maxLines: 1, overflow: TextOverflow.ellipsis, style: textTheme.labelSmall),
      ],
    );
  }
}

class _MacroTile extends StatelessWidget {
  final String label;
  final double intake;
  final double goal;
  final Color color;
  final AppPalette palette;
  final AutoSizeGroup labels;
  final AutoSizeGroup values;

  const _MacroTile({
    required this.label,
    required this.intake,
    required this.goal,
    required this.color,
    required this.palette,
    required this.labels,
    required this.values,
  });

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final pct = (goal <= 0) ? 0.0 : (intake / goal).clamp(0.0, 1.0);
    return AppCard(
      borderRadius: Dimens.radiusM,
      padding: const EdgeInsets.fromLTRB(Dimens.spacing16, Dimens.spacing16, Dimens.spacing16, Dimens.spacing16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(width: 9, height: 9, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
              const SizedBox(width: 6),
              Flexible(
                child: AutoSizeText(
                  label,
                  group: labels,
                  maxLines: 1,
                  minFontSize: 6,
                  stepGranularity: 0.5,
                  style: textTheme.labelMedium,
                ),
              ),
            ],
          ),
          const SizedBox(height: Dimens.spacing12),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: pct,
              minHeight: 8,
              backgroundColor: palette.surfaceMuted,
              valueColor: AlwaysStoppedAnimation(color),
            ),
          ),
          const SizedBox(height: Dimens.spacing12),
          AutoSizeText(
            '${intake.round()}/${goal.round()} g',
            group: values,
            maxLines: 1,
            minFontSize: 6,
            stepGranularity: 0.5,
            style: textTheme.bodySmall?.copyWith(color: palette.textStrong, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}
