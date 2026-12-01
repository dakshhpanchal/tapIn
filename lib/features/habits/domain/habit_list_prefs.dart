// Ported from Loop Habit Tracker 2.3.1 (https://github.com/iSoron/uhabits),
// copyright (C) Alinson Santos Xavier and contributors, GPL-3.0-or-later.

import 'package:opennutritracker/features/habits/domain/habit.dart';

enum HabitOrder {
  position,
  nameAsc,
  nameDesc,
  colorAsc,
  colorDesc,
  scoreDesc,
  scoreAsc,
  statusDesc,
  statusAsc;

  HabitOrder get reversed => switch (this) {
    position => position,
    nameAsc => nameDesc,
    nameDesc => nameAsc,
    colorAsc => colorDesc,
    colorDesc => colorAsc,
    scoreDesc => scoreAsc,
    scoreAsc => scoreDesc,
    statusDesc => statusAsc,
    statusAsc => statusDesc,
  };

  int compare(Habit a, Habit b, Day today) => switch (this) {
    position => a.position - b.position,
    nameAsc => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
    colorAsc => a.color - b.color,
    // Loop calls it descending, and lists the lowest score first.
    scoreDesc => a.stats(today).score.compareTo(b.stats(today).score),
    statusDesc => _status(a, b, today),
    nameDesc ||
    colorDesc ||
    scoreAsc ||
    statusAsc => reversed.compare(b, a, today),
  };

  static int _status(Habit a, Habit b, Day today) {
    final doneA = a.isCompletedOn(today);
    final doneB = b.isCompletedOn(today);
    if (doneA != doneB) return doneA ? -1 : 1;
    if (a.isNumerical != b.isNumerical) return a.isNumerical ? -1 : 1;
    return b.entryOn(today, today).value - a.entryOn(today, today).value;
  }
}

/// How the list is shown, and how it answers a tap.
class HabitListPrefs {
  final HabitOrder primary;
  final HabitOrder secondary;
  final bool showArchived;
  final bool showCompleted;

  /// A tap toggles and a long press opens the notes; off, the other way round.
  final bool shortToggle;
  final bool skipDays;
  final bool questionMarks;

  /// The newest day at the right instead of the left.
  final bool reverseDays;

  /// Monday is 1.
  final int firstWeekday;

  /// A day lasts until 3 in the morning.
  final bool extendDay;

  /// A reminder stays until it is answered.
  final bool stickyReminders;

  /// What Later on a reminder puts it off by.
  final int laterMinutes;

  /// How the score and history charts are grouped, by place in their menus.
  final int scoreBucket;
  final int barBucket;

  static const extraHours = 3;

  const HabitListPrefs({
    this.primary = HabitOrder.position,
    this.secondary = HabitOrder.nameAsc,
    this.showArchived = false,
    this.showCompleted = true,
    this.shortToggle = false,
    this.skipDays = false,
    this.questionMarks = false,
    this.reverseDays = false,
    this.firstWeekday = DateTime.monday,
    this.extendDay = false,
    this.stickyReminders = false,
    this.laterMinutes = 60,
    this.scoreBucket = 1,
    this.barBucket = 1,
  });

  /// Choosing the order in use turns it round.
  HabitListPrefs sortedBy(HabitOrder order) {
    if (order == HabitOrder.position) return copyWith(primary: order);
    if (primary == order) return copyWith(primary: order.reversed);
    return copyWith(
      primary: order,
      secondary: primary == order.reversed ? secondary : primary,
    );
  }

  bool matches(Habit habit, Day today) {
    if (!showArchived && habit.archived) return false;
    if (showCompleted) return true;
    return questionMarks
        ? !habit.isEnteredOn(today)
        : !habit.isCompletedOn(today);
  }

  /// The day it is at [now].
  Day dayAt(DateTime now) => dayOf(
    extendDay
        ? DateTime(now.year, now.month, now.day, now.hour - extraHours)
        : now,
  );

  /// When the day after [now]'s begins.
  DateTime nextDayAfter(DateTime now) {
    final start = extendDay ? extraHours : 0;
    final today = DateTime(now.year, now.month, now.day, start);
    return now.isBefore(today)
        ? today
        : DateTime(now.year, now.month, now.day + 1, start);
  }

  List<Habit> apply(List<Habit> habits, Day today) =>
      [
        for (final h in habits)
          if (matches(h, today)) h,
      ]..sort((a, b) {
        final first = primary.compare(a, b, today);
        if (first != 0) return first;
        final second = secondary.compare(a, b, today);
        return second != 0 ? second : a.position - b.position;
      });

  HabitListPrefs copyWith({
    HabitOrder? primary,
    HabitOrder? secondary,
    bool? showArchived,
    bool? showCompleted,
    bool? shortToggle,
    bool? skipDays,
    bool? questionMarks,
    bool? reverseDays,
    int? firstWeekday,
    bool? extendDay,
    bool? stickyReminders,
    int? laterMinutes,
    int? scoreBucket,
    int? barBucket,
  }) => HabitListPrefs(
    primary: primary ?? this.primary,
    secondary: secondary ?? this.secondary,
    showArchived: showArchived ?? this.showArchived,
    showCompleted: showCompleted ?? this.showCompleted,
    shortToggle: shortToggle ?? this.shortToggle,
    skipDays: skipDays ?? this.skipDays,
    questionMarks: questionMarks ?? this.questionMarks,
    reverseDays: reverseDays ?? this.reverseDays,
    firstWeekday: firstWeekday ?? this.firstWeekday,
    extendDay: extendDay ?? this.extendDay,
    stickyReminders: stickyReminders ?? this.stickyReminders,
    laterMinutes: laterMinutes ?? this.laterMinutes,
    scoreBucket: scoreBucket ?? this.scoreBucket,
    barBucket: barBucket ?? this.barBucket,
  );

  Map<String, dynamic> toJson() => {
    'primary': primary.name,
    'secondary': secondary.name,
    'showArchived': showArchived,
    'showCompleted': showCompleted,
    'shortToggle': shortToggle,
    'skipDays': skipDays,
    'questionMarks': questionMarks,
    'reverseDays': reverseDays,
    'firstWeekday': firstWeekday,
    'extendDay': extendDay,
    'stickyReminders': stickyReminders,
    'laterMinutes': laterMinutes,
    'scoreBucket': scoreBucket,
    'barBucket': barBucket,
  };

  factory HabitListPrefs.fromJson(Map<String, dynamic> j) {
    final orders = HabitOrder.values.asNameMap();
    bool flag(String key, {bool or = false}) => (j[key] as bool?) ?? or;
    return HabitListPrefs(
      primary: orders[j['primary']] ?? HabitOrder.position,
      secondary: orders[j['secondary']] ?? HabitOrder.nameAsc,
      showArchived: flag('showArchived'),
      showCompleted: flag('showCompleted', or: true),
      shortToggle: flag('shortToggle'),
      skipDays: flag('skipDays'),
      questionMarks: flag('questionMarks'),
      reverseDays: flag('reverseDays'),
      firstWeekday: ((j['firstWeekday'] as int?) ?? 1).clamp(1, 7),
      extendDay: flag('extendDay'),
      stickyReminders: flag('stickyReminders'),
      laterMinutes: ((j['laterMinutes'] as int?) ?? 60).clamp(15, 240),
      scoreBucket: ((j['scoreBucket'] as int?) ?? 1).clamp(0, 4),
      barBucket: ((j['barBucket'] as int?) ?? 1).clamp(0, 4),
    );
  }
}

const _weekdayNames = ['Sat', 'Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri'];

/// The weekdays of a [HabitReminder], whose bits start at Saturday.
String describeWeekdays(int days) => switch (days) {
  127 => 'Every Day',
  124 => 'Weekdays',
  3 => 'Weekends',
  _ => [
    // Read from Monday.
    for (final i in const [2, 3, 4, 5, 6, 0, 1])
      if (days & (1 << i) != 0) _weekdayNames[i],
  ].join(', '),
};

bool remindsOn(HabitReminder reminder, Day day) =>
    reminder.days & (1 << ((dateOf(day).weekday + 1) % 7)) != 0;
