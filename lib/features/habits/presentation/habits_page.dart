// The layout and behaviour follow Loop Habit Tracker 2.3.1
// (https://github.com/iSoron/uhabits), GPL-3.0-or-later.

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:opennutritracker/core/presentation/widgets/page_title.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'package:opennutritracker/core/presentation/widgets/confirm_dialog.dart';
import 'package:opennutritracker/core/presentation/widgets/empty_hint.dart';
import 'package:opennutritracker/core/presentation/widgets/main_appbar.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/features/habits/domain/habit.dart';
import 'package:opennutritracker/features/habits/domain/habit_list_prefs.dart';
import 'package:opennutritracker/features/habits/presentation/confetti.dart';
import 'package:opennutritracker/features/habits/presentation/edit_habit_screen.dart';
import 'package:opennutritracker/features/habits/presentation/entry_dialogs.dart';
import 'package:opennutritracker/features/habits/presentation/habit_cell.dart';
import 'package:opennutritracker/features/habits/presentation/habit_files.dart';
import 'package:opennutritracker/features/habits/presentation/habit_screen.dart';
import 'package:opennutritracker/features/habits/presentation/habit_settings_screen.dart';
import 'package:opennutritracker/features/habits/presentation/habit_style.dart';
import 'package:opennutritracker/features/habits/presentation/habits_cubit.dart';
import 'package:opennutritracker/features/habits/presentation/loop_theme.dart';

class HabitsAppbar extends StatelessWidget implements PreferredSizeWidget {
  const HabitsAppbar({super.key});

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return LoopTheme(
      // You keeps the app's colour.
      builder: (context) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: Theme.of(context).colorScheme.copyWith(primary: accent),
        ),
        child: Builder(builder: _bar),
      ),
    );
  }

  Widget _bar(BuildContext context) => BlocBuilder<HabitsCubit, HabitsState>(
    builder: (context, state) => state.selected.isEmpty
        ? MainAppbar(
            title: 'Habits',
            icon: const Icon(Icons.task_alt_rounded),
            actions: _actions(context, state),
          )
        : _selectionBar(context, state),
  );

  List<Widget> _actions(BuildContext context, HabitsState state) {
    final cubit = context.read<HabitsCubit>();
    final prefs = state.prefs;
    return [
      Semantics(
        identifier: 'habits-add',
        child: IconButton(
          tooltip: 'Add Habit',
          icon: const Icon(Icons.add_rounded),
          onPressed: () => addHabit(context),
        ),
      ),
      Semantics(
        identifier: 'habits-filter',
        child: PopupMenuButton<VoidCallback>(
          tooltip: 'Filter and Sort',
          icon: const Icon(Icons.filter_list_rounded),
          onSelected: (run) => run(),
          itemBuilder: (_) => [
            CheckedPopupMenuItem(
              checked: !prefs.showArchived,
              value: () => cubit.setPrefs(
                prefs.copyWith(showArchived: !prefs.showArchived),
              ),
              child: const Text('Hide Archived'),
            ),
            CheckedPopupMenuItem(
              checked: !prefs.showCompleted,
              value: () => cubit.setPrefs(
                prefs.copyWith(showCompleted: !prefs.showCompleted),
              ),
              child: Text(
                prefs.questionMarks ? 'Hide Entered' : 'Hide Completed',
              ),
            ),
            const PopupMenuDivider(),
            for (final (order, label) in const [
              (HabitOrder.position, 'Sort Manually'),
              (HabitOrder.nameAsc, 'Sort by Name'),
              (HabitOrder.colorAsc, 'Sort by Colour'),
              (HabitOrder.scoreDesc, 'Sort by Score'),
              (HabitOrder.statusDesc, 'Sort by Status'),
            ])
              CheckedPopupMenuItem(
                checked:
                    prefs.primary == order || prefs.primary == order.reversed,
                value: () => cubit.sortBy(order),
                child: Text(label),
              ),
          ],
        ),
      ),
      Semantics(
        identifier: 'habits-settings',
        child: IconButton(
          tooltip: 'Habit Settings',
          icon: const Icon(Icons.settings_outlined),
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const HabitSettingsScreen(),
            ),
          ),
        ),
      ),
    ];
  }

  PreferredSizeWidget _selectionBar(BuildContext context, HabitsState state) {
    final cubit = context.read<HabitsCubit>();
    final selection = state.selection;
    final archived = selection.every((h) => h.archived);
    return AppBar(
      automaticallyImplyLeading: false,
      leading: Semantics(
        identifier: 'habits-selection-close',
        child: IconButton(
          tooltip: 'Cancel',
          icon: const Icon(Icons.close_rounded),
          onPressed: cubit.clearSelection,
        ),
      ),
      title: PageTitle('${selection.length}'),
      actions: [
        if (selection.length == 1)
          Semantics(
            identifier: 'habits-selection-edit',
            child: IconButton(
              tooltip: 'Edit',
              icon: const Icon(Icons.edit_outlined),
              onPressed: () {
                final habit = selection.single;
                cubit.clearSelection();
                editHabit(context, habit);
              },
            ),
          ),
        Semantics(
          identifier: 'habits-selection-color',
          child: IconButton(
            tooltip: 'Change Colour',
            icon: const Icon(Icons.palette_outlined),
            onPressed: () async {
              final color = await pickHabitColor(
                context,
                selection.first.color,
              );
              if (color != null) await cubit.colorSelected(color);
            },
          ),
        ),
        Semantics(
          identifier: 'habits-selection-archive',
          child: IconButton(
            tooltip: archived ? 'Unarchive' : 'Archive',
            icon: Icon(
              archived ? Icons.unarchive_outlined : Icons.archive_outlined,
            ),
            onPressed: () => cubit.archiveSelected(!archived),
          ),
        ),
        Semantics(
          identifier: 'habits-selection-delete',
          child: IconButton(
            tooltip: 'Delete',
            icon: const Icon(Icons.delete_outline_rounded),
            onPressed: () => _delete(context, selection.length),
          ),
        ),
      ],
    );
  }

  Future<void> _delete(BuildContext context, int count) async {
    final cubit = context.read<HabitsCubit>();
    final messenger = ScaffoldMessenger.of(context);
    final what = count == 1 ? 'Habit' : '$count Habits';
    final ok = await showConfirmDialog(
      context,
      title: 'Delete $what?',
      content: 'Everything logged for ${count == 1 ? 'it' : 'them'} goes too.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!ok) return;
    final gone = await cubit.deleteSelected();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('$what deleted.'),
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () => cubit.restore(gone),
          ),
        ),
      );
  }
}

Future<void> addHabit(BuildContext context) async {
  final type = await showDialog<HabitType>(
    context: context,
    builder: (_) => const HabitTypeDialog(),
  );
  if (type == null || !context.mounted) return;
  await Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => EditHabitScreen(type: type)));
}

Future<void> editHabit(BuildContext context, Habit habit) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => EditHabitScreen(type: habit.type, existing: habit),
      ),
    );

class HabitsPage extends StatefulWidget {
  const HabitsPage({super.key});

  @override
  State<HabitsPage> createState() => _HabitsPageState();
}

class _HabitsPageState extends State<HabitsPage> with WidgetsBindingObserver {
  /// How many days back the newest day shown is.
  int _offset = 0;
  double _dragged = 0;
  Timer? _midnight;
  static const _margin = Dimens.spacing16;
  final _confetti = GlobalKey<ConfettiState>();
  int? _pickedUp;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    context.read<HabitsCubit>().refreshDay();
    _scheduleMidnight();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _midnight?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    context.read<HabitsCubit>().refreshDay();
    _scheduleMidnight();
  }

  void _scheduleMidnight() {
    _midnight?.cancel();
    final now = DateTime.now();
    final next = context.read<HabitsCubit>().state.prefs.nextDayAfter(now);
    _midnight = Timer(next.difference(now) + const Duration(seconds: 1), () {
      if (!mounted) return;
      context.read<HabitsCubit>().refreshDay();
      _scheduleMidnight();
    });
  }

  void _onDrag(double dx, bool reversed) {
    _dragged += dx;
    // The newest day is at the left, so the past is pulled in from the right;
    // turned round, from the left.
    final direction = reversed ? 1 : -1;
    final steps = (_dragged * direction / habitCellWidth).truncate();
    if (steps == 0) return;
    _dragged -= steps * habitCellWidth * direction;
    setState(() => _offset = math.max(0, _offset + steps));
  }

  Future<void> _onTap(Habit habit, Day day, Offset at, {bool long = false}) {
    final cubit = context.read<HabitsCubit>();
    if (!habit.isNumerical && cubit.state.prefs.shortToggle != long) {
      return _toggle(habit, day, at);
    }
    return _edit(habit, day, at);
  }

  Future<void> _toggle(Habit habit, Day day, Offset at) async {
    // The long press buzz, as Loop gives it.
    unawaited(HapticFeedback.vibrate());
    final color = habitColor(context, habit.color);
    final value = await context.read<HabitsCubit>().toggle(habit.id, day);
    if (value == EntryValue.yesManual) {
      _confetti.currentState?.burst(at, color);
    }
  }

  Future<void> _edit(Habit habit, Day day, Offset at) async {
    final cubit = context.read<HabitsCubit>();
    final color = habitColor(context, habit.color);
    final old = habit.entryOn(day, cubit.state.today);
    final entry = await showEntryDialog(
      context,
      habit: habit,
      day: day,
      entry: old,
      prefs: cubit.state.prefs,
    );
    if (entry == null) return;
    await cubit.setEntry(habit.id, day, entry);
    if (entry.value == old.value) return;
    final celebrate = !habit.isNumerical
        ? entry.value == EntryValue.yesManual
        : entry.value >= 0 &&
              entry.value != EntryValue.skip &&
              (habit.targetType == TargetType.atLeast
                  ? entry.value / 1000 >= habit.targetOn(day)
                  : entry.value / 1000 <= habit.targetOn(day));
    if (celebrate) _confetti.currentState?.burst(at, color);
  }

  @override
  Widget build(BuildContext context) => LoopTheme(
    builder: (context) =>
        ColoredBox(color: LoopColors.of(context).window, child: _body(context)),
  );

  Widget _body(BuildContext context) {
    return BlocBuilder<HabitsCubit, HabitsState>(
      builder: (context, state) {
        if (state.habits.isEmpty) return _empty(context);
        return PopScope(
          canPop: state.selected.isEmpty,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) context.read<HabitsCubit>().clearSelection();
          },
          child: Confetti(
            key: _confetti,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final width = constraints.maxWidth - 2 * _margin;
                // A third for the name, and whole cells in the rest.
                final days = math.max(
                  1,
                  (width - math.max(width / 3, 120)) ~/ habitCellWidth,
                );
                return Column(
                  children: [
                    _header(context, state, days),
                    Expanded(child: _list(context, state, days)),
                  ],
                );
              },
            ),
          ),
        );
      },
    );
  }

  Widget _empty(BuildContext context) => Center(
    child: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const EmptyHint(
            icon: Icons.task_alt_rounded,
            title: 'No Habits Yet',
            subtitle: 'Add one, and tick it off each day you do it.',
          ),
          Semantics(
            identifier: 'habits-empty-add',
            child: FilledButton.icon(
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add Habit'),
              onPressed: () => addHabit(context),
            ),
          ),
          const SizedBox(height: Dimens.spacing8),
          Semantics(
            identifier: 'habits-empty-import',
            child: TextButton(
              onPressed: () => importLoopBackup(context),
              child: const Text('Import from Loop'),
            ),
          ),
        ],
      ),
    ),
  );

  List<Day> _days(HabitsState state, int count) {
    final days = [for (var i = 0; i < count; i++) state.today - _offset - i];
    return state.prefs.reverseDays ? days.reversed.toList() : days;
  }

  Widget _swipe(HabitsState state, Widget child) => GestureDetector(
    onHorizontalDragStart: (_) => _dragged = 0,
    onHorizontalDragUpdate: (d) => _onDrag(d.delta.dx, state.prefs.reverseDays),
    child: child,
  );

  Widget _header(BuildContext context, HabitsState state, int count) {
    final c = LoopColors.of(context);
    final locale = Localizations.localeOf(context).toString();
    final weekday = DateFormat.E(locale);
    final style = TextStyle(
      fontFamily: 'Nunito',
      fontSize: spOf(context, 10),
      fontWeight: FontWeight.w800,
      color: c.contrast60,
    );
    return _swipe(
      state,
      Semantics(
        identifier: 'habits-days',
        container: true,
        child: Material(
          color: c.header,
          child: SizedBox(
            height: habitCell,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: _margin),
              child: Row(
                children: [
                  Expanded(
                    child: _offset == 0
                        ? const SizedBox.shrink()
                        : Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: Semantics(
                              identifier: 'habits-today',
                              child: TextButton(
                                onPressed: () => setState(() => _offset = 0),
                                child: const Text('Today'),
                              ),
                            ),
                          ),
                  ),
                  for (final day in _days(state, count))
                    SizedBox(
                      width: habitCellWidth,
                      child: Text(
                        '${weekday.format(dateOf(day)).toUpperCase()}'
                        '\n${dateOf(day).day}',
                        textAlign: TextAlign.center,
                        textScaler: TextScaler.noScaling,
                        style: style,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _list(BuildContext context, HabitsState state, int count) {
    final visible = state.visible;
    if (visible.isEmpty) {
      final hidden = state.habits.any((h) => !h.archived);
      return EmptyHint(
        icon: hidden ? Icons.celebration_rounded : Icons.archive_outlined,
        title: hidden ? "You're All Done for Today!" : 'No Active Habits',
        subtitle: hidden
            ? 'Completed habits are hidden.'
            : 'Your habits are all archived.',
      );
    }
    final cubit = context.read<HabitsCubit>();
    return Semantics(
      identifier: 'habits-list',
      container: true,
      child: ReorderableListView.builder(
        buildDefaultDragHandles: false,
        padding: const EdgeInsets.fromLTRB(
          _margin,
          0,
          _margin,
          Dimens.spacing24,
        ),
        itemCount: visible.length,
        onReorderStart: (i) => _pickedUp = i,
        onReorderEnd: (i) {
          // Let go where it was picked up: that was a long press.
          final from = _pickedUp;
          if (from != null && (i == from || i == from + 1)) {
            cubit.toggleSelected(visible[from].id);
          }
          _pickedUp = null;
        },
        onReorderItem: cubit.reorder,
        itemBuilder: (context, i) => _row(context, state, visible, i, count),
      ),
    );
  }

  /// Rows as they were last built, with what they were built from: a tick
  /// builds its own row again, and no other.
  final _rows = <String, (Object, Widget)>{};

  Widget _row(
    BuildContext context,
    HabitsState state,
    List<Habit> visible,
    int i,
    int count,
  ) {
    final habit = visible[i];
    final from = (
      habit,
      i,
      count,
      _offset,
      state.today,
      state.prefs,
      state.selected.contains(habit.id),
      state.selected.isEmpty,
      Theme.of(context),
      MediaQuery.textScalerOf(context),
    );
    final known = _rows[habit.id];
    if (known != null && known.$1 == from) return known.$2;
    final row = _HabitRow(
      key: ValueKey(habit.id),
      index: i,
      habit: habit,
      state: state,
      days: _days(state, count),
      canDrag: state.prefs.primary == HabitOrder.position,
      onCell: _onTap,
      swipe: (child) => _swipe(state, child),
    );
    _rows[habit.id] = (from, row);
    return row;
  }
}

class _HabitRow extends StatelessWidget {
  final int index;
  final Habit habit;
  final HabitsState state;
  final List<Day> days;
  final bool canDrag;
  final Future<void> Function(Habit, Day, Offset, {bool long}) onCell;
  final Widget Function(Widget) swipe;

  const _HabitRow({
    super.key,
    required this.index,
    required this.habit,
    required this.state,
    required this.days,
    required this.canDrag,
    required this.onCell,
    required this.swipe,
  });

  @override
  Widget build(BuildContext context) {
    final c = LoopColors.of(context);
    final cubit = context.read<HabitsCubit>();
    final selected = state.selected.contains(habit.id);
    final color = habit.archived
        ? c.contrast60
        : habitColor(context, habit.color);
    final stats = habit.stats(state.today);
    Widget label = RowInk(
      onTap: () => state.selected.isNotEmpty
          ? cubit.toggleSelected(habit.id)
          : openHabit(context, habit.id),
      // With dragging, a long press is the drag's to see.
      onLongPress: canDrag ? null : () => cubit.toggleSelected(habit.id),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: habitCell),
        child: Row(
          children: [
            const SizedBox(width: 8),
            Semantics(
              label: '${(stats.score * 100).round()}%',
              child: ScoreRing(score: stats.score, color: color),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                habit.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: 'Nunito',
                  fontSize: 14,
                  height: 1.2,
                  fontWeight: FontWeight.w500,
                  color: color,
                ),
              ),
            ),
          ],
        ),
      ),
    );
    if (canDrag) {
      label = ReorderableDelayedDragStartListener(index: index, child: label);
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: Dimens.spacing8),
      child: Material(
        color: selected ? c.highlighted : c.card,
        shape: selected
            ? RoundedRectangleBorder(
                borderRadius: Dimens.borderRadiusS,
                side: BorderSide(color: c.contrast60, width: 2),
              )
            : c.cardShape(Dimens.radiusS),
        clipBehavior: Clip.antiAlias,
        child: RippleRow(
          child: Row(
            children: [
              Expanded(child: label),
              swipe(
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final day in days)
                      HabitCell(
                        habit: habit,
                        entry: stats.computed[day] ?? HabitEntry.none,
                        day: day,
                        color: color,
                        questionMarks: state.prefs.questionMarks,
                        today: state.today,
                        onTap: (at, {long = false}) => state.selected.isNotEmpty
                            ? cubit.toggleSelected(habit.id)
                            : onCell(habit, day, at, long: long),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
