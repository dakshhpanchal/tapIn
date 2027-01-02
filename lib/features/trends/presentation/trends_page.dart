import 'dart:async';

import 'package:opennutritracker/features/diary/presentation/bloc/diary_bloc.dart';
import 'package:opennutritracker/features/gym/presentation/gym_cubit.dart';
import 'package:opennutritracker/features/trends/presentation/week_detail_screen.dart';
import 'package:opennutritracker/core/presentation/widgets/chart_tooltip.dart';
import 'package:opennutritracker/core/presentation/widgets/tab_shown.dart';
import 'package:opennutritracker/features/trends/presentation/maintenance_card.dart';
import 'package:opennutritracker/features/trends/presentation/weekly_checkin.dart';
import 'package:opennutritracker/features/profile/presentation/utils/profile_display_format.dart';
import 'package:opennutritracker/features/trends/presentation/trends_range_prefs.dart';
import 'package:auto_size_text/auto_size_text.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'package:opennutritracker/core/domain/entity/body_weight_unit_entity.dart';
import 'package:opennutritracker/core/domain/entity/tracked_day_entity.dart';
import 'package:opennutritracker/core/domain/entity/weight_log_entity.dart';
import 'package:opennutritracker/core/domain/usecase/add_weight_log_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_user_usecase.dart';
import 'package:opennutritracker/core/presentation/widgets/app_card.dart';
import 'package:opennutritracker/core/styles/app_palette.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/core/utils/narrow.dart';
import 'package:opennutritracker/core/utils/energy_display.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/profile/presentation/bloc/profile_bloc.dart';
import 'package:opennutritracker/features/profile/presentation/widgets/set_weight_dialog.dart';
import 'package:opennutritracker/features/profile/presentation/widgets/weight_trend_chart.dart';
import 'package:opennutritracker/features/trends/presentation/bloc/trends_bloc.dart';
import 'package:opennutritracker/features/trends/presentation/trends_calc.dart';
import 'package:opennutritracker/features/steps/presentation/steps_dialog.dart';
import 'package:opennutritracker/generated/l10n.dart';
import 'package:opennutritracker/core/utils/water_display.dart';

class TrendsPage extends StatefulWidget {
  const TrendsPage({super.key});

  @override
  State<TrendsPage> createState() => _TrendsPageState();
}

class _TrendsPageState extends State<TrendsPage> {
  // The bloc is a GetIt singleton, so provide it by value rather than letting
  // BlocProvider close it on dispose. Settings holds the same instance and
  // pokes it with LoadTrendsEvent when the body-weight unit changes.
  final TrendsBloc _trendsBloc = locator<TrendsBloc>();

  StreamSubscription<DiaryState>? _diary;

  @override
  void initState() {
    super.initState();
    _trendsBloc.add(LoadTrendsEvent(rangeDays: TrendsRangePrefs.read()));
    // Whatever changes the diary (a meal edited, deleted, added, scanned)
    // ends by reloading it; Trends follows, rather than each of those having
    // to remember Trends too.
    if (locator.isRegistered<DiaryBloc>()) {
      _diary = locator<DiaryBloc>().stream.listen((state) {
        if (state is DiaryLoadedState) {
          _trendsBloc.add(const RefreshTrendsEvent());
        }
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _trendsBloc.setShown(TabShown.of(context));
  }

  @override
  void dispose() {
    _diary?.cancel();
    _trendsBloc.setShown(true);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocProvider<TrendsBloc>.value(
      value: _trendsBloc,
      child: const _TrendsView(),
    );
  }
}

class _TrendsView extends StatelessWidget {
  const _TrendsView();

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final palette = isDark ? AppPalette.dark : AppPalette.light;
    return BlocBuilder<TrendsBloc, TrendsState>(
      builder: (context, state) {
        if (state is! TrendsLoaded) {
          return const Center(child: CircularProgressIndicator());
        }
        // Read here: the charts also use them from a touch.
        final flOz = WaterDisplay.usesFluidOunces(context);
        final waterUnit = WaterDisplay.unitLabel(context);
        return ListView(
          padding: const EdgeInsets.fromLTRB(
              Dimens.spacing16, Dimens.spacing8, Dimens.spacing16, 96),
          children: [
            if (!state.summaryDays.followedBy(state.days).any(
              (d) => d.caloriesTracked > 0,
            )) ...[
              _FirstDayNote(palette: palette),
              const SizedBox(height: Dimens.spacing16),
            ],
            // The streak runs over everything logged, not the range below.
            _StreakCard(
              days: state.summaryDays.isEmpty ? state.days : state.summaryDays,
              priorWeek: state.priorWeek,
              rangeDays: state.summaryDays.isEmpty ? state.windowDays : 3650,
              palette: palette,
            ),
            const SizedBox(height: Dimens.spacing16),
            _SummaryCard(
              days: state.summaryDays.isEmpty ? state.days : state.summaryDays,
              userWeightKg: state.userWeightKg,
              rangeDays: state.windowDays,
              palette: palette,
              weights: state.weight,
              waterByDay: state.waterByDay,
              trackWater: state.trackWater,
              stepsByDay: state.stepsByDay,
              trackSteps: state.trackSteps,
              bodyWeightUnit: state.bodyWeightUnit,
            ),
            const SizedBox(height: Dimens.spacing16),
            // Always over everything logged, like Summary.
            _CheckinCard(
              days: state.summaryDays.isEmpty ? state.days : state.summaryDays,
              weights: state.weight,
              stepsByDay: state.stepsByDay,
              trackSteps: state.trackSteps,
              waterByDay: state.waterByDay,
              trackWater: state.trackWater,
              bodyWeightUnit: state.bodyWeightUnit,
              palette: palette,
            ),
            const SizedBox(height: Dimens.spacing16),
            // The range below Summary: Summary has its own periods, and the
            // cards from here on follow this.
            _RangeSelector(rangeDays: state.rangeDays),
            const SizedBox(height: Dimens.spacing16),
            _CaloriesTrendCard(
                days: state.days, rangeDays: state.windowDays, palette: palette),
            const SizedBox(height: Dimens.spacing16),
            _PeriodAveragesCard(
              days: state.days,
              rangeDays: state.windowDays,
              palette: palette,
            ),
            const SizedBox(height: Dimens.spacing16),
            _MacrosTrendCard(
              days: state.days,
              rangeDays: state.windowDays,
              palette: palette,
              weightKg: trendWeights(state.weight).lastOrNull?.kg,
              perPound: state.bodyWeightUnit == BodyWeightUnit.lb,
            ),
            const SizedBox(height: Dimens.spacing16),
            if (state.trackWater) ...[
              _DailyAmountCard(
                identifier: 'trends-water',
                title: S.of(context).trendsWaterLabel,
                byDay: state.waterByDay,
                goal: state.waterGoalMl,
                rangeDays: state.windowDays,
                palette: palette,
                color: palette.proteinColor,
                header: (avg, goal) =>
                    '${WaterDisplay.formatValue(context, avg)} / '
                    '${WaterDisplay.formatWithUnit(context, goal)}',
                value: (n) =>
                    '${formatSteps(context, WaterDisplay.fromMl(n, fluidOunces: flOz))} '
                    '$waterUnit',
              ),
              const SizedBox(height: Dimens.spacing16),
            ],
            if (state.trackSteps) ...[
              _DailyAmountCard(
                identifier: 'trends-steps',
                title: S.of(context).stepsTitle,
                byDay: state.stepsByDay,
                goal: state.stepGoal,
                rangeDays: state.windowDays,
                palette: palette,
                color: palette.carbsColor,
                header: (avg, goal) => S.of(context).stepsChipLabel(
                  formatSteps(context, avg),
                  formatSteps(context, goal),
                ),
                value: (n) => S.of(context).stepsChipLabel(
                  formatSteps(context, n),
                  formatSteps(context, state.stepGoal),
                ),
              ),
              const SizedBox(height: Dimens.spacing16),
            ],
            _WeightCard(
              entries: state.weight,
              bodyWeightUnit: state.bodyWeightUnit,
              targetWeightKg: state.targetWeightKg,
              rangeDays: state.windowDays,
              palette: palette,
            ),
            const SizedBox(height: Dimens.spacing16),
            MaintenanceCard(
              days: state.summaryDays.isEmpty ? state.days : state.summaryDays,
              weights: state.weight,
            ),
          ],
        );
      },
    );
  }
}

/// Says why every number below is still zero: today only counts tomorrow.
class _FirstDayNote extends StatelessWidget {
  final AppPalette palette;
  const _FirstDayNote({required this.palette});

  @override
  Widget build(BuildContext context) => AppCard(
    padding: const EdgeInsets.all(Dimens.spacing16),
    child: Row(
      children: [
        Icon(Icons.info_outline_rounded, size: 20, color: palette.textMuted),
        const SizedBox(width: Dimens.spacing12),
        Expanded(
          child: Text(
            S.of(context).trendsFirstDayNote,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ),
      ],
    ),
  );
}

class _RangeSelector extends StatelessWidget {
  final int rangeDays;
  const _RangeSelector({required this.rangeDays});

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Semantics(
        identifier: 'trends-range-selector',
        child: SegmentedButton<int>(
          showSelectedIcon: false,
          segments: [
            const ButtonSegment(value: 7, label: Text('7d', textAlign: TextAlign.center)),
            const ButtonSegment(value: 30, label: Text('30d', textAlign: TextAlign.center)),
            const ButtonSegment(value: 90, label: Text('90d', textAlign: TextAlign.center)),
            const ButtonSegment(value: 365, label: Text('1y', textAlign: TextAlign.center)),
            // 0 is the "All" sentinel; the bloc resolves it to the full span.
            ButtonSegment(value: 0, label: Text(S.of(context).allItemsLabel, textAlign: TextAlign.center)),
          ],
          selected: {rangeDays},
          onSelectionChanged: (s) {
            TrendsRangePrefs.save(s.first);
            context.read<TrendsBloc>().add(LoadTrendsEvent(rangeDays: s.first));
          },
        ),
      ),
    );
  }
}

class _StreakCard extends StatelessWidget {
  final List<TrackedDayEntity> days;
  final List<TrackedDayEntity> priorWeek;
  final int rangeDays;
  final AppPalette palette;
  const _StreakCard({
    required this.days,
    required this.priorWeek,
    required this.rangeDays,
    required this.palette,
  });

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    final text = Theme.of(context).textTheme;
    final today = trendsEndDay(); // the last completed day
    final windowStart =
        DateTime(today.year, today.month, today.day - (rangeDays - 1));
    final weekEnd = today;
    // By date: a clock change makes a day 23 or 25 hours.
    final weekStart = DateTime(weekEnd.year, weekEnd.month, weekEnd.day - 6);

    // The same rule as On Target: within 10% of that day's own goal.
    bool onTrack(TrackedDayEntity d) =>
        verdictOf(_sampleOf(d)) == DayVerdict.onTarget;

    final onTrackDays = <DateTime>{
      for (final d in days)
        if (onTrack(d)) DateTime(d.day.year, d.day.month, d.day.day),
    };
    final stats = streakStats(onTrackDays, windowStart, today);

    // Week-over-week on-track delta (this week vs the prior week).
    // Suppress the chip when the prior week is empty — a new user with
    // no baseline would otherwise see a large green delta against 0.
    final priorOnTrack = priorWeek.where(onTrack).toList();
    final thisWeek = onTrackDays
        .where((day) =>
            !day.isBefore(weekStart) && !day.isAfter(weekEnd))
        .length;
    final delta = priorOnTrack.isNotEmpty
        ? thisWeek - priorOnTrack.length
        : 0;

    return AppCard(
      padding: const EdgeInsets.all(Dimens.spacing20),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(Dimens.spacing12),
            decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.16), shape: BoxShape.circle),
            child: Icon(Icons.local_fire_department_rounded,
                color: accent, size: 28),
          ),
          const SizedBox(width: Dimens.spacing16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${stats.current}', style: text.headlineSmall),
                Text(S.of(context).trendsDayStreakLabel,
                    style: text.bodyMedium?.copyWith(color: palette.textMuted)),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (delta != 0) ...[
                _WeekDeltaChip(delta: delta, palette: palette),
                const SizedBox(height: 6),
              ],
              Text(
                '${S.of(context).trendsBestStreakLabel} ${stats.longest}',
                style: text.bodySmall?.copyWith(color: palette.textMuted),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Week-over-week change in on-track days, shown as a coloured arrow + number
/// (locale-neutral — no wording needed).
class _WeekDeltaChip extends StatelessWidget {
  final int delta;
  final AppPalette palette;
  const _WeekDeltaChip({required this.delta, required this.palette});

  @override
  Widget build(BuildContext context) {
    final up = delta > 0;
    final color = up ? palette.proteinColor : palette.fatColor;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: Dimens.spacing12, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: Dimens.borderRadiusS,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(up ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded, color: color, size: 16),
          const SizedBox(width: 2),
          Text('${delta.abs()}',
              style: Theme.of(context).textTheme.labelMedium?.copyWith(color: color)),
        ],
      ),
    );
  }
}

class _CaloriesTrendCard extends StatelessWidget {
  final List<TrackedDayEntity> days;
  final int rangeDays;
  final AppPalette palette;
  const _CaloriesTrendCard({required this.days, required this.rangeDays, required this.palette});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final accent = Theme.of(context).colorScheme.primary;
    final today = trendsEndDay(); // the last completed day
    final byDay = {for (final d in days) DateTime(d.day.year, d.day.month, d.day.day): d};
    // Full per-day series across the window; missing days contribute 0 tracked.
    // Values are converted to the user's energy unit up front (#1362), so the
    // plotted line, the goal reference and the tooltip all read in kcal or kJ.
    final spots = <FlSpot>[];
    // The goal each day had, carried over a day with none, drawn as steps.
    final goalSpots = <FlSpot>[];
    double? goal;
    for (int i = 0; i < rangeDays; i++) {
      final day = DateTime(today.year, today.month, today.day - (rangeDays - 1 - i));
      final d = byDay[day];
      final tracked = d?.caloriesTracked ?? 0;
      // The line starts at the first day logged, not at zero before it.
      if (tracked > 0 || spots.isNotEmpty) {
        spots.add(FlSpot(i.toDouble(), EnergyDisplay.convert(context, tracked)));
      }
      if (d != null && d.calorieGoal > 0) {
        goal = EnergyDisplay.convert(context, d.calorieGoal);
      }
      if (goal != null) goalSpots.add(FlSpot(i.toDouble(), goal));
    }
    final stats = periodStats(today, _samplesOf(days));
    final maxGoal = goalSpots.fold<double>(0, (m, s) => s.y > m ? s.y : m);
    // Average over days that were actually logged, so empty days don't drag
    // the number down. The dashed line on the chart is the average goal.
    final loggedKcal = [for (final s in spots) if (s.y > 0) s.y];
    final avgKcal = loggedKcal.isEmpty
        ? 0.0
        : loggedKcal.reduce((a, b) => a + b) / loggedKcal.length;
    final maxTracked = spots.fold<double>(0, (m, s) => s.y > m ? s.y : m);
    final maxY = [maxTracked, maxGoal].reduce((a, b) => a > b ? a : b) * 1.15 + 1;

    return AppCard(
      padding: const EdgeInsets.all(Dimens.spacing20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: AutoSizeText(S.of(context).trendsCaloriesLabel,
                    maxLines: 1,
                    minFontSize: 9,
                    stepGranularity: 0.5,
                    style: text.titleMedium),
              ),
              const SizedBox(width: Dimens.spacing12),
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: MediaQuery.sizeOf(context).width * 0.5,
                ),
                child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '${NumberFormat.decimalPattern(Localizations.localeOf(context).toString()).format(avgKcal.round())} ${EnergyDisplay.unitLabel(context)}',
                    style: text.titleMedium?.copyWith(
                      color: Theme.of(context).colorScheme.primaryText,
                    ),
                  ),
                  Text(
                    stats != null && goalSpots.isNotEmpty
                        ? '${S.of(context).trendsAvgPerDayLabel} · '
                              '${_signedEnergy(context, stats.avgDiff)} '
                              '${S.of(context).trendsVsGoalLabel.toLowerCase()}'
                        : S.of(context).trendsAvgPerDayLabel,
                    textAlign: TextAlign.end,
                    style: _rowNote(context, palette),
                  ),
                ],
              ),
              ),
            ],
          ),
          const SizedBox(height: Dimens.spacing20),
          Semantics(
            label: S.of(context).trendsCaloriesLabel,
            child: SizedBox(
            height: 140,
            child: LineChart(
              LineChartData(
                minX: 0,
                maxX: (rangeDays - 1).toDouble(),
                minY: 0,
                maxY: maxY,
                gridData: const FlGridData(show: false),
                borderData: FlBorderData(show: false),
                titlesData: const FlTitlesData(show: false),
                lineTouchData: LineTouchData(
                  touchTooltipData: ChartTooltip.lineData(context, (spots) {
                    // One pop-up for the day: what was eaten, and its goal.
                    final goal = spots.where((s) => s.barIndex == 1);
                    return [
                      for (final s in spots)
                        s.barIndex != 0
                            ? null
                            : ChartTooltip.line(
                                context,
                                _energy(context, s.y),
                                note: [
                                  _dayOf(context, today, rangeDays, s.x),
                                  if (goal.isNotEmpty)
                                    'Goal ${_energy(context, goal.first.y)}',
                                ].join('\n'),
                              ),
                    ];
                  }),
                ),
                lineBarsData: [
                  LineChartBarData(
                    spots: spots,
                    isCurved: true,
                    preventCurveOverShooting: true,
                    color: accent,
                    barWidth: 3,
                    dotData: FlDotData(show: rangeDays <= 7 || spots.length == 1),
                    belowBarData: BarAreaData(show: true, color: accent.withValues(alpha: 0.12)),
                  ),
                  // The goal each day had: above or below it reads as over or
                  // under that day's goal, also where the goal changed.
                  if (goalSpots.isNotEmpty)
                    LineChartBarData(
                      spots: goalSpots,
                      isStepLineChart: true,
                      color: palette.textMuted,
                      barWidth: 1.2,
                      dashArray: const [6, 4],
                      dotData: const FlDotData(show: false),
                    ),
                ],
              ),
            ),
          ),
          ),
          _DateAxis(rangeDays: rangeDays, palette: palette),
        ],
      ),
    );
  }
}

/// A once-a-day amount (water, steps) over the window, against its goal.
/// The average is over the days that have one.
class _DailyAmountCard extends StatelessWidget {
  final String identifier;
  final String title;
  final Map<DateTime, int> byDay;
  final int goal;
  final int rangeDays;
  final AppPalette palette;
  final Color color;
  final String Function(int avg, int goal) header;
  final String Function(int value) value;
  const _DailyAmountCard({
    required this.identifier,
    required this.title,
    required this.byDay,
    required this.goal,
    required this.rangeDays,
    required this.palette,
    required this.color,
    required this.header,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final waterByDay = byDay;
    final goalMl = goal;
    final today = trendsEndDay(); // the last completed day
    final spots = <FlSpot>[];
    var sum = 0;
    var loggedDays = 0;
    for (int i = 0; i < rangeDays; i++) {
      final day = DateTime(today.year, today.month, today.day - (rangeDays - 1 - i));
      final ml = waterByDay[DateTime(day.year, day.month, day.day)] ?? 0;
      if (ml > 0 || spots.isNotEmpty) {
        spots.add(FlSpot(i.toDouble(), ml.toDouble()));
      }
      if (ml > 0) {
        sum += ml;
        loggedDays++;
      }
    }
    // Per day logged, as calories are.
    final avg = loggedDays == 0 ? 0 : (sum / loggedDays).round();
    final maxWater = spots.fold<double>(0, (m, s) => s.y > m ? s.y : m);
    final maxY =
        [maxWater, goalMl.toDouble()].reduce((a, b) => a > b ? a : b) * 1.15 + 1;

    return Semantics(
      identifier: identifier,
      container: true,
      child: AppCard(
      padding: const EdgeInsets.all(Dimens.spacing20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: AutoSizeText(title,
                    style: text.titleMedium,
                    maxLines: 1,
                    minFontSize: 12,
                    overflow: TextOverflow.ellipsis),
              ),
              Text(
                header(avg, goalMl),
                style: text.bodySmall?.copyWith(
                    color: palette.textMuted, fontWeight: FontWeight.w700),
              ),
            ],
          ),
          const SizedBox(height: Dimens.spacing20),
          Semantics(
            label: title,
            child: SizedBox(
              height: 140,
              child: LineChart(
                LineChartData(
                  minX: 0,
                  maxX: (rangeDays - 1).toDouble(),
                  minY: 0,
                  maxY: maxY,
                  gridData: const FlGridData(show: false),
                  borderData: FlBorderData(show: false),
                  titlesData: const FlTitlesData(show: false),
                  lineTouchData: LineTouchData(
                    touchTooltipData: ChartTooltip.lineData(
                      context,
                      (spots) => [
                        for (final s in spots)
                          ChartTooltip.line(
                            context,
                            value(s.y.round()),
                            note: _dayOf(context, today, rangeDays, s.x),
                          ),
                      ],
                    ),
                  ),
                  extraLinesData: goalMl <= 0
                      ? const ExtraLinesData()
                      : ExtraLinesData(horizontalLines: [
                          HorizontalLine(
                            y: goalMl.toDouble(),
                            color: palette.textMuted,
                            strokeWidth: 1.2,
                            dashArray: const [6, 4],
                          ),
                        ]),
                  lineBarsData: [
                    LineChartBarData(
                      spots: spots,
                      isCurved: true,
                      preventCurveOverShooting: true,
                      color: color,
                      barWidth: 3,
                      dotData: FlDotData(show: rangeDays <= 7 || spots.length == 1),
                      belowBarData: BarAreaData(
                          show: true, color: color.withValues(alpha: 0.12)),
                    ),
                  ],
                ),
              ),
            ),
          ),
          _DateAxis(rangeDays: rangeDays, palette: palette),
        ],
      ),
      ),
    );
  }
}

class _MacrosTrendCard extends StatelessWidget {
  final List<TrackedDayEntity> days;
  final AppPalette palette;
  final int rangeDays;

  /// For protein per kg: the latest 7-day average weight, if any.
  final double? weightKg;
  final bool perPound;
  const _MacrosTrendCard({
    required this.days,
    required this.palette,
    required this.rangeDays,
    this.weightKg,
    this.perPound = false,
  });

  /// Over logged days only, as calories are, against the goals of the same
  /// days.
  double _avg(Iterable<double?> values) {
    final present = values.whereType<double>().toList();
    if (present.isEmpty) return 0;
    return present.reduce((a, b) => a + b) / present.length;
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final days = [
      for (final d in this.days)
        if (d.caloriesTracked > 0) d,
    ];
    final rows = [
      (S.of(context).carbsLabel, _avg(days.map((d) => d.carbsTracked)),
          _avg(days.map((d) => d.carbsGoal)), palette.carbs),
      (S.of(context).fatLabel, _avg(days.map((d) => d.fatTracked)),
          _avg(days.map((d) => d.fatGoal)), palette.fat),
      (S.of(context).proteinLabel, _avg(days.map((d) => d.proteinTracked)),
          _avg(days.map((d) => d.proteinGoal)), palette.protein),
    ];
    return AppCard(
      padding: const EdgeInsets.all(Dimens.spacing20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Average intake vs goal over the window — daily-average macros.
          Text(S.of(context).trendsDailyAverageLabel, style: text.titleMedium),
          _RangeCaption(rangeDays: rangeDays, palette: palette),
          const SizedBox(height: Dimens.spacing16),
          for (final (label, intake, goal, color) in rows) ...[
            Row(
              children: [
                Expanded(
                  child: Text(label,
                      style: _rowTitle(context),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis),
                ),
                const SizedBox(width: Dimens.spacing8),
                Text('${intake.round()} / ${goal.round()} g',
                    style: _rowValue(context, palette)),
              ],
            ),
            if (color == palette.protein &&
                (weightKg ?? 0) > 0 &&
                intake > 0)
              Semantics(
                identifier: 'trends-protein-per-kg',
                child: Text(
                  perPound
                      ? S.of(context).trendsProteinPerLbShort(
                          (intake / (weightKg! * 2.20462)).toStringAsFixed(2),
                        )
                      : S.of(context).trendsProteinPerKgShort(
                          (intake / weightKg!).toStringAsFixed(1),
                        ),
                  style: _rowNote(context, palette),
                ),
              ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: goal <= 0 ? 0 : (intake / goal).clamp(0.0, 1.0),
                minHeight: 8,
                backgroundColor: palette.surfaceMuted,
                valueColor: AlwaysStoppedAnimation(color),
              ),
            ),
            const SizedBox(height: Dimens.spacing16),
          ],
        ],
      ),
    );
  }
}

class _WeightCard extends StatelessWidget {
  final List<WeightLogEntity> entries;
  final BodyWeightUnit bodyWeightUnit;
  final double? targetWeightKg;
  final int rangeDays;
  final AppPalette palette;
  const _WeightCard({
    required this.entries,
    required this.bodyWeightUnit,
    required this.targetWeightKg,
    required this.rangeDays,
    required this.palette,
  });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final projection = weightProjection(
      [for (final e in entries) (date: e.date, kg: e.weightKg)],
      targetWeightKg,
    );
    final rate = weightRate(entries, DateTime.now());
    return AppCard(
      padding: const EdgeInsets.all(Dimens.spacing20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: AutoSizeText(S.of(context).weightHistoryWeightLabel,
                    style: text.titleMedium,
                    maxLines: 1,
                    minFontSize: 12,
                    overflow: TextOverflow.ellipsis),
              ),
              Semantics(
                identifier: 'trends-log-weight',
                // Tight bounds: without this the node inherits the whole
                // card's box (the container gotcha) and coordinate taps miss.
                container: true,
                child: IconButton(
                  tooltip: S.of(context).weightHistoryAddEntry,
                  icon: const Icon(Icons.add_rounded),
                  onPressed: () => _logWeight(context),
                ),
              ),
            ],
          ),
          // One rate, not two: the 4-week one once there is enough data.
          if (projection != null && rate == null)
            Text(
              _projectionLabel(context, projection),
              style: text.bodySmall?.copyWith(color: palette.textMuted),
            ),
          if (rate != null)
            Semantics(
              identifier: 'trends-weight-rate',
              child: Text(
                S.of(context).trendsRateLabel(
                      _CheckinCardState._signed(rate.pctPerWeek, 2),
                      _rateChange(context, rate.kgPerWeek),
                    ) +
                    _weeksToGoal(context, rate.trendKg, rate.kgPerWeek),
                style: text.bodySmall?.copyWith(
                  color: palette.textStrong,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          const SizedBox(height: Dimens.spacing12),
          WeightTrendChart(
            entries: entries,
            bodyWeightUnit: bodyWeightUnit,
            targetWeightKg: targetWeightKg,
            windowDays: rangeDays,
          ),
        ],
      ),
    );
  }

  /// " · ~12 weeks to goal" when the trend heads to the target.
  String _weeksToGoal(BuildContext context, double trendKg, double kgPerWeek) {
    final target = targetWeightKg;
    if (target == null || kgPerWeek.abs() < 0.01) return '';
    final weeks = (target - trendKg) / kgPerWeek;
    if (weeks <= 0 || weeks > 520) return '';
    return ' · ~${weeks.ceil()} ${S.of(context).trendsWeeksToGoalLabel}';
  }

  String _rateChange(BuildContext context, double kgPerWeek) {
    final (value, unit) = switch (bodyWeightUnit) {
      BodyWeightUnit.kg => (kgPerWeek, S.of(context).kgLabel),
      _ => (kgPerWeek * 2.20462, S.of(context).lbsLabel),
    };
    return '${_CheckinCardState._signed(value, 2)} $unit';
  }

  /// One-line weight outlook: the weekly rate of change (in the user's unit),
  /// plus a rough number of weeks to the target when one is set and the trend
  /// is heading toward it.
  String _projectionLabel(
    BuildContext context,
    ({double ratePerWeek, int? weeksToTarget}) projection,
  ) {
    final String rateStr;
    switch (bodyWeightUnit) {
      case BodyWeightUnit.kg:
        final rate = projection.ratePerWeek;
        final sign = rate >= 0 ? '+' : '';
        rateStr = '$sign${rate.toStringAsFixed(1)} ${S.of(context).kgLabel}';
      case BodyWeightUnit.lb:
        final rate = projection.ratePerWeek * 2.20462;
        final sign = rate >= 0 ? '+' : '';
        rateStr = '$sign${rate.toStringAsFixed(1)} ${S.of(context).lbsLabel}';
      case BodyWeightUnit.st:
        // Decimal stones for rate display.
        final rate = projection.ratePerWeek * 2.20462 / 14;
        final sign = rate >= 0 ? '+' : '';
        rateStr = '$sign${rate.toStringAsFixed(2)} ${S.of(context).stLabel}';
    }
    var label = '$rateStr${S.of(context).trendsPerWeekSuffix}';
    if (projection.weeksToTarget != null) {
      label += ' · ~${projection.weeksToTarget} '
          '${S.of(context).trendsWeeksToGoalLabel}';
    }
    return label;
  }

  /// Logs a weight entry from the trends view, reusing the same dialog and
  /// persistence path as the home weight chip, then reloads the trend so the
  /// chart reflects the new point. Keeping weight editable here means it no
  /// longer lives only behind the home widget.
  Future<void> _logWeight(BuildContext context) async {
    final trendsBloc = context.read<TrendsBloc>();
    final rangeDays = trendsBloc.state is TrendsLoaded
        ? (trendsBloc.state as TrendsLoaded).rangeDays
        : 7;
    final user = await locator<GetUserUsecase>().getUserData();
    if (!context.mounted) return;
    final entered = await showDialog<({double weight, DateTime date})>(
      context: context,
      builder: (_) => SetWeightDialog(
        initialKg: user.weightKG,
        unit: bodyWeightUnit,
        allowDateSelection: true,
      ),
    );
    if (entered == null) return;
    // The dialog now always returns kg in the weight slot.
    final kg = entered.weight;
    final d = entered.date;
    await locator<AddWeightLogUsecase>().addEntry(
      WeightLogEntity(
        date: DateTime(d.year, d.month, d.day),
        weightKg: kg,
      ),
    );
    final updated = await locator<GetUserUsecase>().getUserData();
    await locator<ProfileBloc>().updateUser(updated);
    if (context.mounted) {
      trendsBloc.add(LoadTrendsEvent(rangeDays: rangeDays));
    }
  }
}


/// Samples for [days] in the shape the averaging helpers take.
List<DaySample> _samplesOf(List<TrackedDayEntity> days) =>
    [for (final d in days) _sampleOf(d)];

DaySample _sampleOf(TrackedDayEntity d) => (
  day: d.day,
  kcal: d.caloriesTracked,
  goal: d.calorieGoal,
  carbs: d.carbsTracked ?? 0,
  fat: d.fatTracked ?? 0,
  protein: d.proteinTracked ?? 0,
);

/// "2,317 kcal": a value already in the unit on screen.
String _energy(BuildContext context, double shown) =>
    '${NumberFormat.decimalPattern(Localizations.localeOf(context).toString()).format(shown.round())} '
    // Without listening: this also runs from a touch on a chart.
    '${EnergyDisplay.unitLabelStatic(context)}';

/// A date as short as the range allows: "Dec 3", or "Dec 2026" over a year
/// or so.
DateFormat _axisFormat(BuildContext context, int days) {
  final locale = Localizations.localeOf(context).toString();
  return days > 300 ? DateFormat.yMMM(locale) : DateFormat.MMMd(locale);
}

/// How many bars apart dates can stand under a bar chart [width] wide without
/// touching: counted back from the last bar, and the outermost ones pushed in
/// from the edges.
int _labelStep(List<double> widths, double width) {
  const gap = 8.0;
  final slot = width / widths.length;
  for (var step = 1; step < widths.length; step++) {
    var edge = double.infinity;
    var fits = true;
    for (var i = widths.length - 1; i >= 0 && fits; i -= step) {
      final w = widths[i];
      final left = (slot * (i + 0.5) - w / 2).clamp(
        0.0,
        w < width ? width - w : 0.0,
      );
      fits = left + w + gap <= edge;
      edge = left;
    }
    if (fits) return step;
  }
  return widths.length;
}

/// The dates under a daily chart: its first, middle and last day, below where
/// they are drawn.
class _DateAxis extends StatelessWidget {
  final int rangeDays;
  final AppPalette palette;
  const _DateAxis({required this.rangeDays, required this.palette});

  @override
  Widget build(BuildContext context) {
    final end = trendsEndDay();
    final format = _axisFormat(context, rangeDays);
    Widget label(int daysBack, AlignmentGeometry at) => Expanded(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: at,
        child: Text(
          format.format(DateTime(end.year, end.month, end.day - daysBack)),
          maxLines: 1,
          style: Theme.of(
            context,
          ).textTheme.labelSmall?.copyWith(color: palette.textMuted),
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(top: Dimens.spacing8),
      child: Row(
        children: [
          if (rangeDays > 1)
            label(rangeDays - 1, AlignmentDirectional.centerStart),
          if (rangeDays > 2) label((rangeDays - 1) ~/ 2, Alignment.center),
          label(0, AlignmentDirectional.centerEnd),
        ],
      ),
    );
  }
}

/// The day at [x] on a chart whose last point is [end].
String _dayOf(BuildContext context, DateTime end, int days, double x) =>
    DateFormat.MMMEd(Localizations.localeOf(context).toString()).format(
      DateTime(end.year, end.month, end.day - (days - 1 - x.round())),
    );

/// "+120 kcal" or "−80 kcal": how far over or under the goals of the same
/// days.
String _signedEnergy(BuildContext context, double kcal) {
  final v = EnergyDisplay.convert(context, kcal).round();
  final unit = EnergyDisplay.unitLabel(context);
  if (v == 0) return '±0 $unit';
  final shown = NumberFormat.decimalPattern(
    Localizations.localeOf(context).toString(),
  ).format(v.abs());
  return '${v > 0 ? '+' : '−'}$shown $unit';
}

/// The text of a list row, the same on every card.
TextStyle? _rowTitle(BuildContext context) =>
    Theme.of(context).textTheme.bodyMedium;
TextStyle? _rowValue(BuildContext context, AppPalette palette) => Theme.of(
  context,
).textTheme.bodyMedium?.copyWith(
  color: palette.textStrong,
  fontWeight: FontWeight.w700,
);
TextStyle? _rowNote(BuildContext context, AppPalette palette) => Theme.of(
  context,
).textTheme.bodySmall?.copyWith(color: palette.textMuted);

/// The first [shown] rows, and a button for the rest.
class _SeeMore extends StatefulWidget {
  final List<Widget> rows;

  /// How many rows show before See More.
  static const shown = 4;
  final String identifier;

  const _SeeMore({
    required this.rows,
    required this.identifier,
  });

  @override
  State<_SeeMore> createState() => _SeeMoreState();
}

class _SeeMoreState extends State<_SeeMore> {
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final rows = widget.rows;
    final more = rows.length > _SeeMore.shown;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ...(_all || !more ? rows : rows.take(_SeeMore.shown)),
        if (more)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Semantics(
              identifier: widget.identifier,
              child: TextButton.icon(
                style: TextButton.styleFrom(padding: EdgeInsets.zero),
                onPressed: () => setState(() => _all = !_all),
                icon: Icon(
                  _all ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                ),
                label: Text(
                  _all ? 'See Less' : 'See More (${rows.length - _SeeMore.shown})',
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Headline numbers for the selected range: average intake against goal,
/// how many days were logged and how many hit the goal, the extremes, and
/// protein per kg of body weight.
class _SummaryCard extends StatefulWidget {
  final List<TrackedDayEntity> days;
  final double userWeightKg;
  final int rangeDays;
  final AppPalette palette;
  final List<WeightLogEntity> weights;
  final Map<DateTime, int> waterByDay;
  final bool trackWater;
  final Map<DateTime, int> stepsByDay;
  final bool trackSteps;
  final BodyWeightUnit bodyWeightUnit;
  const _SummaryCard({
    required this.days,
    required this.userWeightKg,
    required this.rangeDays,
    required this.palette,
    required this.weights,
    required this.waterByDay,
    required this.trackWater,
    this.stepsByDay = const {},
    this.trackSteps = false,
    required this.bodyWeightUnit,
  });

  @override
  State<_SummaryCard> createState() => _SummaryCardState();
}

/// One week at a time, Monday to Sunday, newest first; the arrows go back as
/// far as the range on top reaches.
class _SummaryCardState extends State<_SummaryCard> {
  int _weeksBack = 0;

  /// The last seven finished days, rather than a week from Monday.
  bool _lastSeven = false;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final text = Theme.of(context).textTheme;
    final palette = widget.palette;
    final userWeightKg = widget.userWeightKg;
    final end = trendsEndDay();
    final windowStart = DateTime(
      end.year,
      end.month,
      end.day - (widget.rangeDays - 1),
    );
    final thisMonday = weekStartOf(end);
    // Back to the week of the first day logged, whatever the range below.
    final first = widget.days.isEmpty
        ? windowStart
        : widget.days
              .map((d) => DateTime(d.day.year, d.day.month, d.day.day))
              .reduce((a, b) => a.isBefore(b) ? a : b);
    final oldest = weekStartOf(first);
    final maxBack = thisMonday.difference(oldest).inDays ~/ 7;
    final back = _weeksBack.clamp(0, maxBack < 0 ? 0 : maxBack);
    final monday = DateTime(
      thisMonday.year,
      thisMonday.month,
      thisMonday.day - 7 * back,
    );
    final sunday = DateTime(monday.year, monday.month, monday.day + 6);
    // The period shown: the last seven finished days, or the week.
    final periodStart = _lastSeven
        ? DateTime(end.year, end.month, end.day - 6)
        : monday;
    final weekEnd = _lastSeven || sunday.isAfter(end) ? end : sunday;
    final weekDays = weekEnd.difference(periodStart).inDays + 1;
    // Weight over the same finished days as the calories, so Summary and the
    // days it opens agree.
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final weightEnd = weekEnd;
    final weightStart = periodStart;
    final weight = lastSevenDaysWeight([
      for (final w in widget.weights)
        if (!DateTime(w.date.year, w.date.month, w.date.day)
            .isBefore(weightStart))
          (date: w.date, kg: w.weightKg),
    ], weightEnd);
    final days = [
      for (final d in widget.days)
        if (!DateTime(d.day.year, d.day.month, d.day.day)
                .isBefore(periodStart) &&
            !DateTime(d.day.year, d.day.month, d.day.day).isAfter(weekEnd))
          d,
    ];
    final samples = _samplesOf(days);
    final logged = samples.where(isLoggedDay).toList();
    final stats = periodStats(periodStart, samples);
    final onTarget = adherence(samples);
    final unit = EnergyDisplay.unitLabel(context);
    final locale = Localizations.localeOf(context).toString();
    // From the calendar: on a Monday the newest finished week is last week.
    final thisWeek = weekStartOf(today);
    final title = _lastSeven
        ? 'Last 7 Days'
        : monday == thisWeek
        ? 'This Week'
        : monday == DateTime(thisWeek.year, thisWeek.month, thisWeek.day - 7)
        ? 'Last Week'
        : formatDateRange(monday, sunday, locale);

    // With thousands separators, as everywhere else: 2,384.
    String kcal(double v) => NumberFormat.decimalPattern(
      Localizations.localeOf(context).toString(),
    ).format(EnergyDisplay.convert(context, v).round());
    final perPound = widget.bodyWeightUnit == BodyWeightUnit.lb;
    final tiles = <(String, String)>[];
    if (stats != null) {
      tiles
        ..add((s.trendsAvgPerLoggedDayLabel, '${kcal(stats.avgKcal)} $unit'))
        // Each day against its own goal, so a changed goal is not averaged
        // away.
        ..add((s.trendsVsGoalLabel, _signedEnergy(context, stats.avgDiff)))
        ..add((s.trendsDaysLoggedLabel, '${stats.loggedDays}/$weekDays'));
      if (onTarget != null) {
        tiles.add((s.trendsOnTargetLabel, '${(onTarget * 100).round()}%'));
      }
      if (userWeightKg > 0) {
        tiles.add((
          perPound ? s.trendsProteinPerLbLabel : s.trendsProteinPerKgLabel,
          perPound
              ? '${(stats.avgProtein / (userWeightKg * 2.20462)).toStringAsFixed(2)} g'
              : '${(stats.avgProtein / userWeightKg).toStringAsFixed(1)} g',
        ));
      }
      if (weight != null) {
        tiles.add((
          'Avg Weight (${weight.count} '
              '${weight.count == 1 ? 'day' : 'days'})',
          formatBodyWeight(
            weight.averageKg,
            widget.bodyWeightUnit,
            kgLabel: s.kgLabel,
            lbLabel: s.lbsLabel,
            stLabel: s.stLabel,
          ),
        ));
      }
      final sorted = [...logged]..sort((a, b) => a.kcal.compareTo(b.kcal));
      tiles
        ..add((s.trendsHighestDayLabel, '${kcal(sorted.last.kcal)} $unit'))
        ..add((s.trendsLowestDayLabel, '${kcal(sorted.first.kcal)} $unit'));
    }

    void open() => Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => WeekDetailScreen(
          title: title,
          monday: periodStart,
          end: weekEnd,
          days: days,
          weights: widget.weights,
          waterByDay: widget.waterByDay,
          trackWater: widget.trackWater,
          stepsByDay: widget.stepsByDay,
          trackSteps: widget.trackSteps,
          bodyWeightUnit: widget.bodyWeightUnit,
          workouts: locator.isRegistered<GymCubit>()
              ? locator<GymCubit>().state.sessions
              : const [],
        ),
      ),
    );

    return AppCard(
      onTap: open,
      padding: const EdgeInsets.all(Dimens.spacing20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AutoSizeText(
                      '${s.trendsSummaryTitle} · $title',
                      style: text.titleMedium,
                      maxLines: 1,
                      minFontSize: 9,
                      stepGranularity: 0.5,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      formatDateRange(periodStart, weekEnd, locale),
                      style: _rowNote(context, palette),
                    ),
                  ],
                ),
              ),
              // Kept in Last 7 Days, out of sight, so the card does not
              // change height between the two.
              Visibility(
                visible: !_lastSeven,
                maintainSize: true,
                maintainAnimation: true,
                maintainState: true,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
              Semantics(
                identifier: 'trends-summary-older',
                child: IconButton(
                  tooltip: 'Week Before',
                  onPressed: back < maxBack
                      ? () => setState(() => _weeksBack = back + 1)
                      : null,
                  icon: const Icon(Icons.chevron_left_rounded),
                ),
              ),
              Semantics(
                identifier: 'trends-summary-newer',
                child: IconButton(
                  tooltip: 'Week After',
                  onPressed: back > 0
                      ? () => setState(() => _weeksBack = back - 1)
                      : null,
                  icon: const Icon(Icons.chevron_right_rounded),
                ),
              ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: Dimens.spacing8),
          Semantics(
            identifier: 'trends-summary-period',
            child: SegmentedButton<bool>(
              showSelectedIcon: false,
              style: const ButtonStyle(
                visualDensity: VisualDensity.compact,
                // Compact takes 8 off again; 6 is left around two lines.
                padding: WidgetStatePropertyAll(
                  EdgeInsets.symmetric(horizontal: 10, vertical: 14),
                ),
              ),
              segments: const [
                ButtonSegment(value: false, label: Text('Week', textAlign: TextAlign.center)),
                ButtonSegment(value: true, label: Text('Last 7 Days', textAlign: TextAlign.center)),
              ],
              selected: {_lastSeven},
              onSelectionChanged: (v) => setState(() => _lastSeven = v.first),
            ),
          ),
          const SizedBox(height: Dimens.spacing8),
          Text(
            'On target: within 10% of that day\'s goal.',
            style: _rowNote(context, palette),
          ),
          const SizedBox(height: Dimens.spacing16),
          if (tiles.isEmpty)
            Text('—', style: text.bodyMedium?.copyWith(color: palette.textMuted))
          else
            Wrap(
              spacing: Dimens.spacing24,
              runSpacing: Dimens.spacing16,
              children: [
                for (final (label, value) in tiles)
                  SizedBox(
                    width: 140,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(value, style: text.titleLarge),
                        Text(label,
                            style: text.bodySmall
                                ?.copyWith(color: palette.textMuted)),
                      ],
                    ),
                  ),
              ],
            ),
          const SizedBox(height: Dimens.spacing12),
          Semantics(
            identifier: 'trends-summary-open',
            button: true,
            child: Row(
              children: [
                Text(
                  'See Days',
                  style: text.labelLarge?.copyWith(
                    color: Theme.of(context).colorScheme.primaryText,
                  ),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Average intake per week or per month across the selected range, as a bar
/// chart against the goal plus a row per period. Weeks start on Monday. The
/// monthly view also shows the average weekly total (daily average × 7).
class _PeriodAveragesCard extends StatefulWidget {
  final List<TrackedDayEntity> days;
  final int rangeDays;
  final AppPalette palette;
  const _PeriodAveragesCard({
    required this.days,
    required this.rangeDays,
    required this.palette,
  });

  @override
  State<_PeriodAveragesCard> createState() => _PeriodAveragesCardState();
}

class _PeriodAveragesCardState extends State<_PeriodAveragesCard> {
  static const _monthly = false;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final text = Theme.of(context).textTheme;
    final accent = Theme.of(context).colorScheme.primary;
    final palette = widget.palette;
    final periods = groupedStats(
      _samplesOf(widget.days),
      _monthly ? monthStartOf : weekStartOf,
    );
    final locale = Localizations.localeOf(context).toString();
    // The days actually counted: the window's first and last day, so a period
    // cut off at either end shows exactly where it starts and stops.
    final windowEnd = trendsEndDay();
    final windowStart = DateTime(
      windowEnd.year,
      windowEnd.month,
      windowEnd.day - (widget.rangeDays - 1),
    );
    String spanOf(DateTime start) {
      final span = periodSpan(start, _monthly, windowStart, windowEnd);
      return formatDateRange(span.start, span.end, locale);
    }

    final maxKcal = periods.fold<double>(
      0,
      (m, p) => [m, p.avgKcal, p.avgGoal].reduce((a, b) => a > b ? a : b),
    );

    return AppCard(
      padding: const EdgeInsets.all(Dimens.spacing20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // The numbers per week are in the check-in; this is the shape.
          Text(s.trendsAveragesTitle, style: text.titleMedium),
          _RangeCaption(rangeDays: widget.rangeDays, palette: palette),
          const SizedBox(height: Dimens.spacing16),
          if (periods.isEmpty)
            Text('—', style: text.bodyMedium?.copyWith(color: palette.textMuted))
          else ...[
            LayoutBuilder(
              builder: (context, box) {
              // Each bar is a week, named by its first day. Counted back from
              // the newest, as many as fit next to each other.
              // Weeks, so their days, until there are so many that the year says
              // more.
              final format = _axisFormat(context, periods.length * 7);
              final labelHeight = MediaQuery.textScalerOf(context).scale(16);
              final labelStyle = text.labelSmall?.copyWith(
                color: palette.textMuted,
              );
              final labels = [
                for (final p in periods)
                  format.format(
                    periodSpan(p.start, _monthly, windowStart, windowEnd).start,
                  ),
              ];
              final every = _labelStep(
                [
                  for (final l in labels)
                    (TextPainter(
                      text: TextSpan(text: l, style: labelStyle),
                      textDirection: Directionality.of(context),
                      textScaler: MediaQuery.textScalerOf(context),
                      maxLines: 1,
                    )..layout()).width,
                ],
                box.maxWidth,
              );
              return SizedBox(
              height: 148 + labelHeight,
              child: BarChart(
                BarChartData(
                  maxY: EnergyDisplay.convert(context, maxKcal) * 1.15 + 1,
                  // Even slots, as [_labelStep] counts on.
                  alignment: BarChartAlignment.spaceAround,
                  gridData: const FlGridData(show: false),
                  borderData: FlBorderData(show: false),
                  titlesData: FlTitlesData(
                    leftTitles: const AxisTitles(),
                    topTitles: const AxisTitles(),
                    rightTitles: const AxisTitles(),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 8 + labelHeight,
                        getTitlesWidget: (x, meta) {
                          final i = x.toInt();
                          if ((periods.length - 1 - i) % every != 0) {
                            return const SizedBox.shrink();
                          }
                          return SideTitleWidget(
                            meta: meta,
                            fitInside: SideTitleFitInsideData.fromTitleMeta(
                              meta,
                              distanceFromEdge: 0,
                            ),
                            child: Text(labels[i], style: labelStyle),
                          );
                        },
                      ),
                    ),
                  ),
                  barTouchData: BarTouchData(
                    touchTooltipData: ChartTooltip.barData(
                      context,
                      (group, _, rod, _) => ChartTooltip.bar(
                        context,
                        _energy(context, rod.toY),
                        note:
                            '${s.trendsAvgPerDayLabel}\n'
                            '${_monthly ? DateFormat.yMMM(locale).format(periods[group.x].start) : spanOf(periods[group.x].start)}',
                      ),
                    ),
                  ),
                  barGroups: [
                    for (var i = 0; i < periods.length; i++)
                      BarChartGroupData(x: i, barRods: [
                        BarChartRodData(
                          toY: EnergyDisplay.convert(context, periods[i].avgKcal),
                          color: accent,
                          width: periods.length > 14 ? 6 : 14,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ]),
                  ],
                ),
              ),
              );
              },
            ),
          ],
        ],
      ),
    );
  }
}

/// "Oct 14 – Nov 10": the first and last day behind the numbers on a card.
class _RangeCaption extends StatelessWidget {
  final int rangeDays;
  final AppPalette palette;
  const _RangeCaption({required this.rangeDays, required this.palette});

  @override
  Widget build(BuildContext context) {
    if (rangeDays <= 0) return const SizedBox.shrink();
    final end = trendsEndDay();
    final start = DateTime(end.year, end.month, end.day - (rangeDays - 1));
    final locale = Localizations.localeOf(context).toString();
    return Padding(
      padding: const EdgeInsets.only(top: Dimens.spacing4),
      child: Text(
        formatDateRange(start, end, locale),
        style: Theme.of(
          context,
        ).textTheme.bodySmall?.copyWith(color: palette.textMuted),
      ),
    );
  }
}

/// The bodybuilder's check-in: per week (or month), the average weight and
/// its change, calories, protein per kg and steps, with how many days each
/// rests on. Averages on too few days are faded.
class _CheckinCard extends StatefulWidget {
  final List<TrackedDayEntity> days;
  final List<WeightLogEntity> weights;
  final Map<DateTime, int> stepsByDay;
  final bool trackSteps;
  final Map<DateTime, int> waterByDay;
  final bool trackWater;
  final BodyWeightUnit bodyWeightUnit;
  final AppPalette palette;

  const _CheckinCard({
    required this.days,
    required this.weights,
    required this.stepsByDay,
    required this.trackSteps,
    required this.waterByDay,
    required this.trackWater,
    required this.bodyWeightUnit,
    required this.palette,
  });

  @override
  State<_CheckinCard> createState() => _CheckinCardState();
}

class _CheckinCardState extends State<_CheckinCard> {
  bool _monthly = false;

  String _weight(BuildContext context, double kg) => formatBodyWeight(
    kg,
    widget.bodyWeightUnit,
    kgLabel: S.of(context).kgLabel,
    lbLabel: S.of(context).lbsLabel,
    stLabel: S.of(context).stLabel,
  );

  String _change(BuildContext context, double kg, double? pct) {
    final (value, unit) = switch (widget.bodyWeightUnit) {
      BodyWeightUnit.kg => (kg, S.of(context).kgLabel),
      _ => (kg * 2.20462, S.of(context).lbsLabel),
    };
    final shown = value.toStringAsFixed(2);
    final p = pct == null ? '' : ', ${_signed(pct, 1)}%';
    if (shown == '0.00' || shown == '-0.00') return '±0 $unit$p';
    return '${value > 0 ? '+' : '−'}${value.abs().toStringAsFixed(2)} $unit$p';
  }

  static String _signed(double v, int digits) {
    final shown = v.abs().toStringAsFixed(digits);
    if (double.parse(shown) == 0) return '±$shown';
    return '${v > 0 ? '+' : '−'}$shown';
  }

  String _title(BuildContext context, CheckinRow r) {
    final s = S.of(context);
    final locale = Localizations.localeOf(context).toString();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    if (_monthly) {
      return r.start == monthStartOf(today)
          ? s.checkinThisMonth
          : DateFormat.yMMM(locale).format(r.start);
    }
    final thisWeek = weekStartOf(today);
    final lastWeek = DateTime(thisWeek.year, thisWeek.month, thisWeek.day - 7);
    if (r.start == thisWeek) return s.checkinThisWeek;
    if (r.start == lastWeek) return s.checkinLastWeek;
    return formatDateRange(r.start, r.end, locale);
  }

  void _open(BuildContext context, CheckinRow r, String title) {
    final last = trendsEndDay();
    final end = r.end.isAfter(last) ? last : r.end;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => WeekDetailScreen(
          title: title,
          monday: r.start,
          end: end,
          days: [
            for (final d in widget.days)
              if (!DateTime(d.day.year, d.day.month, d.day.day)
                      .isBefore(r.start) &&
                  !DateTime(d.day.year, d.day.month, d.day.day).isAfter(end))
                d,
          ],
          weights: widget.weights,
          waterByDay: widget.waterByDay,
          trackWater: widget.trackWater,
          stepsByDay: widget.stepsByDay,
          trackSteps: widget.trackSteps,
          bodyWeightUnit: widget.bodyWeightUnit,
          workouts: locator.isRegistered<GymCubit>()
              ? locator<GymCubit>().state.sessions
              : const [],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final text = Theme.of(context).textTheme;
    final palette = widget.palette;
    final locale = Localizations.localeOf(context).toString();
    final now = DateTime.now();
    final rows = checkinRows(
      days: _samplesOf(widget.days),
      weights: widget.weights,
      stepsByDay: widget.trackSteps ? widget.stepsByDay : const {},
      monthly: _monthly,
      lastDay: trendsEndDay(),
      today: DateTime(now.year, now.month, now.day),
    );
    final number = NumberFormat.decimalPattern(locale);
    final strong = _rowValue(context, palette);
    final faded = strong?.copyWith(color: palette.textMuted);

    Widget value(String v, {bool thin = false, String? sub}) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          v,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: thin ? faded : strong,
        ),
        if (sub != null)
          AutoSizeText(
            sub,
            minFontSize: 9,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: _rowNote(context, palette),
          ),
      ],
    );

    // Even columns, so every week's numbers line up with the last. Three
    // values share one line where they fit, four make two lines of two.
    Widget grid(List<Widget> cells) {
      final perLine = cells.length == 3 && !isNarrow(context) ? 3 : 2;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < cells.length; i += perLine) ...[
            if (i > 0) const SizedBox(height: Dimens.spacing8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var j = i; j < i + perLine; j++) ...[
                  if (j > i)
                    SizedBox(
                      width: perLine == 3
                          ? Dimens.spacing8
                          : Dimens.spacing16,
                    ),
                  Expanded(
                    child: j < cells.length
                        ? cells[j]
                        : const SizedBox.shrink(),
                  ),
                ],
              ],
            ),
          ],
        ],
      );
    }

    Widget row(CheckinRow r) {
      final title = _title(context, r);
      final days = r.countedDays;
      final counts = [
        if (r.loggedDays > 0 || r.avgKcal == null)
          s.checkinLogged(r.loggedDays, days),
        s.checkinWeighed(r.weighedDays, r.weighDays),
      ].join(' · ');
      final none = value('—', thin: true);
      final values = <Widget>[
        if (r.avgWeightKg == null)
          none
        else
          value(
            _weight(context, r.avgWeightKg!),
            thin: r.weightThin,
            sub: r.changeKg == null
                ? null
                : _change(context, r.changeKg!, r.changePct),
          ),
        if (r.avgKcal == null)
          none
        else
          value(
            '${number.format(EnergyDisplay.convert(context, r.avgKcal!).round())} '
            '${EnergyDisplay.unitLabel(context)}',
            thin: r.kcalThin,
            sub: s.trendsAvgPerDayLabel,
          ),
        if (r.avgProtein == null)
          none
        else
          value(
            '${r.avgProtein!.round()} g',
            thin: r.kcalThin,
            // "1.0 g/kg" is kept in one piece when the line breaks.
            sub: r.proteinPerKg == null
                ? s.proteinLabel
                : '${s.proteinLabel}${isNarrow(context) ? '\n' : ', '}'
                      '${widget.bodyWeightUnit == BodyWeightUnit.lb ? '${(r.proteinPerKg! / 2.20462).toStringAsFixed(2)}\u00a0g\u2060/\u2060lb' : '${r.proteinPerKg!.toStringAsFixed(1)}\u00a0g\u2060/\u2060kg'}',
          ),
        if (widget.trackSteps)
          r.avgSteps == null
              ? none
              : value(
                  formatSteps(context, r.avgSteps!),
                  thin: r.stepDays < checkinMinLoggedDays,
                  sub: s.checkinStepsSub,
                ),
      ];
      return Semantics(
        identifier: 'trends-checkin-row',
        container: true,
        child: InkWell(
          borderRadius: Dimens.borderRadiusM,
          onTap: _monthly ? null : () => _open(context, r, title),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: Dimens.spacing12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: AutoSizeText(
                        r.partial ? '$title · ${s.checkinSoFar}' : title,
                        maxLines: 1,
                        minFontSize: 9,
                        overflow: TextOverflow.ellipsis,
                        style: _rowTitle(
                          context,
                        )?.copyWith(fontWeight: FontWeight.w600),
                      ),
                    ),
                    if (!_monthly)
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 20,
                        color: palette.textMuted,
                      ),
                  ],
                ),
                Text(counts, style: _rowNote(context, palette)),
                const SizedBox(height: Dimens.spacing12),
                grid(values),
              ],
            ),
          ),
        ),
      );
    }

    return Semantics(
      identifier: 'trends-checkin',
      container: true,
      child: AppCard(
        padding: const EdgeInsets.all(Dimens.spacing20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // The switch goes to a line of its own when the two do not fit.
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: Dimens.spacing12,
              runSpacing: Dimens.spacing8,
              children: [
                Text(
                  _monthly ? s.checkinMonthlyTitle : s.checkinTitle,
                  style: text.titleMedium,
                ),
                Semantics(
                  identifier: 'trends-checkin-period',
                  child: SegmentedButton<bool>(
                    showSelectedIcon: false,
                    style: const ButtonStyle(
                      visualDensity: VisualDensity.compact,
                    ),
                    segments: [
                      ButtonSegment(
                        value: false,
                        label: Text(s.trendsWeeklyLabel, textAlign: TextAlign.center),
                      ),
                      ButtonSegment(
                        value: true,
                        label: Text(s.trendsMonthlyLabel, textAlign: TextAlign.center),
                      ),
                    ],
                    selected: {_monthly},
                    onSelectionChanged: (v) =>
                        setState(() => _monthly = v.first),
                  ),
                ),
              ],
            ),
            const SizedBox(height: Dimens.spacing8),
            if (rows.isEmpty)
              Text(s.checkinEmpty, style: _rowNote(context, palette))
            else ...[
              _SeeMore(
                identifier: 'trends-checkin-more',
                rows: [
                  for (final (i, r) in rows.indexed)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (i > 0) const Divider(height: 1),
                        row(r),
                      ],
                    ),
                ],
              ),
              const SizedBox(height: Dimens.spacing4),
              Text(s.checkinFadedNote, style: _rowNote(context, palette)),
            ],
          ],
        ),
      ),
    );
  }
}
