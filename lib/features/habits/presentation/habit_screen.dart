import 'package:auto_size_text/auto_size_text.dart';
// The page follows Loop Habit Tracker 2.3.1
// (https://github.com/iSoron/uhabits), GPL-3.0-or-later.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:opennutritracker/core/presentation/widgets/page_title.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:opennutritracker/core/presentation/widgets/confirm_dialog.dart';
import 'package:opennutritracker/features/habits/domain/habit.dart';
import 'package:opennutritracker/features/habits/domain/habit_list_prefs.dart';
import 'package:opennutritracker/features/habits/domain/habit_summary.dart';
import 'package:opennutritracker/features/habits/presentation/edit_habit_screen.dart';
import 'package:opennutritracker/features/habits/presentation/entry_dialogs.dart';
import 'package:opennutritracker/features/habits/presentation/habit_charts.dart';
import 'package:opennutritracker/features/habits/presentation/habit_style.dart';
import 'package:opennutritracker/features/habits/presentation/habits_cubit.dart';
import 'package:opennutritracker/features/habits/presentation/loop_theme.dart';

Future<void> openHabit(BuildContext context, String id) => Navigator.of(
  context,
).push(MaterialPageRoute<void>(builder: (_) => HabitScreen(habitId: id)));

/// Sets a day as the user's taps are set up: a toggle, or the dialog.
Future<void> tapHabitDay(
  BuildContext context,
  Habit habit,
  Day day, {
  bool long = false,
}) async {
  final cubit = context.read<HabitsCubit>();
  if (!habit.isNumerical && cubit.state.prefs.shortToggle != long) {
    unawaited(HapticFeedback.vibrate());
    await cubit.toggle(habit.id, day);
    return;
  }
  final entry = await showEntryDialog(
    context,
    habit: habit,
    day: day,
    entry: habit.entryOn(day, cubit.state.today),
    prefs: cubit.state.prefs,
  );
  if (entry != null) await cubit.setEntry(habit.id, day, entry);
}

class HabitScreen extends StatefulWidget {
  final String habitId;

  const HabitScreen({super.key, required this.habitId});

  @override
  State<HabitScreen> createState() => _HabitScreenState();
}

/// What the charts show, worked out once for a version of the habit.
class _Sums {
  final Habit habit;
  final Day today;
  final int first;
  final Bucket scoreBucket;
  final Bucket barBucket;

  _Sums(this.habit, this.today, this.first, this.scoreBucket, this.barBucket);

  bool fits(Habit h, Day t, int f, Bucket s, Bucket b) =>
      identical(h, habit) &&
      t == today &&
      f == first &&
      s == scoreBucket &&
      b == barBucket;

  late final scores = scoresBy(habit, scoreBucket, today, first);
  late final totals = totalsBy(habit, barBucket, today, first);
  late final targets = targetsOf(habit, today, first);
  late final frequency = weekdayFrequency(habit);
  late final best = habit.stats(today).best(10);
  late final count = totalCount(habit);
}

class _HabitScreenState extends State<HabitScreen> {
  String get habitId => widget.habitId;
  _Sums? _sums;

  _Sums _sumsFor(HabitsState state, Habit habit) {
    final prefs = state.prefs;
    final scoreBucket = Bucket.values[prefs.scoreBucket];
    // A yes or no day has no bar of its own.
    final barBucket = habit.isNumerical || prefs.barBucket > 0
        ? Bucket.values[prefs.barBucket]
        : Bucket.week;
    final known = _sums;
    final first = prefs.firstWeekday;
    if (known != null &&
        known.fits(habit, state.today, first, scoreBucket, barBucket)) {
      return known;
    }
    return _sums = _Sums(habit, state.today, first, scoreBucket, barBucket);
  }

  @override
  Widget build(BuildContext context) => BlocBuilder<HabitsCubit, HabitsState>(
    buildWhen: (a, b) =>
        a.today != b.today ||
        !identical(a.prefs, b.prefs) ||
        !identical(_find(a), _find(b)),
    builder: (context, state) {
      final habit = _find(state);
      // Deleted, or on its way off the screen.
      if (habit == null) return const Scaffold(body: SizedBox.shrink());
      return LoopTheme(
        builder: (context) => Scaffold(
          appBar: AppBar(
            title: PageTitle(habit.name),
            actions: _actions(context, habit),
          ),
          body: ListView(
            padding: const EdgeInsets.only(bottom: 24),
            children: _cards(context, state, habit),
          ),
        ),
      );
    },
  );

  Habit? _find(HabitsState state) =>
      state.habits.where((h) => h.id == habitId).firstOrNull;

  List<Widget> _actions(BuildContext context, Habit habit) {
    final cubit = context.read<HabitsCubit>();
    return [
      Semantics(
        identifier: 'habit-edit',
        child: IconButton(
          tooltip: 'Edit',
          icon: const Icon(Icons.edit_outlined),
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) =>
                  EditHabitScreen(type: habit.type, existing: habit),
            ),
          ),
        ),
      ),
      Semantics(
        identifier: 'habit-menu',
        child: PopupMenuButton<VoidCallback>(
          tooltip: 'More',
          onSelected: (run) => run(),
          itemBuilder: (_) => [
            PopupMenuItem(
              value: () =>
                  cubit.update(habit.copyWith(archived: !habit.archived)),
              child: Text(habit.archived ? 'Unarchive' : 'Archive'),
            ),
            PopupMenuItem(
              value: () => _delete(context, habit),
              child: const Text('Delete'),
            ),
          ],
        ),
      ),
    ];
  }

  Future<void> _delete(BuildContext context, Habit habit) async {
    final cubit = context.read<HabitsCubit>();
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final ok = await showConfirmDialog(
      context,
      title: 'Delete Habit?',
      content: 'Everything logged for it goes too.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!ok) return;
    navigator.pop();
    final gone = await cubit.delete({habit.id});
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: const Text('Habit deleted.'),
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () => cubit.restore(gone),
          ),
        ),
      );
  }

  List<Widget> _cards(BuildContext context, HabitsState state, Habit habit) {
    final cubit = context.read<HabitsCubit>();
    final prefs = state.prefs;
    final today = state.today;
    final first = prefs.firstWeekday;
    final color = habitColor(context, habit.color);
    final sums = _sumsFor(state, habit);
    return [
      _subtitle(context, habit, color),
      if (habit.description.isNotEmpty)
        _card(context, null, color, Text(habit.description), id: 'notes'),
      _card(
        context,
        'Overview',
        color,
        _overview(context, habit, today, color, sums.count),
      ),
      if (habit.isNumerical)
        _card(
          context,
          'Target',
          color,
          TargetChart(rows: sums.targets, color: color),
        ),
      _card(
        context,
        'Score',
        color,
        ScoreChart(values: sums.scores, bucket: sums.scoreBucket, color: color),
        trailing: _buckets(
          context,
          'habit-score-bucket',
          Bucket.values,
          sums.scoreBucket,
          (b) => cubit.setPrefs(prefs.copyWith(scoreBucket: b.index)),
        ),
      ),
      _card(
        context,
        'History',
        color,
        BarChart(values: sums.totals, bucket: sums.barBucket, color: color),
        trailing: _buckets(
          context,
          'habit-history-bucket',
          habit.isNumerical ? Bucket.values : Bucket.values.sublist(1),
          sums.barBucket,
          (b) => cubit.setPrefs(prefs.copyWith(barBucket: b.index)),
        ),
      ),
      _card(
        context,
        'Calendar',
        color,
        Column(
          children: [
            HabitCalendar(habit: habit, today: today, firstWeekday: first),
            Semantics(
              identifier: 'habit-calendar-edit',
              child: TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: LoopColors.of(context).contrast60,
                ),
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => LoopTheme(
                    builder: (_) => _CalendarDialog(habitId: habit.id),
                  ),
                ),
                child: const Text('Edit'),
              ),
            ),
          ],
        ),
        bottom: 0,
      ),
      if (sums.best.isNotEmpty)
        _card(
          context,
          'Best Streaks',
          color,
          StreakChart(streaks: sums.best, color: color),
        ),
      _card(
        context,
        'Frequency',
        color,
        FrequencyChart(
          frequency: sums.frequency,
          numerical: habit.isNumerical,
          today: today,
          firstWeekday: first,
          color: color,
        ),
      ),
    ];
  }

  Widget _card(
    BuildContext context,
    String? title,
    Color color,
    Widget child, {
    Widget? trailing,
    String? id,
    double bottom = 16,
  }) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
    child: Semantics(
      identifier:
          'habit-card-${id ?? title!.toLowerCase().replaceAll(' ', '-')}',
      container: true,
      explicitChildNodes: true,
      child: Material(
        color: LoopColors.of(context).card,
        shape: LoopColors.of(context).cardShape(),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: EdgeInsets.fromLTRB(16, 16, 12, bottom),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (title != null) ...[
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(
                          context,
                        ).textTheme.bodyLarge?.copyWith(color: color),
                      ),
                    ),
                    ?trailing,
                  ],
                ),
                const SizedBox(height: 12),
              ],
              child,
            ],
          ),
        ),
      ),
    ),
  );

  Widget _buckets(
    BuildContext context,
    String id,
    List<Bucket> choices,
    Bucket current,
    ValueChanged<Bucket> onPick,
  ) {
    final c = LoopColors.of(context);
    return Semantics(
      identifier: id,
      child: DropdownButton<Bucket>(
        value: current,
        isDense: true,
        underline: const SizedBox.shrink(),
        dropdownColor: c.contrast0,
        iconEnabledColor: c.contrast60,
        style: Theme.of(
          context,
        ).textTheme.bodyMedium?.copyWith(color: c.contrast60),
        items: [
          for (final b in choices)
            DropdownMenuItem(value: b, child: Text(bucketName(b))),
        ],
        onChanged: (b) {
          if (b != null) onPick(b);
        },
      ),
    );
  }

  Widget _subtitle(BuildContext context, Habit habit, Color color) {
    final c = LoopColors.of(context);
    final reminder = habit.reminder;
    Widget fact(String glyph, String text, [double size = 14]) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        GlyphText(glyph, color: c.contrast60, size: size),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            text,
            style: TextStyle(fontSize: 14, color: c.contrast60),
          ),
        ),
      ],
    );
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (habit.question.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                habit.question,
                style: TextStyle(fontSize: 16, color: color),
              ),
            ),
          Wrap(
            spacing: 16,
            runSpacing: 4,
            children: [
              if (habit.isNumerical)
                fact(
                  habit.targetType == TargetType.atLeast
                      ? HabitGlyph.up
                      : HabitGlyph.down,
                  '${shortNumber(habit.targetValue)} ${habit.unit}'.trim(),
                  16,
                ),
              fact(HabitGlyph.calendar, habit.frequency.label),
              fact(
                HabitGlyph.bell,
                reminder == null ? 'Off' : describeReminder(context, reminder),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _overview(
    BuildContext context,
    Habit habit,
    Day today,
    Color color,
    int count,
  ) {
    final c = LoopColors.of(context);
    final stats = habit.stats(today);
    final score = stats.score;
    // One size for all four, the one the longest of them needs.
    final sizes = AutoSizeGroup();
    Widget line(String text, Color ink) => AutoSizeText(
      text,
      group: sizes,
      maxLines: 1,
      minFontSize: 6,
      stepGranularity: 0.5,
      style: TextStyle(fontSize: 14, color: ink),
    );
    Widget number(String value, String label, [Color? ink]) => Expanded(
      flex: 4,
      child: Padding(
        padding: const EdgeInsetsDirectional.only(end: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [line(value, ink ?? color), line(label, c.contrast60)],
        ),
      ),
    );
    Widget change(int days, String label) {
      final diff = score - stats.scoreOn(today - days);
      return number(
        '${diff >= 0 ? '+' : '\u2212'}${(diff.abs() * 100).round()}%',
        label,
        diff >= 0 ? color : c.contrast60,
      );
    }

    return Row(
      children: [
        Expanded(
          flex: 5,
          child: Center(
            child: ScoreRing(
              score: score,
              color: color,
              size: 30,
              thickness: 5,
              exact: true,
            ),
          ),
        ),
        number('${(score * 100).round()}%', 'Score'),
        change(30, 'Month'),
        change(365, 'Year'),
        number('$count', 'Total'),
      ],
    );
  }
}

/// "8:30 AM, Mon, Wed" or "8:30 AM, Every Day".
String describeReminder(BuildContext context, HabitReminder r) {
  final time = TimeOfDay(hour: r.hour, minute: r.minute).format(context);
  return '$time, ${describeWeekdays(r.days)}';
}

class _CalendarDialog extends StatelessWidget {
  final String habitId;

  const _CalendarDialog({required this.habitId});

  @override
  Widget build(BuildContext context) => BlocBuilder<HabitsCubit, HabitsState>(
    builder: (context, state) {
      final habit = state.habits.where((h) => h.id == habitId).firstOrNull;
      if (habit == null) return const SizedBox.shrink();
      return Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 24),
        backgroundColor: LoopColors.of(context).card,
        constraints: const BoxConstraints(maxWidth: 800),
        child: HabitCalendar(
          habit: habit,
          today: state.today,
          firstWeekday: state.prefs.firstWeekday,
          height: 350,
          padding: 10,
          onDay: (day, {long = false}) =>
              tapHabitDay(context, habit, day, long: long),
        ),
      );
    },
  );
}
