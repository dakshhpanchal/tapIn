import 'package:opennutritracker/core/presentation/widgets/app_bar_save_button.dart';
import 'package:flutter/material.dart';
import 'package:opennutritracker/core/presentation/widgets/page_title.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/features/gym/domain/gym_models.dart';
import 'package:opennutritracker/features/gym/presentation/editable_exercise.dart';
import 'package:opennutritracker/features/gym/presentation/exercise_picker_screen.dart';
import 'package:opennutritracker/features/gym/presentation/gym_cubit.dart';
import 'package:opennutritracker/features/gym/presentation/reorder_sheet.dart';

/// Plan a workout: a name and its exercises, each with its sets, the weight
/// planned for every set, the machine setting and a note. Reps are logged later,
/// when the workout is done.
class WorkoutEditorScreen extends StatefulWidget {
  final Routine? existing;
  const WorkoutEditorScreen({super.key, this.existing});

  @override
  State<WorkoutEditorScreen> createState() => _WorkoutEditorScreenState();
}

class _WorkoutEditorScreenState extends State<WorkoutEditorScreen> {
  late final TextEditingController _name;
  late final bool _useLb;
  late List<EditableExercise> _exercises;

  @override
  void initState() {
    super.initState();
    _useLb = context.read<GymCubit>().state.useLb;
    _name = TextEditingController(text: widget.existing?.name ?? '');
    _exercises = [
      for (final e in widget.existing?.exercises ?? const <WorkoutExercise>[])
        EditableExercise.from(e, useLb: _useLb, note: e.planNote),
    ];
  }

  @override
  void dispose() {
    _name.dispose();
    for (final e in _exercises) {
      e.dispose();
    }
    super.dispose();
  }

  bool get _canSave => _name.text.trim().isNotEmpty && _exercises.isNotEmpty;

  Future<void> _add() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final picked = await Navigator.of(context).push<Exercise>(
      MaterialPageRoute(builder: (_) => const ExercisePickerScreen()),
    );
    if (picked == null) return;
    setState(
      () => _exercises.add(
        EditableExercise(WorkoutExercise.of(picked), [
          EditableSet(),
          EditableSet(),
          EditableSet(),
        ], note: ''),
      ),
    );
  }

  /// Renames the exercise itself, so every plan and past workout shows the new
  /// name. This is saved at once, whether or not the plan is saved.
  Future<void> _rename(EditableExercise e) async {
    var typed = e.base.name;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: const Text('Rename Exercise'),
        content: TextFormField(
          initialValue: typed,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(
            labelText: 'Name',
            helperText: 'Also changes past workouts',
            helperMaxLines: 2,
          ),
          onChanged: (v) => typed = v,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    final name = typed.trim();
    if (confirmed != true || name.isEmpty || !mounted) return;
    final cubit = context.read<GymCubit>();
    final id = e.base.exerciseId;
    // An exercise since deleted from the list has only the plan's copy.
    final known =
        cubit.state.exercises.where((x) => x.id == id).firstOrNull ??
        Exercise(
          id: id,
          name: e.base.name,
          muscle: e.base.muscle,
          kind: e.base.kind,
          plates: e.base.plates,
          isCustom: true,
        );
    await cubit.updateExercise(
      known,
      name: name,
      muscle: known.muscle,
      plates: known.plates,
    );
    if (!mounted) return;
    setState(() {
      for (final x in _exercises) {
        if (x.base.exerciseId == id) x.base = x.base.copyWith(name: name);
      }
    });
  }

  Future<void> _reorder() async {
    final order = await showReorderSheet(
      context,
      title: 'Reorder Exercises',
      items: [for (final e in _exercises) e.base.name],
    );
    if (order == null) return;
    setState(() => _exercises = [for (final i in order) _exercises[i]]);
  }

  Future<void> _save() async {
    final exercises = [
      for (final e in _exercises)
        e.base.copyWith(
          sets: e.toSets(useLb: _useLb, loggedOnly: false),
          setting: e.setting.text.trim(),
          planNote: e.note.text.trim(),
        ),
    ];
    final navigator = Navigator.of(context);
    await context.read<GymCubit>().saveRoutine(
      id: widget.existing?.id,
      name: _name.text.trim(),
      exercises: exercises,
    );
    navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: PageTitle(widget.existing == null ? 'New Workout' : 'Edit Workout'),
        actions: [
          IconButton(
            tooltip: 'Reorder Exercises',
            icon: const Icon(Icons.swap_vert_rounded),
            onPressed: _exercises.length < 2 ? null : _reorder,
          ),
          AppBarSaveButton(onPressed: _canSave ? _save : null),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          Dimens.spacing16,
          Dimens.spacing16,
          Dimens.spacing16,
          Dimens.spacing32,
        ),
        children: [
          TextField(
            controller: _name,
            textCapitalization: TextCapitalization.sentences,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              labelText: 'Workout Name',
              hintText: 'Push day',
            ),
          ),
          const SizedBox(height: Dimens.spacing16),
          for (final e in _exercises)
            ExerciseEditCard(
              key: e.key,
              exercise: e,
              useLb: _useLb,
              showReps: false,
              noteLabel: 'Note',
              onRename: () => _rename(e),
              onRemove: () => setState(() {
                _exercises.remove(e);
                e.dispose();
              }),
              onAddSet: () =>
                  setState(() => e.sets.add(nextSetFor(e, showReps: false))),
              onDeleteSet: (i) => setState(() => e.sets.removeAt(i).dispose()),
            ),
          OutlinedButton.icon(
            icon: const Icon(Icons.add_rounded),
            label: const Text('Add Exercise'),
            onPressed: _add,
          ),
        ],
      ),
    );
  }
}
