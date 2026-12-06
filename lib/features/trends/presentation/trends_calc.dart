import 'package:intl/intl.dart';

// Pure helpers behind the Trends cards — kept Flutter-free so they can be
// unit-tested directly. The presentation layer decides what's "on track"
// (it needs theme colours) and hands the resulting date set in here.

/// The last day Trends counts: yesterday. Today is still being logged, so a
/// half-filled day would drag the averages, the streak and the charts down;
/// it joins the numbers once it is over.
DateTime trendsEndDay([DateTime? now]) {
  // The day as the Diary counts it: with a day that starts at 4 AM, 2 AM is
  // still the day before.
  final n = (now ?? DateTime.now()).subtract(
    Duration(minutes: trendsDayStartMinutes),
  );
  return DateTime(n.year, n.month, n.day - 1);
}

/// When the Diary's day starts, in minutes after midnight; set from Settings
/// each time Trends loads.
int trendsDayStartMinutes = 0;

/// Current and longest run of on-track days within [windowStart]..[today]
/// (both date-only, inclusive). A day not present in [onTrackDays] — whether
/// off-track or simply untracked — breaks the run. [current] counts the run
/// ending at [today]; if today isn't on track it's 0.
({int current, int longest}) streakStats(
  Set<DateTime> onTrackDays,
  DateTime windowStart,
  DateTime today,
) {
  final total = today.difference(windowStart).inDays;
  if (total < 0) return (current: 0, longest: 0);

  var longest = 0;
  var run = 0;
  for (var i = 0; i <= total; i++) {
    final day = DateTime(windowStart.year, windowStart.month, windowStart.day + i);
    if (onTrackDays.contains(day)) {
      run++;
      if (run > longest) longest = run;
    } else {
      run = 0;
    }
  }

  var current = 0;
  for (var i = 0; i <= total; i++) {
    final day = DateTime(today.year, today.month, today.day - i);
    if (onTrackDays.contains(day)) {
      current++;
    } else {
      break;
    }
  }

  return (current: current, longest: longest);
}

/// Linear trend through weight [points] (sorted ascending by date), returning
/// the weekly rate of change and, when a [targetKg] is set and the trend moves
/// toward it, a whole-week estimate of when it'll be reached.
///
/// Returns null when there's too little data (fewer than two points) to draw a
/// line. [weeksToTarget] is null when there's no target, the weight is flat, or
/// the trend is moving away from the target (so we don't promise a date the
/// user isn't heading for).
({double ratePerWeek, int? weeksToTarget})? weightProjection(
  List<({DateTime date, double kg})> points,
  double? targetKg,
) {
  if (points.length < 2) return null;

  final first = points.first.date;
  final xs = [
    for (final p in points) p.date.difference(first).inDays.toDouble(),
  ];
  final ys = [for (final p in points) p.kg];
  final n = points.length;
  final meanX = xs.reduce((a, b) => a + b) / n;
  final meanY = ys.reduce((a, b) => a + b) / n;

  var numerator = 0.0;
  var denominator = 0.0;
  for (var i = 0; i < n; i++) {
    numerator += (xs[i] - meanX) * (ys[i] - meanY);
    denominator += (xs[i] - meanX) * (xs[i] - meanX);
  }
  final slopePerDay = denominator == 0 ? 0.0 : numerator / denominator;
  final ratePerWeek = slopePerDay * 7;

  int? weeksToTarget;
  if (targetKg != null && slopePerDay.abs() > 1e-6) {
    final current = ys.last;
    final daysToTarget = (targetKg - current) / slopePerDay;
    // Only project when heading toward the target and within a sane horizon.
    if (daysToTarget > 0 && daysToTarget < 3650) {
      weeksToTarget = (daysToTarget / 7).ceil();
    }
  }

  return (ratePerWeek: ratePerWeek, weeksToTarget: weeksToTarget);
}

/// One tracked day reduced to the numbers the Trends averages need.
typedef DaySample = ({
  DateTime day,
  double kcal,
  double goal,
  double carbs,
  double fat,
  double protein,
});

/// Averages over the logged days of one period (a week, a month, or the
/// whole window). Untracked days are left out rather than counted as 0, so a
/// day without logging doesn't drag the average down.
typedef PeriodStats = ({
  DateTime start,
  int loggedDays,
  double avgKcal,
  double avgGoal,
  double avgCarbs,
  double avgFat,
  double avgProtein,

  /// The average of each logged day's intake minus that day's own goal, so
  /// a goal that changed within the period is compared day by day.
  double avgDiff,
  int onTarget,
  int under,
  int over,
});

/// How far a day may land from its own goal and still be on target.
const onTargetTolerance = 0.10;

enum DayVerdict { under, onTarget, over }

/// Whether a logged day hit its own goal; null for a day not logged or
/// without a goal.
DayVerdict? verdictOf(DaySample s) {
  if (!isLoggedDay(s) || s.goal <= 0) return null;
  final diff = s.kcal - s.goal;
  if (diff.abs() <= s.goal * onTargetTolerance) return DayVerdict.onTarget;
  return diff < 0 ? DayVerdict.under : DayVerdict.over;
}

/// A day counts as logged once any energy was tracked on it.
bool isLoggedDay(DaySample s) => s.kcal > 0;

DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

/// Monday of the week containing [d].
DateTime weekStartOf(DateTime d) =>
    DateTime(d.year, d.month, d.day - (d.weekday - DateTime.monday));

DateTime monthStartOf(DateTime d) => DateTime(d.year, d.month);

/// Averages the logged days in [samples], or null when none were logged.
PeriodStats? periodStats(DateTime start, Iterable<DaySample> samples) {
  final logged = samples.where(isLoggedDay).toList();
  if (logged.isEmpty) return null;
  double avg(double Function(DaySample) f) =>
      logged.map(f).reduce((a, b) => a + b) / logged.length;
  final withGoal = logged.where((s) => s.goal > 0).toList();
  final verdicts = [for (final s in logged) ?verdictOf(s)];
  int count(DayVerdict v) => verdicts.where((x) => x == v).length;
  return (
    start: start,
    loggedDays: logged.length,
    avgKcal: avg((s) => s.kcal),
    avgGoal: avg((s) => s.goal),
    avgCarbs: avg((s) => s.carbs),
    avgFat: avg((s) => s.fat),
    avgProtein: avg((s) => s.protein),
    avgDiff: withGoal.isEmpty
        ? 0.0
        : withGoal.map((s) => s.kcal - s.goal).reduce((a, b) => a + b) /
              withGoal.length,
    onTarget: count(DayVerdict.onTarget),
    under: count(DayVerdict.under),
    over: count(DayVerdict.over),
  );
}

/// Groups [samples] by [periodStartOf] and averages each group, oldest first.
/// Periods without a logged day are omitted.
List<PeriodStats> groupedStats(
  Iterable<DaySample> samples,
  DateTime Function(DateTime) periodStartOf,
) {
  final groups = <DateTime, List<DaySample>>{};
  for (final s in samples) {
    groups.putIfAbsent(periodStartOf(_dateOnly(s.day)), () => []).add(s);
  }
  final starts = groups.keys.toList()..sort();
  return [
    for (final start in starts)
      ?periodStats(start, groups[start]!),
  ];
}

/// Share of logged days whose energy landed within [tolerance] of the goal.
/// Null when there are no logged days with a goal.
double? adherence(Iterable<DaySample> samples) {
  final verdicts = [for (final s in samples) ?verdictOf(s)];
  if (verdicts.isEmpty) return null;
  return verdicts.where((v) => v == DayVerdict.onTarget).length /
      verdicts.length;
}

/// "Oct 14 – Nov 10", or a single date when both ends are the same day. The
/// year is added whenever an end is not in the year of [now], so a window that
/// reaches back past New Year still reads clearly.
String formatDateRange(
  DateTime start,
  DateTime end,
  String locale, {
  DateTime? now,
}) {
  final thisYear = (now ?? DateTime.now()).year;
  final withYear = start.year != thisYear || end.year != thisYear;
  final fmt = withYear ? DateFormat.yMMMd(locale) : DateFormat.MMMd(locale);
  final a = fmt.format(start);
  final b = fmt.format(end);
  return a == b ? a : '$a – $b';
}

/// The first and last day a period actually covers: its own span (a week, or a
/// month) cut to the Trends window, so a partly covered first or last period
/// shows only the days that were counted.
({DateTime start, DateTime end}) periodSpan(
  DateTime periodStart,
  bool monthly,
  DateTime windowStart,
  DateTime windowEnd,
) {
  final naturalEnd = monthly
      ? DateTime(periodStart.year, periodStart.month + 1, 0)
      : DateTime(periodStart.year, periodStart.month, periodStart.day + 6);
  final start = periodStart.isBefore(windowStart) ? windowStart : periodStart;
  final end = naturalEnd.isAfter(windowEnd) ? windowEnd : naturalEnd;
  return (start: start, end: end);
}

/// The average of the weights logged on [today] and the six days before it,
/// with how many there were; null when none were.
({double averageKg, int count})? lastSevenDaysWeight(
  Iterable<({DateTime date, double kg})> entries,
  DateTime today,
) {
  final end = DateTime(today.year, today.month, today.day);
  final start = DateTime(end.year, end.month, end.day - 6);
  final byDay = <DateTime, double>{};
  for (final e in entries) {
    final day = DateTime(e.date.year, e.date.month, e.date.day);
    if (!day.isBefore(start) && !day.isAfter(end)) byDay[day] = e.kg;
  }
  if (byDay.isEmpty) return null;
  return (
    averageKg: byDay.values.reduce((a, b) => a + b) / byDay.length,
    count: byDay.length,
  );
}
