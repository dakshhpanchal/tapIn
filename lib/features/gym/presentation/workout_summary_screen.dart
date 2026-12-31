import 'package:flutter/material.dart';
import 'package:opennutritracker/core/presentation/widgets/page_title.dart';
import 'package:opennutritracker/core/presentation/widgets/app_card.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/features/gym/domain/gym_calc.dart';
import 'package:opennutritracker/features/gym/presentation/gym_cubit.dart';
import 'package:opennutritracker/features/gym/presentation/gym_format.dart';
import 'package:opennutritracker/features/gym/presentation/gym_stats.dart';

/// Shown right after a workout is finished: the totals and any records set.
class WorkoutSummaryScreen extends StatelessWidget {
  final FinishedWorkout finished;
  const WorkoutSummaryScreen({super.key, required this.finished});

  static String _recordText(Set<RecordKind> kinds) => [
    if (kinds.contains(RecordKind.weight)) 'Heaviest Weight',
    if (kinds.contains(RecordKind.reps)) 'More reps at your heaviest weight',
  ].join(' · ');

  @override
  Widget build(BuildContext context) {
    final session = finished.session;
    // A heavier weight, or more reps at the heaviest weight, is a record; the
    // estimates are not shown.
    final weightRecords = {
      for (final r in finished.records.entries)
        if (r.value.contains(RecordKind.weight) ||
            r.value.contains(RecordKind.reps))
          r.key: r.value,
    };
    final text = Theme.of(context).textTheme;
    final accent = Theme.of(context).colorScheme.primary;
    return Scaffold(
      appBar: AppBar(title: const PageTitle('Workout Complete')),
      body: ListView(
        padding: const EdgeInsets.all(Dimens.spacing16),
        children: [
          AppCard(
            padding: const EdgeInsets.all(Dimens.spacing20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(session.name, style: text.titleLarge),
                const SizedBox(height: Dimens.spacing4),
                Text(
                  dateText(session.startedAt),
                  style: text.bodyMedium?.copyWith(color: mutedColor(context)),
                ),
                const SizedBox(height: Dimens.spacing16),
                GymStats([
                    ('Time', formatDuration(session.duration)),
                    ('Sets', '${sessionSetCount(session)}'),
                    ('Exercises', '${session.exercises.length}'),
                ]),
              ],
            ),
          ),
          if (weightRecords.isNotEmpty) ...[
            const SizedBox(height: Dimens.spacing16),
            AppCard(
              padding: const EdgeInsets.all(Dimens.spacing20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.emoji_events_rounded, color: accent),
                      const SizedBox(width: Dimens.spacing8),
                      Text('New Records', style: text.titleMedium),
                    ],
                  ),
                  const SizedBox(height: Dimens.spacing12),
                  for (final e in session.exercises)
                    if (weightRecords[e.exerciseId] case final kinds?)
                      Padding(
                        padding: const EdgeInsets.only(bottom: Dimens.spacing8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(e.name, style: text.titleSmall),
                            Text(
                              _recordText(kinds),
                              style: text.bodySmall?.copyWith(
                                color: mutedColor(context),
                              ),
                            ),
                          ],
                        ),
                      ),
                ],
              ),
            ),
          ],
          const SizedBox(height: Dimens.spacing24),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Done'),
          ),
        ],
      ),
    );
  }
}
