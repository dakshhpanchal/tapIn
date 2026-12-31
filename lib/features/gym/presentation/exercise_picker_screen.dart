import 'package:flutter/material.dart';
import 'package:opennutritracker/core/presentation/widgets/page_title.dart';
import 'package:opennutritracker/core/presentation/widgets/confirm_dialog.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/features/gym/domain/gym_models.dart';
import 'package:opennutritracker/features/gym/presentation/gym_cubit.dart';
import 'package:opennutritracker/features/gym/presentation/gym_format.dart';

/// Pick one of your exercises, or create a new one. There is no built-in
/// list: exercises are whatever you add.
class ExercisePickerScreen extends StatefulWidget {
  const ExercisePickerScreen({super.key});

  @override
  State<ExercisePickerScreen> createState() => _ExercisePickerScreenState();
}

class _ExercisePickerScreenState extends State<ExercisePickerScreen> {
  String _query = '';
  MuscleGroup? _muscle;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<GymCubit>();
    return Scaffold(
      appBar: AppBar(
        title: const PageTitle('Add Exercise'),
        actions: [
          IconButton(
            tooltip: 'New Exercise',
            icon: const Icon(Icons.add_rounded),
            onPressed: () => _create(context, cubit),
          ),
        ],
      ),
      body: BlocBuilder<GymCubit, GymState>(
        builder: (context, state) {
          final q = _query.trim().toLowerCase();
          final items = [
            for (final e in state.exercises)
              if ((_muscle == null || e.muscle == _muscle) &&
                  (q.isEmpty || e.name.toLowerCase().contains(q)))
                e,
          ];
          // Exercises you have done come first, the latest on top, then the
          // rest A-Z.
          final lastUsed = <String, DateTime>{};
          for (final s in state.sessions) {
            for (final x in s.exercises) {
              final d = lastUsed[x.exerciseId];
              if (d == null || s.startedAt.isAfter(d)) {
                lastUsed[x.exerciseId] = s.startedAt;
              }
            }
          }
          items.sort((a, b) {
            final da = lastUsed[a.id], db = lastUsed[b.id];
            if (da != null && db != null) {
              final c = db.compareTo(da);
              if (c != 0) return c;
            } else if (da != null) {
              return -1;
            } else if (db != null) {
              return 1;
            }
            return a.name.toLowerCase().compareTo(b.name.toLowerCase());
          });
          if (state.exercises.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(Dimens.spacing32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'No exercises yet.',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: Dimens.spacing12),
                    FilledButton.icon(
                      icon: const Icon(Icons.add_rounded),
                      label: const Text('Create Exercise'),
                      onPressed: () => _create(context, cubit),
                    ),
                  ],
                ),
              ),
            );
          }
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  Dimens.spacing16,
                  Dimens.spacing8,
                  Dimens.spacing16,
                  Dimens.spacing8,
                ),
                child: TextField(
                  onChanged: (v) => setState(() => _query = v),
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search_rounded),
                    hintText: 'Search Exercises',
                    isDense: true,
                  ),
                ),
              ),
              SizedBox(
                height: 48,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(
                    horizontal: Dimens.spacing12,
                  ),
                  children: [
                    _chip('All', _muscle == null, () {
                      setState(() => _muscle = null);
                    }),
                    for (final m in MuscleGroup.values)
                      _chip(m.label, _muscle == m, () {
                        setState(() => _muscle = _muscle == m ? null : m);
                      }),
                  ],
                ),
              ),
              Expanded(
                child: items.isEmpty
                    ? Center(
                        child: TextButton.icon(
                          icon: const Icon(Icons.add_rounded),
                          // A muscle filter with nothing in it has no name to
                          // offer yet.
                          label: Text(
                            _query.trim().isEmpty
                                ? 'Create Exercise'
                                : 'Create "${_query.trim()}"',
                          ),
                          onPressed: () =>
                              _create(context, cubit, initialName: _query),
                        ),
                      )
                    : ListView.builder(
                        itemCount: items.length,
                        itemBuilder: (context, i) {
                          final e = items[i];
                          return ListTile(
                            title: Text(e.name),
                            subtitle: Text(
                              e.plates
                                  ? '${e.muscle.label} · plates'
                                  : e.muscle.label,
                              style: TextStyle(color: mutedColor(context)),
                            ),
                            trailing: PopupMenuButton<String>(
                              tooltip: 'Exercise Options',
                              onSelected: (v) => v == 'edit'
                                  ? _edit(context, cubit, e)
                                  : _delete(context, cubit, e),
                              itemBuilder: (_) => const [
                                PopupMenuItem(
                                  value: 'edit',
                                  child: Text('Edit'),
                                ),
                                PopupMenuItem(
                                  value: 'delete',
                                  child: Text('Delete'),
                                ),
                              ],
                            ),
                            onTap: () => Navigator.of(context).pop(e),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _chip(String label, bool selected, VoidCallback onTap) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: Dimens.spacing4),
    child: ChoiceChip(
      label: Text(label),
      selected: selected,
      showCheckmark: false,
      onSelected: (_) => onTap(),
    ),
  );

  /// Name, muscle group and whether weight is logged in machine plates.
  /// Returns null when cancelled or the name is empty.
  Future<({String name, MuscleGroup muscle, bool plates})?> _askDetails(
    BuildContext context, {
    required String title,
    required String confirm,
    String name = '',
    MuscleGroup? muscle,
    bool plates = false,
  }) async {
    final controller = TextEditingController(text: name.trim());
    var chosenMuscle = muscle ?? _muscle ?? MuscleGroup.chest;
    var usesPlates = plates;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          scrollable: true,
          title: Text(title),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: controller,
                autofocus: true,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Name'),
              ),
              const SizedBox(height: Dimens.spacing12),
              DropdownButtonFormField<MuscleGroup>(
                initialValue: chosenMuscle,
                decoration: const InputDecoration(labelText: 'Muscle Group'),
                items: [
                  for (final m in MuscleGroup.values)
                    DropdownMenuItem(value: m, child: Text(m.label)),
                ],
                onChanged: (v) =>
                    setLocal(() => chosenMuscle = v ?? chosenMuscle),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Weight in Plates'),
                subtitle: const Text('Machine stack, instead of kg'),
                value: usesPlates,
                onChanged: (v) => setLocal(() => usesPlates = v),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(confirm),
            ),
          ],
        ),
      ),
    );
    final result = controller.text.trim();
    // Not disposed here: the dialog still shows it while it closes.
    if (confirmed != true || result.isEmpty) return null;
    return (name: result, muscle: chosenMuscle, plates: usesPlates);
  }

  Future<void> _create(
    BuildContext context,
    GymCubit cubit, {
    String initialName = '',
  }) async {
    final details = await _askDetails(
      context,
      title: 'New Exercise',
      confirm: 'Create',
      name: initialName,
    );
    if (details == null) return;
    final exercise = await cubit.createExercise(
      details.name,
      muscle: details.muscle,
      plates: details.plates,
    );
    if (context.mounted) Navigator.of(context).pop(exercise);
  }

  Future<void> _edit(BuildContext context, GymCubit cubit, Exercise e) async {
    final details = await _askDetails(
      context,
      title: 'Edit Exercise',
      confirm: 'Save',
      name: e.name,
      muscle: e.muscle,
      plates: e.plates,
    );
    if (details == null) return;
    await cubit.updateExercise(
      e,
      name: details.name,
      muscle: details.muscle,
      plates: details.plates,
    );
  }

  Future<void> _delete(BuildContext context, GymCubit cubit, Exercise e) async {
    final ok = await showConfirmDialog(
      context,
      title: 'Delete "${e.name}"?',
      content:
          'It is removed from this list. Workouts you already logged keep it.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (ok) await cubit.deleteExercise(e.id);
  }
}
