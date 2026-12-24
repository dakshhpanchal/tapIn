import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:opennutritracker/core/presentation/widgets/app_card.dart';
import 'package:opennutritracker/core/styles/app_palette.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/weighing/weighing_flow.dart';
import 'package:opennutritracker/features/weighing/weighing_store.dart';
import 'package:opennutritracker/generated/l10n.dart';

/// On Home: each food weighed before use, until its after-weight is in, so
/// the user need not find the food again to finish it.
class PendingWeighingsCard extends StatelessWidget {
  const PendingWeighingsCard({super.key});

  @override
  Widget build(BuildContext context) {
    // Left out where the store is not set up, as in a test of another part.
    if (!locator.isRegistered<WeighingStore>()) return const SizedBox.shrink();
    final store = locator<WeighingStore>();
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final waiting = store.all;
        if (waiting.isEmpty) return const SizedBox.shrink();
        final s = S.of(context);
        final theme = Theme.of(context);
        final isDark = theme.brightness == Brightness.dark;
        final palette = isDark ? AppPalette.dark : AppPalette.light;
        final locale = Localizations.localeOf(context).toString();
        final time = DateFormat.jm(locale);
        final grams = NumberFormat.decimalPattern(locale);
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: AppCard(
            padding: const EdgeInsets.symmetric(vertical: Dimens.spacing4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final w in waiting)
                  Semantics(
                    identifier: 'weighing-pending-${w.key}',
                    container: true,
                    child: ListTile(
                      leading: Icon(
                        Icons.scale_rounded,
                        color: theme.colorScheme.primary,
                      ),
                      title: Text(
                        w.meal.name ?? '',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        s.weighPendingSubtitle(
                          '${grams.format(w.beforeGrams)} g',
                          time.format(w.weighedAt),
                        ),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: palette.textMuted,
                        ),
                      ),
                      onTap: () => finishWeighing(context, w),
                      trailing: Semantics(
                        identifier: 'weighing-cancel-${w.key}',
                        container: true,
                        child: IconButton(
                          tooltip: s.weighCancelTooltip,
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () => store.remove(w.key),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
