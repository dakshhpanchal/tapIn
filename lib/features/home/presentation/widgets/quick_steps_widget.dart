import 'package:flutter/material.dart';
import 'package:opennutritracker/core/presentation/widgets/app_card.dart';
import 'package:opennutritracker/core/styles/app_palette.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/home/presentation/bloc/home_bloc.dart';
import 'package:opennutritracker/features/steps/presentation/steps_dialog.dart';
import 'package:opennutritracker/generated/l10n.dart';

/// The day's steps against the goal, as a row under the dashboard.
/// Tapping sets the day's total.
class QuickStepsWidget extends StatelessWidget {
  final int? stepsToday;
  final int stepGoal;

  /// Inside the dashboard card: a muted subcard with no outer padding.
  final bool embedded;

  const QuickStepsWidget({
    super.key,
    required this.stepsToday,
    required this.stepGoal,
    this.embedded = false,
  });

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final label = s.stepsChipLabel(
      formatSteps(context, stepsToday ?? 0),
      formatSteps(context, stepGoal),
    );
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final palette = isDark ? AppPalette.dark : AppPalette.light;
    final accent = Theme.of(context).colorScheme.primary;
    final textTheme = Theme.of(context).textTheme;
    final reached = (stepsToday ?? 0) >= stepGoal;

    final progress = stepGoal <= 0
        ? 0.0
        : ((stepsToday ?? 0) / stepGoal).clamp(0.0, 1.0);

    final card = Semantics(
        identifier: 'home-steps-chip',
        button: true,
        child: AppCard(
          onTap: () => _edit(context),
          color: embedded ? palette.surfaceMuted : null,
          bordered: !embedded,
          borderRadius: embedded ? Dimens.radiusM : Dimens.radiusL,
          padding: const EdgeInsets.symmetric(
            horizontal: Dimens.spacing16,
            vertical: Dimens.spacing12,
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(Dimens.spacing8),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  reached
                      ? Icons.check_circle_rounded
                      : Icons.directions_walk_rounded,
                  size: 20,
                  color: accent,
                ),
              ),
              const SizedBox(width: Dimens.spacing12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.titleSmall?.copyWith(
                        color: palette.textStrong,
                      ),
                    ),
                    const SizedBox(height: Dimens.spacing8),
                    // The label already says it; don't read "14" first.
                    ExcludeSemantics(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: progress,
                          minHeight: 6,
                          color: accent,
                          backgroundColor: embedded
                              ? palette.surface
                              : palette.border,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: Dimens.spacing8),
              Icon(Icons.edit_rounded, size: 18, color: palette.textMuted),
            ],
          ),
        ),
      );
    if (embedded) return card;
    // On its own: a full-width row, like Today's workout row.
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: Dimens.spacing16,
        vertical: Dimens.spacing4,
      ),
      child: card,
    );
  }

  Future<void> _edit(BuildContext context) async {
    final result = await showStepsDialog(
      context,
      title: S.of(context).stepsDialogTitle,
      initial: stepsToday,
      identifier: 'home-steps-dialog',
    );
    if (result == null) return;
    await locator<HomeBloc>().setStepsToday(result.steps);
  }
}
