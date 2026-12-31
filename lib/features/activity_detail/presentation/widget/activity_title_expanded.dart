import 'package:auto_size_text/auto_size_text.dart';
import 'package:flutter/material.dart';
import 'package:opennutritracker/core/domain/entity/physical_activity_entity.dart';

class ActivityTitleExpanded extends StatelessWidget {
  final PhysicalActivityEntity activity;

  const ActivityTitleExpanded({super.key, required this.activity});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final onSurface = Theme.of(context).colorScheme.onSurface;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Flexible(
              child: AutoSizeText(
                activity.getName(context),
                maxLines: 2,
                minFontSize: 12,
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
                style: text.displaySmall?.copyWith(color: onSurface),
              ),
            ),
            const SizedBox(height: 4),
            Flexible(
              child: AutoSizeText(
                activity.getDescription(context),
                maxLines: 5,
                minFontSize: 10,
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
                style: text.titleMedium?.copyWith(
                  color: onSurface.withValues(alpha: 0.7),
                ),
              ),
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }
}
