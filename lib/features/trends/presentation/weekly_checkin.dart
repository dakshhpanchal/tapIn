import 'package:opennutritracker/core/domain/entity/weight_log_entity.dart';
import 'package:opennutritracker/core/utils/calc/weight_moving_average.dart';
import 'package:opennutritracker/features/trends/presentation/trends_calc.dart';

// The weekly check-in: weight, calories, protein and steps averaged per
// week or month, the weight's rate of change, and maintenance worked out
// from the logs. Flutter-free, so it is tested directly.

/// kcal in a kilogram of body weight, the usual working figure.
const kcalPerKg = 7700.0;

/// Below these, an average is shown faded: too few days to trust.
const checkinMinLoggedDays = 4;
const checkinMinWeighedDays = 3;

/// One week (or month) of the check-in.
class CheckinRow {
  final DateTime start;

  /// The period's own last day: Sunday, or the month's last day.
  final DateTime end;

  /// Still running: its last day is after the last finished day.
  final bool partial;

  final double? avgWeightKg;
  final int weighedDays;

  /// Against the previous period with a weight.
  final double? changeKg;
  final double? changePct;

  final double? avgKcal;
  final int loggedDays;
  final double? avgProtein;

  /// Protein per kg of this period's weight, or of the last one before it.
  final double? proteinPerKg;

  final double? avgSteps;
  final int stepDays;

  /// Grams of food a day, over the days that have any.
  final double? avgFoodGrams;

  /// Days in the period up to the last finished day: 7 for a past week.
  final int countedDays;

  /// Days in the period up to today, which a weigh-in counts.
  final int weighDays;

  const CheckinRow({
    required this.start,
    required this.end,
    required this.partial,
    required this.avgWeightKg,
    required this.weighedDays,
    required this.changeKg,
    required this.changePct,
    required this.avgKcal,
    required this.loggedDays,
    required this.avgProtein,
    required this.proteinPerKg,
    required this.avgSteps,
    required this.stepDays,
    this.avgFoodGrams,
    required this.countedDays,
    required this.weighDays,
  });

  bool get kcalThin => loggedDays < checkinMinLoggedDays;
  bool get weightThin => weighedDays < checkinMinWeighedDays;
}

DateTime _date(DateTime d) => DateTime(d.year, d.month, d.day);

/// The last weight of each day, by day.
Map<DateTime, double> dailyWeights(Iterable<WeightLogEntity> entries) {
  final sorted = entries.toList()..sort((a, b) => a.date.compareTo(b.date));
  return {for (final e in sorted) _date(e.date): e.weightKg};
}

/// The check-in, newest first. Food and steps count up to [lastDay] (the
/// last finished day); a weight counts up to [today], since a weigh-in is
/// done when it is logged.
List<CheckinRow> checkinRows({
  required Iterable<DaySample> days,
  required Iterable<WeightLogEntity> weights,
  Map<DateTime, int> stepsByDay = const {},
  Map<DateTime, int> foodGramsByDay = const {},
  required bool monthly,
  required DateTime lastDay,
  required DateTime today,
}) {
  final periodOf = monthly ? monthStartOf : weekStartOf;
  DateTime endOf(DateTime start) => monthly
      ? DateTime(start.year, start.month + 1, 0)
      : DateTime(start.year, start.month, start.day + 6);
  final last = _date(lastDay);
  final now = _date(today);

  final food = <DateTime, List<DaySample>>{};
  for (final s in days) {
    final d = _date(s.day);
    if (d.isAfter(last)) continue;
    food.putIfAbsent(periodOf(d), () => []).add(s);
  }
  final weight = <DateTime, List<double>>{};
  for (final MapEntry(key: d, value: kg) in dailyWeights(weights).entries) {
    if (d.isAfter(now)) continue;
    weight.putIfAbsent(periodOf(d), () => []).add(kg);
  }
  final steps = <DateTime, List<int>>{};
  for (final MapEntry(key: day, value: n) in stepsByDay.entries) {
    final d = _date(day);
    if (d.isAfter(last) || n <= 0) continue;
    steps.putIfAbsent(periodOf(d), () => []).add(n);
  }

  final grams = <DateTime, List<int>>{};
  for (final MapEntry(key: day, value: g) in foodGramsByDay.entries) {
    final d = _date(day);
    if (d.isAfter(last) || g <= 0) continue;
    grams.putIfAbsent(periodOf(d), () => []).add(g);
  }

  final starts = {...food.keys, ...weight.keys, ...steps.keys}.toList()
    ..sort();
  final rows = <CheckinRow>[];
  double? lastWeight;
  for (final start in starts) {
    final end = endOf(start);
    final kgs = weight[start];
    final avgKg = kgs == null ? null : kgs.reduce((a, b) => a + b) / kgs.length;
    final stats = food[start] == null ? null : periodStats(start, food[start]!);
    final stepList = steps[start];
    final gramList = grams[start];
    final weightForProtein = avgKg ?? lastWeight;
    final countedEnd = end.isAfter(last) ? last : end;
    final weighEnd = end.isAfter(now) ? now : end;
    int span(DateTime to) => to.isBefore(start)
        ? 0
        : DateTime.utc(
                to.year,
                to.month,
                to.day,
              ).difference(DateTime.utc(start.year, start.month, start.day))
              .inDays +
          1;
    rows.add(
      CheckinRow(
        start: start,
        end: end,
        partial: end.isAfter(last),
        avgWeightKg: avgKg,
        weighedDays: kgs?.length ?? 0,
        changeKg: avgKg == null || lastWeight == null
            ? null
            : avgKg - lastWeight,
        changePct: avgKg == null || lastWeight == null || lastWeight <= 0
            ? null
            : (avgKg - lastWeight) / lastWeight * 100,
        avgKcal: stats?.avgKcal,
        loggedDays: stats?.loggedDays ?? 0,
        avgProtein: stats?.avgProtein,
        proteinPerKg:
            stats == null || weightForProtein == null || weightForProtein <= 0
            ? null
            : stats.avgProtein / weightForProtein,
        avgSteps: stepList == null
            ? null
            : stepList.reduce((a, b) => a + b) / stepList.length,
        stepDays: stepList?.length ?? 0,
        avgFoodGrams: gramList == null
            ? null
            : gramList.reduce((a, b) => a + b) / gramList.length,
        countedDays: span(countedEnd),
        weighDays: span(weighEnd),
      ),
    );
    if (avgKg != null) lastWeight = avgKg;
  }
  return rows.reversed.toList();
}

/// The 7-day average weight on each day it was weighed.
List<({DateTime date, double kg})> trendWeights(
  Iterable<WeightLogEntity> entries,
) {
  final daily = dailyWeights(entries);
  final points = const WeightMovingAverage().compute([
    for (final MapEntry(key: d, value: kg) in daily.entries)
      WeightLogEntity(date: d, weightKg: kg),
  ], minSamples: 1);
  return [for (final p in points) (date: _date(p.date), kg: p.weightKg)];
}

/// Least-squares slope of the 7-day average over the 4 weeks to [today]:
/// kg a week and percent of body weight a week. Null until there are 6
/// weigh-ins over at least 14 days in those weeks.
({double kgPerWeek, double pctPerWeek, double trendKg})? weightRate(
  Iterable<WeightLogEntity> entries,
  DateTime today, {
  int windowDays = 28,
  int minWeighIns = 6,
  int minSpanDays = 14,
}) {
  final end = _date(today);
  final start = DateTime(end.year, end.month, end.day - (windowDays - 1));
  bool inWindow(DateTime d) => !d.isBefore(start) && !d.isAfter(end);
  final raw = dailyWeights(entries).keys.where(inWindow).toList()..sort();
  if (raw.length < minWeighIns) return null;
  if (_daysBetween(raw.first, raw.last) < minSpanDays) return null;
  final points = trendWeights(entries).where((p) => inWindow(p.date)).toList();
  final fit = weightProjection(points, null);
  if (fit == null) return null;
  final trendKg = points.last.kg;
  return (
    kgPerWeek: fit.ratePerWeek,
    pctPerWeek: trendKg <= 0 ? 0 : fit.ratePerWeek / trendKg * 100,
    trendKg: trendKg,
  );
}

int _daysBetween(DateTime a, DateTime b) => DateTime.utc(
  b.year,
  b.month,
  b.day,
).difference(DateTime.utc(a.year, a.month, a.day)).inDays;

/// Maintenance from the logs: the average intake, less what the change in
/// the 7-day average weight says was stored or burned, over the 4 weeks to
/// [lastDay]. Needs 14 logged days of at least 1,000 kcal and a trend
/// weight near both ends of the weeks.
typedef MaintenanceEstimate = ({
  double kcal,
  int loggedDays,
  double avgIntake,
  double avgGoal,
  double weightChangeKg,
  int spanDays,
});

/// What [estimateMaintenance] needs that is missing, for the hint.
typedef MaintenanceShortfall = ({int moreLoggedDays, bool needsWeights});

const maintenanceWindowDays = 28;
const maintenanceMinLoggedDays = 14;
const maintenanceMinDayKcal = 1000.0;

({MaintenanceEstimate? estimate, MaintenanceShortfall shortfall})
estimateMaintenance({
  required Iterable<DaySample> days,
  required Iterable<WeightLogEntity> weights,
  required DateTime lastDay,
  DateTime? from,
}) {
  final end = _date(lastDay);
  final windowStart = DateTime(
    end.year,
    end.month,
    end.day - (maintenanceWindowDays - 1),
  );
  // Nothing before [from] counts: not the food, and not the weigh-ins,
  // which may be off another scale.
  final first = from == null ? null : _date(from);
  final start = first != null && first.isAfter(windowStart)
      ? first
      : windowStart;
  if (first != null) {
    weights = [
      for (final w in weights)
        if (!_date(w.date).isBefore(first)) w,
    ];
  }
  bool inWindow(DateTime d) => !d.isBefore(start) && !d.isAfter(end);
  final logged = [
    for (final s in days)
      if (inWindow(_date(s.day)) && s.kcal >= maintenanceMinDayKcal) s,
  ];
  final trend = trendWeights(weights);
  ({DateTime date, double kg})? near(DateTime target) {
    ({DateTime date, double kg})? best;
    var bestGap = 4;
    for (final p in trend) {
      final gap = _daysBetween(p.date, target).abs();
      if (gap < bestGap) {
        best = p;
        bestGap = gap;
      }
    }
    return best;
  }

  final a = near(start);
  final b = near(end);
  final span = a == null || b == null ? 0 : _daysBetween(a.date, b.date);
  final weightsOk = a != null && b != null && span >= 14;
  final shortfall = (
    moreLoggedDays: (maintenanceMinLoggedDays - logged.length).clamp(0, 28),
    needsWeights: !weightsOk,
  );
  if (logged.length < maintenanceMinLoggedDays || !weightsOk) {
    return (estimate: null, shortfall: shortfall);
  }
  double avg(double Function(DaySample) f) =>
      logged.map(f).reduce((x, y) => x + y) / logged.length;
  final intake = avg((s) => s.kcal);
  final change = b.kg - a.kg;
  final kcal = intake - kcalPerKg * change / span;
  return (
    estimate: (
      kcal: (kcal / 10).round() * 10.0,
      loggedDays: logged.length,
      avgIntake: intake,
      avgGoal: avg((s) => s.goal),
      weightChangeKg: change,
      spanDays: span,
    ),
    shortfall: shortfall,
  );
}

/// The most a suggestion moves the goal in one go, and the least worth
/// suggesting.
const maxKcalSuggestion = 150.0;
const minKcalSuggestion = 100.0;

/// What the daily goal should be: the measured maintenance, plus the
/// [plannedDailyChange] the goal settings make from the formula's.
double neededKcalGoal({
  required MaintenanceEstimate estimate,
  required double plannedDailyChange,
}) => estimate.kcal + plannedDailyChange;

/// How much to move the [currentGoal] (without activities) to the goal the
/// plan needs. The change is added to the goal as it is now, so it is
/// measured from it, not from the goals of the weeks behind. Null when it
/// is close enough, or a change was applied in the last 7 days.
double? suggestKcalChange({
  required MaintenanceEstimate estimate,
  required double plannedDailyChange,
  required double currentGoal,
  DateTime? lastApplied,
  required DateTime now,
}) {
  if (lastApplied != null && now.difference(lastApplied).inDays < 7) {
    return null;
  }
  final diff =
      neededKcalGoal(
        estimate: estimate,
        plannedDailyChange: plannedDailyChange,
      ) -
      currentGoal;
  if (diff.abs() < minKcalSuggestion) return null;
  final capped = diff.clamp(-maxKcalSuggestion, maxKcalSuggestion);
  return (capped / 10).round() * 10.0;
}
