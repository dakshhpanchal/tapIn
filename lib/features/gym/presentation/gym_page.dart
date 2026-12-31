import 'package:opennutritracker/core/utils/narrow.dart';
import 'package:opennutritracker/core/styles/app_palette.dart';
import 'package:opennutritracker/features/gym/presentation/gym_progress_screen.dart';
import 'package:opennutritracker/core/presentation/widgets/confirm_dialog.dart';
import 'package:opennutritracker/generated/l10n.dart';
import 'package:flutter/material.dart';
import 'package:auto_size_text/auto_size_text.dart';
import 'package:opennutritracker/core/presentation/widgets/pick_time.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:opennutritracker/core/presentation/widgets/app_card.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/features/gym/domain/gym_calc.dart';
import 'package:opennutritracker/features/gym/domain/gym_models.dart';
import 'package:opennutritracker/features/gym/presentation/active_workout_screen.dart';
import 'package:opennutritracker/features/gym/presentation/gym_cubit.dart';
import 'package:opennutritracker/features/gym/presentation/gym_format.dart';
import 'package:opennutritracker/features/gym/presentation/gym_stats.dart';
import 'package:opennutritracker/features/gym/presentation/gym_transfer_ui.dart';
import 'package:opennutritracker/features/gym/presentation/history_screen.dart';
import 'package:opennutritracker/features/gym/presentation/history_tiles.dart';
import 'package:opennutritracker/features/gym/presentation/reorder_sheet.dart';
import 'package:opennutritracker/features/gym/presentation/workout_detail_screen.dart';
import 'package:opennutritracker/features/gym/presentation/workout_editor_screen.dart';

/// The Gym tab: your planned workouts (start one, then log reps as you go),
/// a quick workout, and history. The cubit is provided above the Navigator.
class GymPage extends StatefulWidget {
  const GymPage({super.key});

  @override
  State<GymPage> createState() => _GymPageState();
}

class _GymPageState extends State<GymPage> {
  @override
  void initState() {
    super.initState();
    context.read<GymCubit>().load();
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<GymCubit, GymState>(
      builder: (context, state) {
        if (!state.loaded) {
          return const Center(child: CircularProgressIndicator());
        }
        final cubit = context.read<GymCubit>();
        final text = Theme.of(context).textTheme;
        final newWorkoutLabels = AutoSizeGroup();
        final pairStyle = OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: Dimens.spacing12),
        );
        // Nothing logged or planned yet: show how it works, and keep the week
        // summary and progress link until they have something to show.
        final isNewUser =
            state.routines.isEmpty &&
            state.sessions.isEmpty &&
            state.active == null;
        return ListView(
          padding: const EdgeInsets.fromLTRB(
            Dimens.spacing16,
            Dimens.spacing8,
            Dimens.spacing16,
            120,
          ),
          children: [
            if (state.active != null) ...[
              _ActiveCard(session: state.active!),
              const SizedBox(height: Dimens.spacing16),
            ],
            if (isNewUser) ...[
              const _GettingStartedCard(),
              const SizedBox(height: Dimens.spacing16),
            ],
            // Daily and cheap, so it is there from the first visit.
            _RestDayCard(restDays: state.restDays),
            const SizedBox(height: Dimens.spacing16),
            if (!isNewUser) ...[
              _WeekCard(sessions: state.sessions),
              const SizedBox(height: Dimens.spacing8),
              AppCard(
                padding: EdgeInsets.zero,
                child: ListTile(
                  leading: const Icon(Icons.show_chart_rounded),
                  title: const Text('Progress'),
                  subtitle: const Text('Consistency, strength and records'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const GymProgressScreen(),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: Dimens.spacing16),
            ],
            Row(
              children: [
                Expanded(child: Text('My Workouts', style: text.titleMedium)),
                IconButton(
                  tooltip: 'Import Workouts',
                  icon: const Icon(Icons.file_download_outlined),
                  onPressed: () => importWorkouts(context),
                ),
                IconButton(
                  tooltip: 'Export Workouts',
                  icon: const Icon(Icons.file_upload_outlined),
                  onPressed: state.routines.isEmpty && state.sessions.isEmpty
                      ? null
                      : () => exportWorkouts(context),
                ),
                IconButton(
                  tooltip: 'Reorder Workouts',
                  icon: const Icon(Icons.swap_vert_rounded),
                  onPressed: state.routines.length < 2
                      ? null
                      : () => _reorderWorkouts(context, state.routines),
                ),
              ],
            ),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.add_rounded),
                    style: pairStyle,
                    label: AutoSizeText(
                      'New Workout',
                      group: newWorkoutLabels,
                      maxLines: 1,
                      minFontSize: 8,
                    ),
                    onPressed: () => _openEditor(context),
                  ),
                ),
                const SizedBox(width: Dimens.spacing12),
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.flash_on_rounded),
                    style: pairStyle,
                    label: AutoSizeText(
                      'Quick Workout',
                      group: newWorkoutLabels,
                      maxLines: 1,
                      minFontSize: 8,
                    ),
                    // One workout at a time: resume the running one instead.
                    onPressed: state.active != null
                        ? null
                        : () async {
                            await cubit.startEmptyWorkout();
                            if (context.mounted) _openActive(context);
                          },
                  ),
                ),
              ],
            ),
            const SizedBox(height: Dimens.spacing8),
            if (state.routines.isEmpty) ...[
              // The first-visit card already explains this.
              if (!isNewUser)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: Dimens.spacing16,
                  ),
                  child: Text(
                    'Create a workout with its exercises and sets. When you do '
                    'it, you log the reps for each set.',
                    textAlign: TextAlign.center,
                    style: text.bodyMedium?.copyWith(
                      color: mutedColor(context),
                    ),
                  ),
                ),
            ] else
              for (final r in state.routines)
                _WorkoutTile(routine: r, canStart: state.active == null),
            const SizedBox(height: Dimens.spacing16),
            Text('History', style: text.titleMedium),
            const SizedBox(height: Dimens.spacing8),
            if (state.sessions.isEmpty && state.restDays.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: Dimens.spacing16),
                child: Text(
                  'Finished workouts show up here.',
                  textAlign: TextAlign.center,
                  style: text.bodyMedium?.copyWith(color: mutedColor(context)),
                ),
              )
            else
              ..._recentHistory(context, state),
          ],
        );
      },
    );
  }
}

Future<void> _reorderWorkouts(
  BuildContext context,
  List<Routine> routines,
) async {
  final cubit = context.read<GymCubit>();
  final order = await showReorderSheet(
    context,
    title: 'Reorder Workouts',
    items: [for (final r in routines) r.name],
  );
  if (order != null) {
    await cubit.reorderRoutines([for (final i in order) routines[i]]);
  }
}

void _openEditor(BuildContext context, {Routine? existing}) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => WorkoutEditorScreen(existing: existing),
    ),
  );
}

void _openActive(BuildContext context) {
  Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => const ActiveWorkoutScreen()));
}

class _ActiveCard extends StatelessWidget {
  final WorkoutSession session;
  const _ActiveCard({required this.session});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // Skipped exercises are left out of the count.
    final counted = session.exercises.where((e) => !e.skipped);
    final done = counted.fold<int>(
      0,
      (n, e) => n + e.sets.where((s) => s.done).length,
    );
    final total = counted.fold<int>(0, (n, e) => n + e.sets.length);
    return AppCard(
      color: scheme.primaryContainer,
      onTap: () => _openActive(context),
      padding: const EdgeInsets.all(Dimens.spacing20),
      child: Row(
        children: [
          if (!isNarrow(context)) ...[
            Icon(
              Icons.fitness_center_rounded,
              color: scheme.onPrimaryContainer,
            ),
            const SizedBox(width: Dimens.spacing16),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'In Progress',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: scheme.onPrimaryContainer,
                  ),
                ),
                Text(
                  '${session.name} · $done of $total sets done',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: scheme.onPrimaryContainer,
                  ),
                ),
              ],
            ),
          ),
          FilledButton(
            onPressed: () => _openActive(context),
            child: const Text('Resume'),
          ),
        ],
      ),
    );
  }
}

class _WorkoutTile extends StatelessWidget {
  final Routine routine;
  final bool canStart;
  const _WorkoutTile({required this.routine, required this.canStart});

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<GymCubit>();
    final text = Theme.of(context).textTheme;
    final sets = routine.exercises.fold<int>(0, (n, e) => n + e.sets.length);
    return Padding(
      padding: const EdgeInsets.only(bottom: Dimens.spacing8),
      child: AppCard(
        // Tapping a workout only shows what is in it; Start begins it.
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => WorkoutDetailScreen(routineId: routine.id),
          ),
        ),
        padding: const EdgeInsets.fromLTRB(
          Dimens.spacing16,
          Dimens.spacing12,
          Dimens.spacing4,
          Dimens.spacing12,
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(routine.name, style: text.titleSmall),
                  const SizedBox(height: 2),
                  Text(
                    '${counted(routine.exercises.length, 'exercise')} · ${counted(sets, 'set')}',
                    style: text.bodySmall?.copyWith(color: mutedColor(context)),
                  ),
                  Text(
                    routine.exercises.map((e) => e.name).join(', '),
                    style: text.bodySmall?.copyWith(color: mutedColor(context)),
                  ),
                ],
              ),
            ),
            FilledButton.tonal(
              onPressed: canStart
                  ? () async {
                      await cubit.startFromRoutine(routine);
                      if (context.mounted) _openActive(context);
                    }
                  : null,
              child: const Text('Start'),
            ),
            PopupMenuButton<String>(
              tooltip: 'More',
              onSelected: (v) async {
                if (v == 'edit') _openEditor(context, existing: routine);
                if (v == 'delete') {
                  final ok = await showConfirmDialog(
                    context,
                    title: 'Delete "${routine.name}"?',
                    content: 'Workouts you already logged stay in History.',
                    confirmLabel:
                        Localizations.of<S>(context, S)?.dialogDeleteLabel ??
                        'Delete',
                    destructive: true,
                  );
                  if (ok) cubit.deleteRoutine(routine.id);
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'edit', child: Text('Edit')),
                PopupMenuItem(value: 'delete', child: Text('Delete')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// This week's totals and how the sets were spread over muscle groups.
class _WeekCard extends StatelessWidget {
  final List<WorkoutSession> sessions;
  const _WeekCard({required this.sessions});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final now = DateTime.now();
    final weekStart = DateTime(
      now.year,
      now.month,
      now.day - (now.weekday - DateTime.monday),
    );
    final week = [
      for (final s in sessions)
        if (!s.startedAt.isBefore(weekStart)) s,
    ];
    final counts = setsPerMuscle(week).entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return AppCard(
      padding: const EdgeInsets.all(Dimens.spacing20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('This Week', style: text.titleMedium),
          const SizedBox(height: Dimens.spacing12),
          GymStats([
              ('Workouts', '${week.length}'),
              ('Sets',
                '${week.fold(0, (n, s) => n + sessionSetCount(s))}',
              ),
          ]),
          if (counts.isNotEmpty) ...[
            const SizedBox(height: Dimens.spacing16),
            for (final e in counts.take(6))
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: [
                    SizedBox(
                      width: 96,
                      child: Text(e.key.label, style: text.bodySmall),
                    ),
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(
                          value: e.value / counts.first.value,
                          minHeight: 8,
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 32,
                      child: Text(
                        '${e.value}',
                        textAlign: TextAlign.end,
                        style: text.bodySmall,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}

/// Log today as a rest day, or another day with the date picker.
class _RestDayCard extends StatelessWidget {
  final Set<String> restDays;
  const _RestDayCard({required this.restDays});

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<GymCubit>();
    final today = DateTime.now();
    final isRest = restDays.contains(GymCubit.dayKey(today));
    // Large text on a small phone: the words need the icon's place.
    final roomy =
        MediaQuery.sizeOf(context).width /
            MediaQuery.textScalerOf(context).scale(1) >=
        320;
    return AppCard(
      padding: const EdgeInsets.symmetric(
        horizontal: Dimens.spacing16,
        vertical: Dimens.spacing4,
      ),
      child: Row(
        children: [
          if (roomy) ...[
            const Icon(Icons.self_improvement_rounded),
            const SizedBox(width: Dimens.spacing12),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AutoSizeText(
                  'Rest Day Today',
                  maxLines: 2,
                  minFontSize: 9,
                  stepGranularity: 0.5,
                  wrapWords: false,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ],
            ),
          ),
          TextButton.icon(
            icon: const Icon(Icons.edit_calendar_rounded, size: 18),
            label: const Text('Past Day'),
            onPressed: () => _pickOtherDay(context, cubit),
          ),
          Switch(
            value: isRest,
            onChanged: (value) => cubit.setRestDay(today, value),
          ),
        ],
      ),
    );
  }

  Future<void> _pickOtherDay(BuildContext context, GymCubit cubit) async {
    final day = await showDatePicker(
      builder: fitPicker,
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
      helpText: 'Log a Rest Day',
    );
    if (day != null) await cubit.setRestDay(day, true);
  }
}

/// Shown on a first visit, before anything is planned or logged.
class _GettingStartedCard extends StatelessWidget {
  const _GettingStartedCard();

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final accent = Theme.of(context).colorScheme.primary;
    Widget step(int n, String title, String body) => Padding(
      padding: const EdgeInsets.only(top: Dimens.spacing12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 12,
            backgroundColor: accent.withValues(alpha: 0.16),
            child: Text(
              '$n',
              style: text.labelMedium?.copyWith(
                color: Theme.of(context).colorScheme.primaryText,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(width: Dimens.spacing12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: text.titleSmall),
                Text(
                  body,
                  style: text.bodySmall?.copyWith(color: mutedColor(context)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    return AppCard(
      padding: const EdgeInsets.all(Dimens.spacing20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Track Your Training', style: text.titleMedium),
          step(
            1,
            'Create a Workout',
            'Add the exercises you do and how many sets of each.',
          ),
          step(
            2,
            'Start It',
            'Enter the weight and reps, and tick each set when it is done.',
          ),
          step(
            3,
            'Watch It Build Up',
            'Your history, progress and records appear here as you go. '
                'For a one-off session, use Quick workout.',
          ),
        ],
      ),
    );
  }
}

/// The latest [_recentCount] workouts and rest days, newest first, with a way
/// to open all of them.
const _recentCount = 10;

List<Widget> _recentHistory(BuildContext context, GymState state) {
  final all = historyEntries(state);
  return [
    for (final (session, restDay) in all.take(_recentCount))
      if (session != null)
        SessionTile(session: session, useLb: state.useLb)
      else
        RestDayTile(dayKey: restDay!),
    if (all.length > _recentCount)
      AppCard(
        padding: EdgeInsets.zero,
        child: ListTile(
          leading: const Icon(Icons.history_rounded),
          title: Text('See All (${all.length})'),
          subtitle: const Text('Search, sort and group your history'),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const HistoryScreen()),
          ),
        ),
      ),
  ];
}
