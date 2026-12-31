// Ported from Loop Habit Tracker 2.3.1 (https://github.com/iSoron/uhabits),
// copyright (C) Alinson Santos Xavier and contributors, GPL-3.0-or-later.

import 'dart:convert';

import 'package:opennutritracker/features/habits/domain/habit_engine.dart';

/// A calendar day as a count of days, so arithmetic never meets a clock
/// change.
typedef Day = int;

Day dayOf(DateTime date) =>
    DateTime.utc(date.year, date.month, date.day).millisecondsSinceEpoch ~/
    Duration.millisecondsPerDay;

/// Midnight UTC of [day]: for its year, month, day and weekday only.
DateTime dateOf(Day day) => DateTime.fromMillisecondsSinceEpoch(
  day * Duration.millisecondsPerDay,
  isUtc: true,
);

enum HabitType { yesNo, numerical }

enum TargetType { atLeast, atMost }

/// What a day can hold. A measurable habit holds thousandths instead (1.5 km
/// is 1500), with [skip] and [unknown] meaning the same.
abstract final class EntryValue {
  static const unknown = -1;
  static const no = 0;

  /// Not done, and not needed: the frequency was met by other days.
  static const yesAuto = 1;
  static const yesManual = 2;
  static const skip = 3;

  static int nextToggle(
    int value, {
    required bool skipDays,
    required bool questionMarks,
  }) => switch (value) {
    yesAuto => yesManual,
    yesManual => skipDays ? skip : no,
    skip => no,
    no => questionMarks ? unknown : yesManual,
    _ => yesManual,
  };
}

class HabitEntry {
  final int value;
  final String notes;

  const HabitEntry(this.value, [this.notes = '']);

  static const none = HabitEntry(EntryValue.unknown);

  bool get isEmpty => value == EntryValue.unknown && notes.isEmpty;

  @override
  bool operator ==(Object other) =>
      other is HabitEntry && other.value == value && other.notes == notes;

  @override
  int get hashCode => Object.hash(value, notes);

  @override
  String toString() => 'HabitEntry($value, $notes)';
}

/// [numerator] times in [denominator] days.
class HabitFrequency {
  final int numerator;
  final int denominator;

  const HabitFrequency._(this.numerator, this.denominator);

  factory HabitFrequency(int numerator, int denominator) =>
      numerator == denominator
      ? daily
      : HabitFrequency._(numerator, denominator);

  static const daily = HabitFrequency._(1, 1);
  static const weekly = HabitFrequency._(1, 7);

  double get perDay => numerator / denominator;

  String get label {
    final monthly = denominator == 30 || denominator == 31;
    if (numerator == 1 && monthly) return 'Every Month';
    if (monthly) return '$numerator Times per Month';
    if (numerator == 1 && denominator == 1) return 'Every Day';
    if (numerator == 1 && denominator == 7) return 'Every Week';
    if (numerator == 1) return 'Every $denominator Days';
    if (denominator == 7) return '$numerator Times per Week';
    return '$numerator Times in $denominator Days';
  }

  @override
  bool operator ==(Object other) =>
      other is HabitFrequency &&
      other.numerator == numerator &&
      other.denominator == denominator;

  @override
  int get hashCode => Object.hash(numerator, denominator);
}

/// When to remind. [days] is a bit per weekday, Saturday first, as in Loop.
/// A goal the habit had up to and including [until]. Days after it, up to
/// the next earlier goal's [until], keep the next one; the habit's own
/// frequency and target hold after the last.
class HabitGoal {
  final Day until;
  final HabitFrequency frequency;

  /// For a measurable habit; 0 for a yes-or-no one.
  final double target;

  const HabitGoal(this.until, this.frequency, [this.target = 0]);

  bool sameGoal(HabitFrequency f, double t) => frequency == f && target == t;

  List<Object> toJson() => [
    until,
    frequency.numerator,
    frequency.denominator,
    target,
  ];

  static HabitGoal fromJson(List<dynamic> j) => HabitGoal(
    j[0] as int,
    HabitFrequency(j[1] as int, j[2] as int),
    (j[3] as num).toDouble(),
  );

  @override
  bool operator ==(Object other) =>
      other is HabitGoal &&
      other.until == until &&
      other.frequency == frequency &&
      other.target == target;

  @override
  int get hashCode => Object.hash(until, frequency, target);

  @override
  String toString() => 'HabitGoal($until, $frequency, $target)';
}

class HabitReminder {
  final int hour;
  final int minute;
  final int days;

  const HabitReminder(this.hour, this.minute, [this.days = 127]);

  Map<String, dynamic> toJson() => {'h': hour, 'm': minute, 'd': days};

  factory HabitReminder.fromJson(Map<String, dynamic> j) =>
      HabitReminder(j['h'] as int, j['m'] as int, (j['d'] as int?) ?? 127);
}

class Habit {
  final String id;
  final String name;
  final String question;
  final String description;
  final int color;
  final HabitType type;
  final HabitFrequency frequency;
  final TargetType targetType;
  final double targetValue;
  final String unit;
  final int position;
  final bool archived;
  final HabitReminder? reminder;

  /// What was entered, by day. What follows from it is in [stats].
  final Map<Day, HabitEntry> entries;

  /// The goals it had before [frequency] and [targetValue], oldest first,
  /// so a change of goal does not rewrite the days before it.
  final List<HabitGoal> pastGoals;

  Habit({
    required this.id,
    required this.name,
    this.question = '',
    this.description = '',
    this.color = 8,
    this.type = HabitType.yesNo,
    this.frequency = HabitFrequency.daily,
    this.targetType = TargetType.atLeast,
    this.targetValue = 0,
    this.unit = '',
    this.position = 0,
    this.archived = false,
    this.reminder,
    this.entries = const {},
    List<HabitGoal> pastGoals = const [],
  }) : pastGoals = _tidy(pastGoals, frequency, targetValue);

  /// Oldest first, one per day, and none that just repeats the goal after
  /// it.
  static List<HabitGoal> _tidy(
    List<HabitGoal> goals,
    HabitFrequency frequency,
    double target,
  ) {
    if (goals.isEmpty) return const [];
    final byDay = {for (final g in goals) g.until: g};
    final sorted = byDay.values.toList()
      ..sort((a, b) => a.until - b.until);
    final out = <HabitGoal>[];
    for (var i = 0; i < sorted.length; i++) {
      final g = sorted[i];
      final next = i + 1 < sorted.length ? sorted[i + 1] : null;
      final same = next == null
          ? g.sameGoal(frequency, target)
          : g.sameGoal(next.frequency, next.target);
      if (!same) out.add(g);
    }
    return List.unmodifiable(out);
  }

  /// The first day anything was entered, or null for a habit just made.
  late final Day? firstDay = () {
    Day? first;
    for (final e in entries.entries) {
      if (e.value.value == EntryValue.unknown) continue;
      if (first == null || e.key < first) first = e.key;
    }
    return first;
  }();

  /// Whether an empty [day] was missed: today is not over, and a day before
  /// the habit was kept is nobody's miss.
  bool missedOn(Day day, Day today) {
    final first = firstDay;
    return first != null && day >= first && day < today;
  }

  /// The frequency the habit had on [day].
  HabitFrequency frequencyOn(Day day) {
    for (final g in pastGoals) {
      if (day <= g.until) return g.frequency;
    }
    return frequency;
  }

  /// The target the habit had on [day].
  double targetOn(Day day) {
    for (final g in pastGoals) {
      if (day <= g.until) return g.target;
    }
    return targetValue;
  }

  /// This habit with a new goal from [start] on; the days before keep the
  /// goal they had. A null [start] puts the new goal on every day.
  Habit withGoalFrom(
    Day? start, {
    required HabitFrequency frequency,
    required double target,
  }) {
    if (start == null) {
      return copyWith(
        frequency: frequency,
        targetValue: target,
        pastGoals: const [],
      );
    }
    final before = start - 1;
    return copyWith(
      frequency: frequency,
      targetValue: target,
      pastGoals: [
        for (final g in pastGoals)
          if (g.until < before) g,
        HabitGoal(before, frequencyOn(before), targetOn(before)),
      ],
    );
  }

  bool get isNumerical => type == HabitType.numerical;

  HabitStats? _stats;

  /// Worked out once per day for this version of the habit.
  HabitStats stats(Day today) {
    final known = _stats;
    if (known != null && known.today == today) return known;
    return _stats = HabitStats.of(this, today);
  }

  HabitEntry entryOn(Day day, Day today) =>
      stats(today).computed[day] ?? HabitEntry.none;

  bool isCompletedOn(Day today) {
    final value = entryOn(today, today).value;
    if (!isNumerical) {
      return value != EntryValue.no && value != EntryValue.unknown;
    }
    return targetType == TargetType.atLeast && value / 1000 >= targetOn(today);
  }

  bool isEnteredOn(Day today) =>
      entryOn(today, today).value != EntryValue.unknown;

  Habit withEntry(Day day, HabitEntry entry) => copyWith(
    entries: entry.isEmpty
        ? ({...entries}..remove(day))
        : {...entries, day: entry},
  );

  Habit copyWith({
    String? name,
    String? question,
    String? description,
    int? color,
    HabitFrequency? frequency,
    TargetType? targetType,
    double? targetValue,
    String? unit,
    int? position,
    bool? archived,
    HabitReminder? reminder,
    bool clearReminder = false,
    Map<Day, HabitEntry>? entries,
    List<HabitGoal>? pastGoals,
  }) => Habit(
    id: id,
    name: name ?? this.name,
    question: question ?? this.question,
    description: description ?? this.description,
    color: color ?? this.color,
    type: type,
    frequency: frequency ?? this.frequency,
    targetType: targetType ?? this.targetType,
    targetValue: targetValue ?? this.targetValue,
    unit: unit ?? this.unit,
    position: position ?? this.position,
    archived: archived ?? this.archived,
    reminder: clearReminder ? null : reminder ?? this.reminder,
    entries: entries ?? this.entries,
    pastGoals: pastGoals ?? this.pastGoals,
  );

  String encode() => jsonEncode({
    'id': id,
    'name': name,
    'question': question,
    'description': description,
    'color': color,
    'type': type.name,
    'num': frequency.numerator,
    'den': frequency.denominator,
    'targetType': targetType.name,
    'target': targetValue,
    'unit': unit,
    'position': position,
    'archived': archived,
    'reminder': ?reminder?.toJson(),
    if (pastGoals.isNotEmpty) 'past': [for (final g in pastGoals) g.toJson()],
    'entries': {
      for (final e in entries.entries)
        '${e.key}': e.value.notes.isEmpty
            ? e.value.value
            : [e.value.value, e.value.notes],
    },
  });

  factory Habit.decode(String raw) {
    final j = jsonDecode(raw) as Map<String, dynamic>;
    return Habit(
      id: j['id'] as String,
      name: j['name'] as String,
      question: (j['question'] as String?) ?? '',
      description: (j['description'] as String?) ?? '',
      color: (j['color'] as int?) ?? 8,
      type: HabitType.values.asNameMap()[j['type']] ?? HabitType.yesNo,
      frequency: HabitFrequency(
        (j['num'] as int?) ?? 1,
        (j['den'] as int?) ?? 1,
      ),
      targetType:
          TargetType.values.asNameMap()[j['targetType']] ?? TargetType.atLeast,
      targetValue: (j['target'] as num?)?.toDouble() ?? 0,
      unit: (j['unit'] as String?) ?? '',
      position: (j['position'] as int?) ?? 0,
      archived: (j['archived'] as bool?) ?? false,
      reminder: switch (j['reminder']) {
        final Map<String, dynamic> r => HabitReminder.fromJson(r),
        _ => null,
      },
      pastGoals: [
        for (final g in (j['past'] as List<dynamic>?) ?? const [])
          HabitGoal.fromJson(g as List<dynamic>),
      ],
      entries: {
        for (final e
            in ((j['entries'] as Map<String, dynamic>?) ?? const {}).entries)
          int.parse(e.key): switch (e.value) {
            final List<dynamic> l => HabitEntry(l[0] as int, l[1] as String),
            final v => HabitEntry(v as int),
          },
      },
    );
  }
}
