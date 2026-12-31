import 'package:flutter/material.dart';
import 'package:opennutritracker/core/data/data_source/health/health_connect_workout_reader.dart';
import 'package:opennutritracker/core/data/data_source/health/health_service.dart';
import 'package:opennutritracker/core/domain/entity/config_entity.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/core/utils/reload_diary_and_trends.dart';
import 'package:opennutritracker/features/habits/data/steps_habit_sync.dart';
import 'package:opennutritracker/features/habits/domain/habit.dart';
import 'package:opennutritracker/features/habits/presentation/habits_cubit.dart';
import 'package:opennutritracker/features/home/presentation/bloc/home_bloc.dart';
import 'package:opennutritracker/features/settings/presentation/bloc/settings_bloc.dart';
import 'package:opennutritracker/features/steps/data/steps_health_sync.dart';
import 'package:opennutritracker/features/steps/presentation/steps_dialog.dart';
import 'package:opennutritracker/generated/l10n.dart';

/// The Settings actions for steps, kept out of the long settings screen.
class StepsSettingsActions {
  final SettingsBloc settingsBloc;

  const StepsSettingsActions(this.settingsBloc);

  List<Habit> get _habits => locator.isRegistered<HabitsCubit>()
      ? locator<HabitsCubit>().state.habits
      : const [];

  Habit? habitById(String? id) =>
      id == null ? null : _habits.where((h) => h.id == id).firstOrNull;

  Future<void> _reloadAll() async {
    if (locator.isRegistered<StepsHabitSync>()) {
      await locator<StepsHabitSync>().reload();
    }
    settingsBloc.add(LoadSettingsEvent());
    if (locator.isRegistered<HomeBloc>()) {
      locator<HomeBloc>().add(const LoadItemsEvent());
    }
    reloadDiaryAndTrends();
  }

  Future<void> setTrackSteps(
    BuildContext context,
    bool value, {
    String? linkedHabitId,
  }) async {
    await settingsBloc.setTrackSteps(value);
    await _reloadAll();
    if (!value || linkedHabitId != null || !context.mounted) return;
    // A habit that already counts steps is offered once, when steps are
    // turned on.
    final match = StepsHabitSync.candidates(
      _habits,
    ).where(StepsHabitSync.looksLikeSteps).firstOrNull;
    if (match == null) return;
    final s = S.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        title: Text(s.stepsHabitLinkTitle),
        content: Text(s.stepsHabitLinkBody(match.name)),
        actions: [
          Semantics(
            identifier: 'steps-habit-link-cancel',
            container: true,
            child: TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(s.dialogCancelLabel),
            ),
          ),
          Semantics(
            identifier: 'steps-habit-link-ok',
            container: true,
            child: FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(s.stepsHabitLinkAction),
            ),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    await linkHabit(context, match);
  }

  Future<void> linkHabit(BuildContext context, Habit habit) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final s = S.of(context);
    final copied = await locator<StepsHabitSync>().link(habit.id);
    await _reloadAll();
    messenger?.showSnackBar(
      SnackBar(content: Text(s.stepsHabitCopied(copied, habit.name))),
    );
  }

  Future<void> pickHabit(BuildContext context, String? currentId) async {
    final s = S.of(context);
    final options = StepsHabitSync.candidates(_habits);
    // '' means None; null means the dialog was dismissed.
    final picked = await showDialog<String>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: Text(s.settingsStepsHabit),
        children: [
          for (final (id, name) in [
            ('', s.settingsStepsHabitNone),
            for (final h in options) (h.id, h.name),
          ])
            Semantics(
              identifier: 'steps-habit-option-${id.isEmpty ? 'none' : id}',
              container: true,
              child: SimpleDialogOption(
                onPressed: () => Navigator.of(dialogContext).pop(id),
                child: Row(
                  children: [
                    Expanded(child: Text(name)),
                    if ((currentId ?? '') == id)
                      Icon(
                        Icons.check_rounded,
                        color: Theme.of(dialogContext).colorScheme.primary,
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
    if (picked == null || picked == (currentId ?? '') || !context.mounted) {
      return;
    }
    if (picked.isEmpty) {
      await locator<StepsHabitSync>().unlink();
      await _reloadAll();
      return;
    }
    final habit = habitById(picked);
    if (habit != null) await linkHabit(context, habit);
  }

  /// Asks first, then for the permission; on only when it is granted.
  Future<void> setHealthSync(BuildContext context, bool value) async {
    if (!value) {
      await settingsBloc.setStepsHealthSync(false);
      await _reloadAll();
      return;
    }
    final s = S.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    final health = locator<HealthService>();
    if (!await health.isAvailable()) {
      messenger?.showSnackBar(
        SnackBar(content: Text(s.stepsHealthUnavailable)),
      );
      return;
    }
    if (!context.mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        title: Text(s.stepsHealthDisclosureTitle),
        content: Text(s.stepsHealthDisclosureBody),
        actions: [
          Semantics(
            identifier: 'steps-health-disclosure-cancel',
            container: true,
            child: TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(s.dialogCancelLabel),
            ),
          ),
          Semantics(
            identifier: 'steps-health-disclosure-continue',
            container: true,
            child: FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(s.healthSyncDisclosureContinueAction),
            ),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final granted = await health.requestStepsPermission();
    if (!granted) {
      messenger?.showSnackBar(
        SnackBar(
          content: Text(s.stepsHealthDenied),
          action: SnackBarAction(
            label: s.stepsHealthOpen,
            onPressed: HealthConnectWorkoutReader.openPermissions,
          ),
        ),
      );
      return;
    }
    await settingsBloc.setStepsHealthSync(true);
    final days = await locator<StepsHealthSync>().sync(force: true);
    await _reloadAll();
    messenger?.showSnackBar(
      SnackBar(
        content: Text(
          days == 0 ? s.stepsHealthNothing : s.stepsHealthSynced(days),
        ),
      ),
    );
  }

  Future<void> editGoal(BuildContext context, int current) async {
    final result = await showStepsDialog(
      context,
      title: S.of(context).settingsStepGoal,
      initial: current,
      allowClear: false,
      min: ConfigEntity.minDailyStepGoal,
      max: ConfigEntity.maxDailyStepGoal,
      identifier: 'step-goal-dialog',
    );
    final steps = result?.steps;
    if (steps == null) return;
    await settingsBloc.setDailyStepGoal(steps);
    await _reloadAll();
  }
}
