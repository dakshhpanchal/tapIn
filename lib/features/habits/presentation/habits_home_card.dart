import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:opennutritracker/core/presentation/widgets/app_card.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/habits/presentation/habit_screen.dart';
import 'package:opennutritracker/features/habits/presentation/habit_style.dart';
import 'package:opennutritracker/features/habits/presentation/habits_cubit.dart';
import 'package:opennutritracker/features/habits/presentation/habit_cell.dart';

/// Home: today's habits, to tick off. Nothing where there are none.
class HabitsHomeCard extends StatefulWidget {
  /// Only for tests; the app's own is used otherwise.
  final HabitsCubit? cubit;

  const HabitsHomeCard({super.key, this.cubit});

  @override
  State<HabitsHomeCard> createState() => _HabitsHomeCardState();
}

class _HabitsHomeCardState extends State<HabitsHomeCard> {
  late final HabitsCubit? _cubit =
      widget.cubit ??
      (locator.isRegistered<HabitsCubit>() ? locator<HabitsCubit>() : null);
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final cubit = _cubit;
    if (cubit == null) return const SizedBox.shrink();
    return BlocBuilder<HabitsCubit, HabitsState>(
      bloc: cubit,
      builder: (context, state) {
        final habits = [
          for (final h in state.habits)
            if (!h.archived) h,
        ];
        if (habits.isEmpty) return const SizedBox.shrink();
        final done = habits.where((h) => h.isCompletedOn(state.today)).length;
        final scheme = Theme.of(context).colorScheme;
        final text = Theme.of(context).textTheme;
        return Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: Dimens.spacing16,
            vertical: Dimens.spacing4,
          ),
          child: AppCard(
            child: Column(
              children: [
                Semantics(
                  identifier: 'home-habits',
                  button: true,
                  expanded: _open,
                  child: InkWell(
                    onTap: () => setState(() => _open = !_open),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: Dimens.spacing16,
                        vertical: Dimens.spacing8,
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(Dimens.spacing8),
                            decoration: BoxDecoration(
                              color: scheme.primary.withValues(alpha: 0.14),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              Icons.task_alt_rounded,
                              size: 20,
                              color: scheme.primary,
                            ),
                          ),
                          const SizedBox(width: Dimens.spacing12),
                          Expanded(
                            child: Text(
                              done == habits.length
                                  ? 'All Habits Done'
                                  : '$done of ${habits.length} Habits Done',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: text.titleSmall,
                            ),
                          ),
                          Icon(
                            _open
                                ? Icons.expand_less_rounded
                                : Icons.expand_more_rounded,
                            color: scheme.onSurfaceVariant,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (_open)
                  for (final habit in habits)
                    Row(
                      children: [
                        Expanded(
                          child: Semantics(
                            identifier: 'home-habit-${habit.id}',
                            child: InkWell(
                              onTap: () => openHabit(context, habit.id),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: Dimens.spacing16,
                                  vertical: Dimens.spacing12,
                                ),
                                child: Row(
                                  children: [
                                    ScoreRing(
                                      score: habit.stats(state.today).score,
                                      color: habitColor(context, habit.color),
                                    ),
                                    const SizedBox(width: Dimens.spacing12),
                                    Expanded(
                                      child: Text(
                                        habit.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                        HabitCell(
                          habit: habit,
                          entry: habit.entryOn(state.today, state.today),
                          day: state.today,
                          color: habitColor(context, habit.color),
                          questionMarks: state.prefs.questionMarks,
                          today: state.today,
                          onTap: (_, {long = false}) => tapHabitDay(
                            context,
                            habit,
                            state.today,
                            long: long,
                          ),
                        ),
                        const SizedBox(width: Dimens.spacing8),
                      ],
                    ),
              ],
            ),
          ),
        );
      },
    );
  }
}
