import 'package:auto_size_text/auto_size_text.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:opennutritracker/core/presentation/widgets/page_title.dart';
import 'package:opennutritracker/features/steps/presentation/steps_dialog.dart';
import 'package:opennutritracker/core/domain/usecase/daily_steps_usecase.dart';
import 'package:intl/intl.dart';
import 'package:flutter/services.dart';
import 'package:opennutritracker/core/domain/usecase/add_tracked_day_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_macro_goal_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_tracked_day_usecase.dart';
import 'package:opennutritracker/core/utils/calc/unit_calc.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/core/utils/reload_diary_and_trends.dart';
import 'package:opennutritracker/core/utils/tracked_day_lock.dart';
import 'package:opennutritracker/core/domain/entity/body_weight_unit_entity.dart';
import 'package:opennutritracker/core/domain/entity/tracked_day_entity.dart';
import 'package:opennutritracker/core/domain/entity/weight_log_entity.dart';
import 'package:opennutritracker/core/presentation/widgets/app_card.dart';
import 'package:opennutritracker/core/presentation/widgets/chart_tooltip.dart';
import 'package:opennutritracker/core/styles/app_palette.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/core/utils/energy_display.dart';
import 'package:opennutritracker/features/gym/domain/gym_models.dart';
import 'package:opennutritracker/features/profile/presentation/utils/profile_display_format.dart';
import 'package:opennutritracker/features/trends/presentation/trends_calc.dart';
import 'package:opennutritracker/core/utils/water_display.dart';
import 'package:opennutritracker/generated/l10n.dart';

/// One week, day by day: what was eaten against each day's goal, the macros,
/// water, weight and workouts.
class WeekDetailScreen extends StatefulWidget {
  /// What the period is: "Last 7 Days", "This Week", or its dates.
  final String title;

  /// The first day shown; a Monday for a week.
  final DateTime monday;

  /// The last day counted: Sunday, or the last finished day of this week.
  final DateTime end;
  final List<TrackedDayEntity> days;
  final List<WeightLogEntity> weights;
  final Map<DateTime, int> waterByDay;
  final bool trackWater;
  final Map<DateTime, int> stepsByDay;
  final bool trackSteps;
  final BodyWeightUnit bodyWeightUnit;
  final List<WorkoutSession> workouts;

  const WeekDetailScreen({
    super.key,
    this.title = 'Week',
    required this.monday,
    required this.end,
    required this.days,
    required this.weights,
    required this.waterByDay,
    required this.trackWater,
    this.stepsByDay = const {},
    this.trackSteps = false,
    required this.bodyWeightUnit,
    required this.workouts,
  });

  static DateTime _date(DateTime d) => DateTime(d.year, d.month, d.day);

  @override
  State<WeekDetailScreen> createState() => _WeekDetailScreenState();
}

class _WeekDetailScreenState extends State<WeekDetailScreen> {
  /// The days as last read, so a changed goal shows at once.
  late List<TrackedDayEntity> days = widget.days;

  DateTime get monday => widget.monday;
  DateTime get end => widget.end;
  List<WeightLogEntity> get weights => widget.weights;
  Map<DateTime, int> get waterByDay => widget.waterByDay;
  bool get trackWater => widget.trackWater;
  bool get trackSteps => widget.trackSteps;

  /// Steps as last set here, so an edit shows at once.
  late Map<DateTime, int> stepsByDay = widget.stepsByDay;

  Future<void> _editSteps(DateTime date) async {
    final result = await showStepsDialog(
      context,
      title: S.of(context).stepsDialogDayTitle(
        DateFormat.MMMEd(Localizations.localeOf(context).toString())
            .format(date),
      ),
      initial: stepsByDay[date],
      identifier: 'week-steps-dialog',
    );
    if (result == null || !locator.isRegistered<DailyStepsUsecase>()) return;
    await locator<DailyStepsUsecase>().setSteps(date, result.steps);
    if (!mounted) return;
    setState(() {
      stepsByDay = {...stepsByDay};
      if (result.steps == null) {
        stepsByDay.remove(date);
      } else {
        stepsByDay[date] = result.steps!;
      }
    });
  }
  BodyWeightUnit get bodyWeightUnit => widget.bodyWeightUnit;
  List<WorkoutSession> get workouts => widget.workouts;

  static DateTime _date(DateTime d) => WeekDetailScreen._date(d);

  /// Sets the goal of [day], as it was for that day: the calorie goal, and
  /// carbs, fat and protein from the split in Settings. The Diary and Trends
  /// read it again.
  Future<void> _editGoal(TrackedDayEntity day) async {
    final unit = EnergyDisplay.unitLabelStatic(context);
    final usesKj = unit == S.of(context).kjLabel;
    final shown =
        (usesKj ? UnitCalc.kcalToKj(day.calorieGoal) : day.calorieGoal).round();
    final controller = TextEditingController(text: '$shown');
    final locale = Localizations.localeOf(context).toString();
    final typed = await showDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(
          'Goal for ${DateFormat.MMMEd(locale).format(day.day)}',
          maxLines: 2,
        ),
        content: Semantics(
          identifier: 'week-goal-input',
          child: TextField(
            controller: controller,
            autofocus: true,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: InputDecoration(suffixText: unit),
            onSubmitted: (v) => Navigator.of(context).pop(int.tryParse(v)),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(S.of(context).dialogCancelLabel),
          ),
          Semantics(
            identifier: 'week-goal-save',
            child: FilledButton(
              onPressed: () =>
                  Navigator.of(context).pop(int.tryParse(controller.text)),
              child: Text(S.of(context).dialogOKLabel),
            ),
          ),
        ],
      ),
    );
    if (typed == null || typed <= 0 || typed == shown) return;
    final kcal =
        (usesKj ? UnitCalc.kjToKcal(typed.toDouble()) : typed.toDouble())
            .roundToDouble();
    final date = _date(day.day);
    await withTrackedDayLockOnProfile(() async {
      final rows = locator<AddTrackedDayUsecase>();
      final macros = locator<GetMacroGoalUsecase>();
      if (!await rows.hasTrackedDay(date)) return;
      await rows.updateDayCalorieGoal(date, kcal);
      await rows.updateDayMacroGoals(
        date,
        carbsGoal: await macros.getCarbsGoal(kcal),
        fatGoal: await macros.getFatsGoal(kcal),
        proteinGoal: await macros.getProteinsGoal(kcal),
      );
    });
    final updated = await locator<GetTrackedDayUsecase>().getTrackedDay(date);
    if (!mounted) return;
    if (updated != null) {
      setState(
        () => days = [for (final d in days) _date(d.day) == date ? updated : d],
      );
    }
    reloadDiaryAndTrends();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final palette = isDark ? AppPalette.dark : AppPalette.light;
    final locale = Localizations.localeOf(context).toString();
    final dayCount = end.difference(monday).inDays + 1;
    final dates = [
      for (var i = 0; i < dayCount; i++)
        DateTime(monday.year, monday.month, monday.day + i),
    ];
    final byDay = {for (final d in days) _date(d.day): d};
    final weightByDay = {for (final w in weights) _date(w.date): w.weightKg};
    final workoutsByDay = <DateTime, List<WorkoutSession>>{};
    for (final w in workouts) {
      (workoutsByDay[_date(w.startedAt)] ??= []).add(w);
    }
    final weekDays = [for (final d in dates) ?byDay[d]];
    final samples = [
      for (final d in weekDays)
        (
          day: d.day,
          kcal: d.caloriesTracked,
          goal: d.calorieGoal,
          carbs: d.carbsTracked ?? 0,
          fat: d.fatTracked ?? 0,
          protein: d.proteinTracked ?? 0,
        ),
    ];
    final stats = periodStats(monday, samples);
    final weighed = [
      for (final d in dates)
        if (weightByDay[d] != null) weightByDay[d]!,
    ];
    final water = [
      for (final d in dates)
        if ((waterByDay[d] ?? 0) > 0) waterByDay[d]!,
    ];
    final steps = [
      for (final d in dates)
        if ((stepsByDay[d] ?? 0) > 0) stepsByDay[d]!,
    ];
    final workoutCount = dates.fold(
      0,
      (n, d) => n + (workoutsByDay[d]?.length ?? 0),
    );

    String energy(double kcal) =>
        '${NumberFormat.decimalPattern(locale).format(EnergyDisplay.convert(context, kcal).round())} '
        '${EnergyDisplay.unitLabel(context)}';
    String signed(double kcal, {bool shown = false}) {
      final v = (shown ? kcal : EnergyDisplay.convert(context, kcal)).round();
      if (v == 0) return '±0 ${EnergyDisplay.unitLabel(context)}';
      return '${v > 0 ? '+' : '−'}${NumberFormat.decimalPattern(locale).format(v.abs())} '
          '${EnergyDisplay.unitLabel(context)}';
    }

    // The difference of the two numbers as shown, so 2,299 against 2,300
    // reads −1 rather than a rounded −0.6.
    String between(double kcal, double goal) => signed(
      EnergyDisplay.convert(context, kcal).roundToDouble() -
          EnergyDisplay.convert(context, goal).roundToDouble(),
      shown: true,
    );

    String weight(double kg) => formatBodyWeight(
      kg,
      bodyWeightUnit,
      kgLabel: S.of(context).kgLabel,
      lbLabel: S.of(context).lbsLabel,
      stLabel: S.of(context).stLabel,
    );

    final text = Theme.of(context).textTheme;
    final note = text.bodySmall?.copyWith(color: palette.textMuted);
    final value = text.bodyMedium?.copyWith(
      color: palette.textStrong,
      fontWeight: FontWeight.w700,
    );
    final range = end.isAtSameMomentAs(monday)
        ? DateFormat.MMMd(locale).format(monday)
        : '${DateFormat.MMMd(locale).format(monday)} – '
              '${DateFormat.MMMd(locale).format(end)}';

    final totals = <(String, String)>[
      if (stats != null) ...[
        (S.of(context).trendsAvgPerLoggedDayLabel, energy(stats.avgKcal)),
        (S.of(context).trendsVsGoalLabel, signed(stats.avgDiff)),
        (S.of(context).trendsDaysLoggedLabel, '${stats.loggedDays}/$dayCount'),
        // As Summary shows it.
        (
          S.of(context).trendsOnTargetLabel,
          '${(stats.onTarget * 100 / stats.loggedDays).round()}%',
        ),
        (
          'Avg Protein',
          '${(samples.where(isLoggedDay).fold(0.0, (s, x) => s + x.protein) / stats.loggedDays).round()} g',
        ),
      ],
      if (weighed.isNotEmpty) ...[
        (
          'Avg Weight',
          weight(weighed.reduce((a, b) => a + b) / weighed.length),
        ),
        if (weighed.length > 1)
          (
            'Weight Change',
            '${weighed.last - weighed.first > 0 ? '+' : ''}'
                '${((weighed.last - weighed.first) * (bodyWeightUnit == BodyWeightUnit.kg ? 1 : 2.20462)).toStringAsFixed(2)} '
                '${bodyWeightUnit == BodyWeightUnit.kg ? S.of(context).kgLabel : S.of(context).lbsLabel}',
          ),
      ],
      if (trackWater && water.isNotEmpty)
        (
          'Avg Water',
          WaterDisplay.formatWithUnit(
            context,
            water.reduce((a, b) => a + b) / water.length,
          ),
        ),
      if (trackSteps && steps.isNotEmpty)
        (
          'Avg Steps',
          formatSteps(context, steps.reduce((a, b) => a + b) / steps.length),
        ),
      ('Workouts', '$workoutCount'),
    ];

    return Scaffold(
      appBar: AppBar(
        title: PageTitle(widget.title),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          Dimens.spacing16,
          Dimens.spacing8,
          Dimens.spacing16,
          Dimens.spacing24,
        ),
        children: [
          AppCard(
            padding: const EdgeInsets.all(Dimens.spacing20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(widget.title, style: text.titleMedium),
                Text(range, style: note),
                Text('On target: within 10% of that day\'s goal.', style: note),
                const SizedBox(height: Dimens.spacing16),
                Wrap(
                  spacing: Dimens.spacing24,
                  runSpacing: Dimens.spacing16,
                  children: [
                    for (final (label, v) in totals)
                      SizedBox(
                        width: 140,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(v, style: text.titleLarge),
                            Text(label, style: note),
                          ],
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: Dimens.spacing16),
          _WeekCharts(
            dates: dates,
            byDay: byDay,
            weightByDay: weightByDay,
            bodyWeightUnit: bodyWeightUnit,
            palette: palette,
          ),
          const SizedBox(height: Dimens.spacing16),
          for (final date in dates.reversed) ...[
            _DayCard(
              date: date,
              day: byDay[date],
              weightKg: weightByDay[date],
              waterMl: trackWater ? waterByDay[date] : null,
              steps: stepsByDay[date],
              onEditSteps: trackSteps ? () => _editSteps(date) : null,
              workouts: workoutsByDay[date] ?? const [],
              onEditGoal: byDay[date] == null ? null : _editGoal,
              energy: energy,
              between: between,
              weight: weight,
              palette: palette,
              note: note,
              value: value,
            ),
            const SizedBox(height: Dimens.spacing12),
          ],
        ],
      ),
    );
  }
}

class _DayCard extends StatelessWidget {
  final DateTime date;
  final TrackedDayEntity? day;
  final double? weightKg;
  final int? waterMl;
  final int? steps;
  final VoidCallback? onEditSteps;
  final List<WorkoutSession> workouts;
  final Future<void> Function(TrackedDayEntity)? onEditGoal;
  final String Function(double) energy;
  final String Function(double kcal, double goal) between;
  final String Function(double) weight;
  final AppPalette palette;
  final TextStyle? note;
  final TextStyle? value;

  const _DayCard({
    required this.date,
    required this.day,
    required this.weightKg,
    required this.waterMl,
    this.steps,
    this.onEditSteps,
    required this.workouts,
    required this.onEditGoal,
    required this.energy,
    required this.between,
    required this.weight,
    required this.palette,
    required this.note,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    final locale = Localizations.localeOf(context).toString();
    final text = Theme.of(context).textTheme;
    final d = day;
    final sample = d == null
        ? null
        : (
            day: d.day,
            kcal: d.caloriesTracked,
            goal: d.calorieGoal,
            carbs: d.carbsTracked ?? 0,
            fat: d.fatTracked ?? 0,
            protein: d.proteinTracked ?? 0,
          );
    final verdict = sample == null ? null : verdictOf(sample);
    final (verdictText, verdictColor) = switch (verdict) {
      DayVerdict.onTarget => ('On Target', palette.proteinColor),
      DayVerdict.under => ('Under', palette.carbsColor),
      DayVerdict.over => ('Over', palette.fatColor),
      null => ('Not Logged', palette.textMuted),
    };
    // One line each and one size for all, so the values read as a column.
    final values = AutoSizeGroup();
    Widget shown(String v, {int maxLines = 1}) => AutoSizeText(
      v,
      group: values,
      style: value,
      maxLines: maxLines,
      minFontSize: 9,
      overflow: TextOverflow.ellipsis,
    );
    Widget line(String label, String v, {int maxLines = 1}) => Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        children: [
          Expanded(child: Text(label, style: text.bodyMedium)),
          Flexible(
            child: shown(v, maxLines: maxLines),
          ),
        ],
      ),
    );
    final logged = sample != null && isLoggedDay(sample);
    return Semantics(
      identifier: 'week-day-${date.weekday}',
      container: true,
      child: AppCard(
        padding: const EdgeInsets.all(Dimens.spacing16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    DateFormat.MMMEd(locale).format(date),
                    style: text.titleMedium,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: Dimens.spacing8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: verdictColor.withValues(alpha: 0.16),
                    borderRadius: Dimens.borderRadiusS,
                  ),
                  child: Text(
                    verdictText,
                    style: text.labelMedium?.copyWith(color: verdictColor),
                  ),
                ),
              ],
            ),
            if (logged) ...[
              line(
                S.of(context).trendsCaloriesLabel,
                d!.calorieGoal > 0
                    ? '${energy(d.caloriesTracked)} · '
                          // The unit stays with its number on a second line.
                          '${between(d.caloriesTracked, d.calorieGoal).replaceAll(' ', '\u00a0')}'
                    : energy(d.caloriesTracked),
                maxLines: 2,
              ),
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Row(
                  children: [
                    Expanded(child: Text('Goal', style: text.bodyMedium)),
                    // In the same column as the other values, the pencil
                    // after it.
                    Flexible(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: shown(energy(d.calorieGoal)),
                          ),
                          if (onEditGoal != null)
                            Semantics(
                              identifier: 'week-goal-edit-${date.weekday}',
                              child: IconButton(
                                tooltip: 'Edit Goal',
                                visualDensity: VisualDensity.compact,
                                icon: Icon(
                                  Icons.edit_rounded,
                                  size: 18,
                                  color: palette.textMuted,
                                ),
                                onPressed: () => onEditGoal!(d),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              line(
                '${S.of(context).carbsLabel} · ${S.of(context).fatLabel} · '
                    '${S.of(context).proteinLabel}',
                '${(d.carbsTracked ?? 0).round()} · '
                    '${(d.fatTracked ?? 0).round()} · '
                    '${(d.proteinTracked ?? 0).round()} g',
              ),
            ],
            if (waterMl != null && waterMl! > 0)
              line(
                S.of(context).trendsWaterLabel,
                WaterDisplay.formatWithUnit(context, waterMl!),
              ),
            if (onEditSteps != null)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        S.of(context).stepsTitle,
                        style: text.bodyMedium,
                      ),
                    ),
                    // Like Goal: in the values' column, the pencil after it.
                    Flexible(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: shown(
                              steps == null
                                  ? '—'
                                  : formatSteps(context, steps!),
                            ),
                          ),
                          Semantics(
                            identifier: 'week-steps-edit-${date.weekday}',
                            child: IconButton(
                              tooltip: 'Edit Steps',
                              visualDensity: VisualDensity.compact,
                              icon: Icon(
                                Icons.edit_rounded,
                                size: 18,
                                color: palette.textMuted,
                              ),
                              onPressed: onEditSteps,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            if (weightKg != null)
              line(S.of(context).weightHistoryWeightLabel, weight(weightKg!)),
            for (final w in workouts)
              line(
                'Workout',
                '${w.name} · ${w.duration.inMinutes} min',
                maxLines: 2,
              ),
            if (!logged &&
                (waterMl ?? 0) == 0 &&
                onEditSteps == null &&
                weightKg == null &&
                workouts.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text('Nothing logged.', style: note),
              ),
          ],
        ),
      ),
    );
  }
}

/// The week as charts: calories against each day's goal, the macros, and the
/// weight logged.
class _WeekCharts extends StatelessWidget {
  final List<DateTime> dates;
  final Map<DateTime, TrackedDayEntity> byDay;
  final Map<DateTime, double> weightByDay;
  final BodyWeightUnit bodyWeightUnit;
  final AppPalette palette;

  const _WeekCharts({
    required this.dates,
    required this.byDay,
    required this.weightByDay,
    required this.bodyWeightUnit,
    required this.palette,
  });

  static const _height = 150.0;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final locale = Localizations.localeOf(context).toString();
    final accent = Theme.of(context).colorScheme.primary;
    final number = NumberFormat.decimalPattern(locale);
    final unit = EnergyDisplay.unitLabel(context);
    String dayName(int i) => DateFormat.E(locale).format(dates[i]);
    // What one day has of the narrowest chart, the one with a scale, less a
    // gap: every day name keeps clear of the next.
    final dayWidth =
        (MediaQuery.sizeOf(context).width - 120) / dates.length - 4;

    FlTitlesData titles() => FlTitlesData(
      topTitles: const AxisTitles(),
      rightTitles: const AxisTitles(),
      leftTitles: const AxisTitles(),
      bottomTitles: AxisTitles(
        sideTitles: SideTitles(
          showTitles: true,
          reservedSize: 24,
          interval: 1,
          getTitlesWidget: (v, _) => Padding(
            padding: const EdgeInsets.only(top: 6),
            child: SizedBox(
              width: dayWidth,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  v == v.roundToDouble() && v >= 0 && v < dates.length
                      ? dayName(v.round())
                      : '',
                  style: text.labelSmall,
                ),
              ),
            ),
          ),
        ),
      ),
    );

    Widget card(String title, Widget legend, Widget chart) => Padding(
      padding: const EdgeInsets.only(bottom: Dimens.spacing16),
      child: AppCard(
        padding: const EdgeInsets.all(Dimens.spacing20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: text.titleMedium),
            const SizedBox(height: Dimens.spacing4),
            legend,
            const SizedBox(height: Dimens.spacing16),
            SizedBox(height: _height, child: chart),
          ],
        ),
      ),
    );

    Widget legend(List<(String, Color)> items) => Wrap(
      spacing: Dimens.spacing12,
      children: [
        for (final (label, color) in items)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
              const SizedBox(width: 4),
              Text(
                label,
                style: text.bodySmall?.copyWith(color: palette.textMuted),
              ),
            ],
          ),
      ],
    );

    final days = [for (final d in dates) byDay[d]];
    double kcal(TrackedDayEntity? d) =>
        EnergyDisplay.convert(context, d?.caloriesTracked ?? 0);
    double goal(TrackedDayEntity? d) =>
        EnergyDisplay.convert(context, d?.calorieGoal ?? 0);

    final calories = BarChart(
      BarChartData(
        gridData: const FlGridData(show: false),
        borderData: FlBorderData(show: false),
        titlesData: titles(),
        barTouchData: BarTouchData(
          touchTooltipData: ChartTooltip.barData(
            context,
            (group, _, rod, rodIndex) => ChartTooltip.bar(
              context,
              '${number.format(rod.toY.round())} $unit',
              note:
                  '${rodIndex == 0 ? S.of(context).trendsCaloriesLabel : 'Goal'}'
                  '\n${DateFormat.MMMEd(locale).format(dates[group.x])}',
            ),
          ),
        ),
        barGroups: [
          for (var i = 0; i < days.length; i++)
            BarChartGroupData(
              x: i,
              barsSpace: 3,
              barRods: [
                BarChartRodData(
                  toY: kcal(days[i]),
                  color: accent,
                  width: 10,
                  borderRadius: BorderRadius.circular(3),
                ),
                BarChartRodData(
                  toY: goal(days[i]),
                  color: palette.textMuted.withValues(alpha: 0.35),
                  width: 10,
                  borderRadius: BorderRadius.circular(3),
                ),
              ],
            ),
        ],
      ),
    );

    final macroColors = [
      (S.of(context).carbsLabel, palette.carbsColor),
      (S.of(context).fatLabel, palette.fatColor),
      (S.of(context).proteinLabel, palette.proteinColor),
    ];
    double grams(TrackedDayEntity? d, int k) => switch (k) {
      0 => d?.carbsTracked ?? 0,
      1 => d?.fatTracked ?? 0,
      _ => d?.proteinTracked ?? 0,
    };
    final macros = BarChart(
      BarChartData(
        gridData: const FlGridData(show: false),
        borderData: FlBorderData(show: false),
        titlesData: titles(),
        barTouchData: BarTouchData(
          touchTooltipData: ChartTooltip.barData(
            context,
            (group, _, rod, rodIndex) => ChartTooltip.bar(
              context,
              '${rod.toY.round()} g',
              note:
                  '${macroColors[rodIndex].$1}'
                  '\n${DateFormat.MMMEd(locale).format(dates[group.x])}',
            ),
          ),
        ),
        barGroups: [
          for (var i = 0; i < days.length; i++)
            BarChartGroupData(
              x: i,
              barsSpace: 2,
              barRods: [
                for (var k = 0; k < 3; k++)
                  BarChartRodData(
                    toY: grams(days[i], k),
                    color: macroColors[k].$2,
                    width: 7,
                    borderRadius: BorderRadius.circular(2),
                  ),
              ],
            ),
        ],
      ),
    );

    double shown(double kg) => switch (bodyWeightUnit) {
      BodyWeightUnit.kg => kg,
      _ => kg * 2.20462,
    };
    final weightUnit = bodyWeightUnit == BodyWeightUnit.kg
        ? S.of(context).kgLabel
        : S.of(context).lbsLabel;
    final weightSpots = [
      for (var i = 0; i < dates.length; i++)
        if (weightByDay[dates[i]] != null)
          FlSpot(i.toDouble(), shown(weightByDay[dates[i]]!)),
    ];
    Widget weight;
    if (weightSpots.isEmpty) {
      weight = Center(
        child: Text(
          'No weight logged this week.',
          style: text.bodyMedium?.copyWith(color: palette.textMuted),
        ),
      );
    } else {
      final ys = [for (final s in weightSpots) s.y];
      final low = ys.reduce((a, b) => a < b ? a : b);
      final high = ys.reduce((a, b) => a > b ? a : b);
      final pad = ((high - low) * 0.3).clamp(0.3, 5.0);
      weight = LineChart(
        LineChartData(
          // Half a day either side, so the first and last day's names fit.
          minX: -0.5,
          maxX: dates.length - 0.5,
          minY: low - pad,
          maxY: high + pad,
          gridData: const FlGridData(show: false),
          borderData: FlBorderData(show: false),
          titlesData: titles().copyWith(
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 40,
                getTitlesWidget: (v, meta) => v == meta.min || v == meta.max
                    ? const SizedBox.shrink()
                    : Text(v.toStringAsFixed(1), style: text.labelSmall),
              ),
            ),
          ),
          lineTouchData: LineTouchData(
            touchTooltipData: ChartTooltip.lineData(
              context,
              (spots) => [
                for (final s in spots)
                  ChartTooltip.line(
                    context,
                    '${s.y.toStringAsFixed(2).replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '')} $weightUnit',
                    note: DateFormat.MMMEd(locale).format(dates[s.x.round()]),
                  ),
              ],
            ),
          ),
          lineBarsData: [
            LineChartBarData(
              spots: weightSpots,
              color: accent,
              barWidth: 2.5,
              dotData: const FlDotData(show: true),
            ),
          ],
        ),
      );
    }

    return Column(
      children: [
        card(
          S.of(context).trendsCaloriesLabel,
          legend([
            (S.of(context).trendsCaloriesLabel, accent),
            ('Goal', palette.textMuted.withValues(alpha: 0.35)),
          ]),
          calories,
        ),
        card('Macros', legend(macroColors), macros),
        card(
          S.of(context).weightHistoryWeightLabel,
          const SizedBox.shrink(),
          weight,
        ),
      ],
    );
  }
}
