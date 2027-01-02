import 'dart:async';

import 'package:opennutritracker/core/presentation/widgets/confirm_dialog.dart';
import 'package:flutter/material.dart';
import 'package:auto_size_text/auto_size_text.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:opennutritracker/core/presentation/widgets/app_card.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/features/gym/domain/gym_calc.dart';
import 'package:opennutritracker/features/gym/domain/gym_models.dart';
import 'package:opennutritracker/features/gym/presentation/exercise_picker_screen.dart';
import 'package:opennutritracker/features/gym/presentation/exercise_progress_screen.dart';
import 'package:opennutritracker/features/gym/presentation/gym_cubit.dart';
import 'package:opennutritracker/features/gym/presentation/gym_format.dart';
import 'package:opennutritracker/features/gym/presentation/rir_label.dart';
import 'package:opennutritracker/features/gym/presentation/reorder_sheet.dart';
import 'package:opennutritracker/features/gym/presentation/workout_summary_screen.dart';

/// Logging a workout: exercises, sets with weight and reps, what you did last
/// time, a machine setting and a note for next time, and a clock for how long
/// the workout has run.
/// Every change is saved immediately by [GymCubit].
class ActiveWorkoutScreen extends StatefulWidget {
  const ActiveWorkoutScreen({super.key});

  static ModalRoute<void>? _shown;

  /// Shows the running workout: goes back to it when it is already open
  /// somewhere below, else opens it.
  static void open(BuildContext context) {
    final navigator = Navigator.of(context);
    final shown = _shown;
    if (shown != null && shown.isActive && shown.navigator == navigator) {
      navigator.popUntil((route) => route == shown);
      return;
    }
    navigator.push(
      MaterialPageRoute<void>(builder: (_) => const ActiveWorkoutScreen()),
    );
  }

  @override
  State<ActiveWorkoutScreen> createState() => _ActiveWorkoutScreenState();
}

class _ActiveWorkoutScreenState extends State<ActiveWorkoutScreen> {
  WorkoutSession? _lastSession;
  ModalRoute<void>? _route;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    ActiveWorkoutScreen._shown = _route = ModalRoute.of(context);
  }

  @override
  void dispose() {
    if (ActiveWorkoutScreen._shown == _route) ActiveWorkoutScreen._shown = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<GymCubit>();
    return BlocBuilder<GymCubit, GymState>(
      builder: (context, state) {
        // Finishing or discarding clears the active workout; this screen leaves
        // on its own right after (see _finish and _discard). Until the leaving
        // animation is done it keeps showing the last workout, not a blank page.
        final active = state.active;
        if (active != null) _lastSession = active;
        final session = active ?? _lastSession;
        if (session == null) return const Scaffold();
        return PopScope(
          // Leaving keeps the workout; the gym tab offers "Resume".
          canPop: true,
          child: Scaffold(
            appBar: AppBar(
              title: GestureDetector(
                onTap: () => _rename(context, cubit, session),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(session.name, overflow: TextOverflow.ellipsis),
                    _Clock(session: session),
                  ],
                ),
              ),
              actions: [
                PopupMenuButton<String>(
                  onSelected: (v) {
                    if (v == 'discard') _discard(context, cubit);
                    if (v == 'reorder') _reorder(context, cubit, session);
                  },
                  itemBuilder: (_) => [
                    if (session.exercises.length > 1)
                      const PopupMenuItem(
                        value: 'reorder',
                        child: Text('Reorder Exercises'),
                      ),
                    const PopupMenuItem(
                      value: 'discard',
                      child: Text('Discard Workout'),
                    ),
                  ],
                ),
                TextButton(
                  onPressed: () => _finish(context, cubit, session),
                  child: const Text('Finish'),
                ),
              ],
            ),
            body: _BottomGestureGuard(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                  Dimens.spacing16,
                  Dimens.spacing8,
                  Dimens.spacing16,
                  120,
                ),
                children: [
                  for (var i = 0; i < session.exercises.length; i++)
                    _ExerciseCard(
                      key: ValueKey(
                        '${session.id}-$i-${session.exercises[i].exerciseId}',
                      ),
                      index: i,
                      exercise: session.exercises[i],
                      previous: lastPerformance(
                        state.sessions,
                        session.exercises[i].exerciseId,
                      ),
                      useLb: state.useLb,
                    ),
                  const SizedBox(height: Dimens.spacing8),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('Add Exercise'),
                    onPressed: () => _addExercise(context, cubit),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _addExercise(BuildContext context, GymCubit cubit) async {
    // Or the keyboard comes back for the field left behind.
    FocusManager.instance.primaryFocus?.unfocus();
    final picked = await Navigator.of(context).push<Exercise>(
      MaterialPageRoute(builder: (_) => const ExercisePickerScreen()),
    );
    if (picked != null) await cubit.addExercise(picked);
  }

  Future<void> _rename(
    BuildContext context,
    GymCubit cubit,
    WorkoutSession session,
  ) async {
    final controller = TextEditingController(text: session.name);
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: const Text('Workout Name'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(controller.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    // Not disposed here: the dialog still shows it while it closes.
    if (name != null && name.isNotEmpty) await cubit.renameWorkout(name);
  }

  Future<void> _reorder(
    BuildContext context,
    GymCubit cubit,
    WorkoutSession session,
  ) async {
    final order = await showReorderSheet(
      context,
      title: 'Reorder Exercises',
      items: [for (final e in session.exercises) e.name],
    );
    if (order != null) await cubit.reorderExercises(order);
  }

  Future<void> _discard(BuildContext context, GymCubit cubit) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: const Text('Discard Workout?'),
        content: const Text('Everything logged in this workout is deleted.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Keep'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final navigator = Navigator.of(context);
    await cubit.discardWorkout();
    navigator.pop();
  }

  Future<void> _finish(
    BuildContext context,
    GymCubit cubit,
    WorkoutSession session,
  ) async {
    // Skipped exercises don't count: they are left out on purpose.
    final active = session.exercises.where((e) => !e.skipped);
    final pending = active.fold<int>(
      0,
      (n, e) => n + e.sets.where((s) => !isLoggedSet(s)).length,
    );
    final anyDone = active.any((e) => e.sets.any(isLoggedSet));
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: Text(anyDone ? 'Finish Workout?' : 'Nothing Logged'),
        content: Text(
          !anyDone
              ? 'No set has reps logged, so finishing discards this workout.'
              : pending > 0
              ? '${counted(pending, 'set')} without a tick or reps will be '
                    'left out.'
              : 'Save this workout to your history.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Keep Going'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(anyDone ? 'Finish' : 'Discard'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final navigator = Navigator.of(context);
    final result = await cubit.finishWorkout();
    if (result == null) {
      // Nothing was done, so the workout was discarded: just leave.
      navigator.pop();
      return;
    }
    // Replace this screen with the summary, so back goes to where you came
    // from rather than to a finished workout.
    navigator.pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => WorkoutSummaryScreen(finished: result),
      ),
    );
  }
}

/// The running time, redrawn once a second by itself: the exercises below are
/// left alone.
class _Clock extends StatefulWidget {
  final WorkoutSession session;
  const _Clock({required this.session});

  @override
  State<_Clock> createState() => _ClockState();
}

class _ClockState extends State<_Clock> {
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AutoSizeText(
    'Started ${timeText(widget.session.startedAt)} · '
    '${formatClock(widget.session.duration)}',
    maxLines: 1,
    minFontSize: 6,
    stepGranularity: 0.5,
    style: Theme.of(
      context,
    ).textTheme.bodySmall?.copyWith(color: mutedColor(context)),
  );
}

class _ExerciseCard extends StatelessWidget {
  final int index;
  final WorkoutExercise exercise;
  final WorkoutExercise? previous;
  final bool useLb;

  const _ExerciseCard({
    super.key,
    required this.index,
    required this.exercise,
    required this.previous,
    required this.useLb,
  });

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<GymCubit>();
    final text = Theme.of(context).textTheme;
    final unit = unitFor(plates: exercise.plates, useLb: useLb);
    if (exercise.skipped) {
      // Collapsed while skipped, with a way back.
      return Padding(
        padding: const EdgeInsets.only(bottom: Dimens.spacing12),
        child: AppCard(
          padding: const EdgeInsets.symmetric(
            horizontal: Dimens.spacing16,
            vertical: Dimens.spacing8,
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      exercise.name,
                      style: text.titleSmall?.copyWith(
                        color: mutedColor(context),
                        decoration: TextDecoration.lineThrough,
                      ),
                    ),
                    Text(
                      'Skipped Today',
                      style: text.bodySmall?.copyWith(
                        color: mutedColor(context),
                      ),
                    ),
                  ],
                ),
              ),
              TextButton(
                onPressed: () => cubit.setExerciseSkipped(index, false),
                child: const Text('Bring Back'),
              ),
            ],
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: Dimens.spacing12),
      child: AppCard(
        padding: const EdgeInsets.all(Dimens.spacing16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      InkWell(
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => ExerciseProgressScreen(
                              exerciseId: exercise.exerciseId,
                              name: exercise.name,
                            ),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Text(
                                exercise.name,
                                style: text.titleMedium,
                              ),
                            ),
                            const SizedBox(width: 4),
                            Icon(
                              Icons.show_chart_rounded,
                              size: 18,
                              color: mutedColor(context),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        exercise.muscle.label,
                        style: text.bodySmall?.copyWith(
                          color: mutedColor(context),
                        ),
                      ),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  tooltip: 'Exercise Options',
                  onSelected: (v) async {
                    if (v == 'skip') {
                      cubit.setExerciseSkipped(index, true);
                      if (await askUpdatePlan(
                        context,
                        cubit,
                        'Take ${exercise.name} out of it?',
                      )) {
                        await cubit.removeFromPlan(index);
                      }
                      return;
                    }
                    if (v == 'unit') {
                      cubit.setExercisePlates(index, !exercise.plates);
                      return;
                    }
                    final hasLogged = exercise.sets.any((x) => x.done);
                    final ok =
                        !hasLogged ||
                        await showConfirmDialog(
                          context,
                          title: 'Remove ${exercise.name}?',
                          content:
                              'Its logged sets are removed from this workout.',
                          confirmLabel: 'Remove',
                          destructive: true,
                        );
                    if (!ok || !context.mounted) return;
                    final prune = await askUpdatePlan(
                      context,
                      cubit,
                      'Take ${exercise.name} out of it?',
                    );
                    await cubit.removeExercise(index, prune: prune);
                  },
                  itemBuilder: (_) => [
                    const PopupMenuItem(
                      value: 'skip',
                      child: Text('Skip Today'),
                    ),
                    if (exercise.kind == ExerciseKind.weighted)
                      PopupMenuItem(
                        value: 'unit',
                        child: Text(
                          exercise.plates
                              ? 'Log in ${weightUnitLabel(useLb)} instead of plates'
                              : 'Log in plates instead of ${weightUnitLabel(useLb)}',
                        ),
                      ),
                    const PopupMenuItem(
                      value: 'remove',
                      child: Text('Remove from Workout'),
                    ),
                  ],
                ),
              ],
            ),
            if (exercise.planNote.trim().isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: Dimens.spacing8),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(Dimens.spacing8),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.secondaryContainer,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'Plan: ${exercise.planNote.trim()}',
                    style: text.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSecondaryContainer,
                    ),
                  ),
                ),
              ),
            if (previous != null && previous!.note.trim().isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: Dimens.spacing8),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(Dimens.spacing8),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.tertiaryContainer,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'Note from last time: ${previous!.note.trim()}',
                    style: text.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onTertiaryContainer,
                    ),
                  ),
                ),
              ),
            const SizedBox(height: Dimens.spacing12),
            Row(
              children: [
                const SizedBox(width: 36, child: Text('Set')),
                Expanded(
                  flex: 2,
                  child: Center(
                    child: Text(
                      exercise.kind == ExerciseKind.bodyweight
                          ? '+$unit'
                          : unit,
                    ),
                  ),
                ),
                const Expanded(flex: 2, child: Center(child: Text('Reps'))),
                const Expanded(flex: 2, child: Center(child: RirLabel())),
                const SizedBox(width: 48),
              ],
            ),
            for (var s = 0; s < exercise.sets.length; s++)
              _SetRow(
                key: ValueKey('${exercise.exerciseId}-$s'),
                number: _workingNumber(s),
                previous: _previousFor(s),
                set: exercise.sets[s],
                useLb: useLb,
                plates: exercise.plates,
                onChanged: (next) => cubit.updateSet(index, s, (_) => next),
                onDone: (done) {
                  cubit.updateSet(index, s, (set) => set.copyWith(done: done));
                },
                onToggleWarmup: () => cubit.updateSet(
                  index,
                  s,
                  (set) => set.copyWith(warmup: !set.warmup),
                ),
                onDelete: () async {
                  final prune = await askUpdatePlan(
                    context,
                    cubit,
                    'Remove this set from it?',
                  );
                  await cubit.removeSet(index, s, prune: prune);
                },
              ),
            const SizedBox(height: Dimens.spacing4),
            TextButton.icon(
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Add Set'),
              onPressed: () => cubit.addSet(index),
            ),
            const SizedBox(height: Dimens.spacing8),
            _LineField(
              key: ValueKey('setting-${exercise.exerciseId}-$index'),
              label: 'Machine Setting',
              initial: exercise.setting,
              icon: Icons.tune_rounded,
              onChanged: (v) => cubit.setExerciseSetting(index, v),
            ),
            const SizedBox(height: Dimens.spacing8),
            _LineField(
              key: ValueKey('note-${exercise.exerciseId}-$index'),
              label: 'Note for Next Time',
              initial: exercise.note,
              icon: Icons.sticky_note_2_outlined,
              onChanged: (v) => cubit.setExerciseNote(index, v),
            ),
          ],
        ),
      ),
    );
  }

  /// What the same working set was last time, split into the weight, reps
  /// and RIR columns (a blank RIR counts as 0); null for warm-ups and sets
  /// beyond what was done before.
  LastTimeSet? _previousFor(int s) {
    final before = previous;
    if (before == null) return null;
    final set = previousSet(exercise, s, before);
    if (set == null) return null;
    final shown = weightShown(
      set.weightKg,
      plates: before.plates,
      useLb: useLb,
    );
    return (
      // The unit only when it was logged in another one (the exercise was
      // switched between kg and plates); the header names it otherwise.
      weight: before.plates == exercise.plates
          ? shown
          : '$shown ${unitFor(plates: before.plates, useLb: useLb)}',
      reps: '${set.reps}',
      rir: '${set.rirOrZero}',
    );
  }

  /// Working sets are numbered 1, 2, 3...; warm-ups show "W".
  String _workingNumber(int s) {
    if (exercise.sets[s].warmup) return 'W';
    var n = 0;
    for (var i = 0; i <= s; i++) {
      if (!exercise.sets[i].warmup) n++;
    }
    return '$n';
  }
}

/// Last time's numbers for one set, each shown under its own column.
typedef LastTimeSet = ({String weight, String reps, String rir});

class _SetRow extends StatefulWidget {
  final String number;
  final LastTimeSet? previous;
  final SetEntry set;
  final bool useLb;
  final bool plates;
  final ValueChanged<SetEntry> onChanged;
  final ValueChanged<bool> onDone;
  final VoidCallback onToggleWarmup;
  final VoidCallback onDelete;

  const _SetRow({
    super.key,
    required this.number,
    required this.previous,
    required this.set,
    required this.useLb,
    required this.plates,
    required this.onChanged,
    required this.onDone,
    required this.onToggleWarmup,
    required this.onDelete,
  });

  @override
  State<_SetRow> createState() => _SetRowState();
}

class _SetRowState extends State<_SetRow> {
  late final TextEditingController _weight;
  late final TextEditingController _reps;
  late final TextEditingController _rir;

  @override
  void initState() {
    super.initState();
    _weight = TextEditingController(text: _weightText(widget.set));
    _reps = TextEditingController(text: _repsText(widget.set));
    _rir = TextEditingController(text: _rirText(widget.set));
  }

  String _weightText(SetEntry s) => s.weightKg == 0
      ? ''
      : weightShown(s.weightKg, plates: widget.plates, useLb: widget.useLb);
  String _repsText(SetEntry s) => s.reps == 0 ? '' : '${s.reps}';
  String _rirText(SetEntry s) => s.rir == null ? '' : '${s.rir}';

  @override
  void didUpdateWidget(_SetRow old) {
    super.didUpdateWidget(old);
    // Sets shift when one above is deleted; follow the values unless the user
    // is typing in the field right now.
    final weight = _weightText(widget.set);
    if (double.tryParse(_weight.text.replaceAll(',', '.')) !=
            double.tryParse(weight) &&
        _weight.text != weight) {
      _weight.text = weight;
    }
    final reps = _repsText(widget.set);
    if (int.tryParse(_reps.text) != int.tryParse(reps) && _reps.text != reps) {
      _reps.text = reps;
    }
    final rir = _rirText(widget.set);
    if (int.tryParse(_rir.text) != int.tryParse(rir) && _rir.text != rir) {
      _rir.text = rir;
    }
  }

  @override
  void dispose() {
    _weight.dispose();
    _reps.dispose();
    _rir.dispose();
    super.dispose();
  }

  void _emit() {
    final w = double.tryParse(_weight.text.replaceAll(',', '.')) ?? 0;
    final r = int.tryParse(_reps.text) ?? 0;
    final rir = int.tryParse(_rir.text);
    widget.onChanged(
      widget.set.copyWith(
        weightKg: weightStored(w, plates: widget.plates, useLb: widget.useLb),
        reps: r,
        rir: rir,
        clearRir: rir == null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final done = widget.set.done;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // The done colour reaches past the columns, so the set number does
          // not touch its edge while the columns stay under their headers.
          if (done)
            Positioned(
              left: -8,
              right: -8,
              top: 0,
              bottom: 0,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: scheme.primary.withValues(alpha: 0.12),
                  borderRadius: Dimens.borderRadiusS,
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: _columns(context, scheme, done),
          ),
        ],
      ),
    );
  }

  Widget _columns(BuildContext context, ColorScheme scheme, bool done) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            SizedBox(
              width: 36,
              child: PopupMenuButton<String>(
                tooltip: 'Set Options',
                padding: EdgeInsets.zero,
                onSelected: (v) =>
                    v == 'delete' ? widget.onDelete() : widget.onToggleWarmup(),
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: 'warmup',
                    child: Text(
                      widget.set.warmup
                          ? 'Make Working Set'
                          : 'Mark as Warm-Up',
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'delete',
                    child: Text('Delete Set'),
                  ),
                ],
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    widget.number,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: widget.set.warmup ? scheme.tertiary : null,
                    ),
                  ),
                ),
              ),
            ),
            Expanded(flex: 2, child: _field(_weight, decimal: true)),
            Expanded(flex: 2, child: _field(_reps, decimal: false)),
            Expanded(flex: 2, child: _field(_rir, decimal: false, hint: '–')),
            SizedBox(
              width: 48,
              child: Checkbox(
                value: done,
                onChanged: (v) => widget.onDone(v ?? false),
              ),
            ),
          ],
        ),
        // What this set was last time: kg under kg, reps under reps, RIR
        // under RIR, in the same columns as the fields above.
        if (widget.previous case final last?)
          Semantics(
            label:
                'Last time: ${last.weight} ${widget.plates ? 'plates' : (widget.useLb ? 'lb' : 'kg')}, '
                '${last.reps} reps, RIR ${last.rir}',
            excludeSemantics: true,
            child: Padding(
              padding: const EdgeInsets.only(top: 2, bottom: 2),
              child: Row(
                children: [
                  SizedBox(width: 36, child: _last(context, 'Last')),
                  Expanded(
                    flex: 2,
                    child: Center(child: _last(context, last.weight)),
                  ),
                  Expanded(
                    flex: 2,
                    child: Center(child: _last(context, last.reps)),
                  ),
                  Expanded(
                    flex: 2,
                    child: Center(child: _last(context, last.rir)),
                  ),
                  const SizedBox(width: 48),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _last(BuildContext context, String text) => Text(
    text,
    maxLines: 1,
    softWrap: false,
    overflow: TextOverflow.visible,
    style: Theme.of(
      context,
    ).textTheme.bodySmall?.copyWith(color: mutedColor(context)),
  );

  Widget _field(
    TextEditingController c, {
    required bool decimal,
    String? hint,
  }) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 4),
    child: TextField(
      controller: c,
      textAlign: TextAlign.center,
      keyboardType: TextInputType.numberWithOptions(decimal: decimal),
      inputFormatters: [
        FilteringTextInputFormatter.allow(
          RegExp(decimal ? r'[0-9.,]' : r'[0-9]'),
        ),
      ],
      onChanged: (_) => _emit(),
      decoration: InputDecoration(
        isDense: true,
        hintText: hint,
        contentPadding: const EdgeInsets.symmetric(vertical: 10),
      ),
    ),
  );
}

/// A one-line text box that saves as you type. Its text is only read when it
/// is built, so edits elsewhere never overwrite what is being typed.
class _LineField extends StatefulWidget {
  final String label;
  final String initial;
  final IconData icon;
  final ValueChanged<String> onChanged;

  const _LineField({
    super.key,
    required this.label,
    required this.initial,
    required this.icon,
    required this.onChanged,
  });

  @override
  State<_LineField> createState() => _LineFieldState();
}

class _LineFieldState extends State<_LineField> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initial);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: _controller,
      textCapitalization: TextCapitalization.sentences,
      onChanged: widget.onChanged,
      decoration: InputDecoration(
        isDense: true,
        labelText: widget.label,
        prefixIcon: Icon(widget.icon, size: 20),
      ),
    );
  }
}

/// Asks whether a change made today should also be made in the plan this
/// workout came from. False (without asking) when there is no such plan.
Future<bool> askUpdatePlan(
  BuildContext context,
  GymCubit cubit,
  String question,
) async {
  final plan = cubit.activePlan;
  if (plan == null) return false;
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      scrollable: true,
      title: Text('Update ${plan.name} too?'),
      content: Text(question),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Only Today'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: const Text('Update Plan'),
        ),
      ],
    ),
  );
  return result ?? false;
}

/// Swiping up from the bottom edge (home / recents) starts in the system
/// gesture strip. Without this, the list scrolls a bit before Android takes
/// the touch over.
class _BottomGestureGuard extends StatelessWidget {
  final Widget child;

  const _BottomGestureGuard({required this.child});

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.systemGestureInsetsOf(context).bottom;
    if (inset <= 0) return child;
    return Stack(
      children: [
        child,
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          height: inset,
          child: const AbsorbPointer(child: SizedBox.expand()),
        ),
      ],
    );
  }
}
