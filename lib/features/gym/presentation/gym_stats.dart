import 'package:flutter/material.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/features/gym/presentation/gym_format.dart';

/// Numbers with their names underneath, on one line in equal columns.
class GymStats extends StatelessWidget {
  final List<(String label, String value)> stats;

  const GymStats(this.stats, {super.key});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    Widget line(String s, TextStyle? style) => FittedBox(
      fit: BoxFit.scaleDown,
      alignment: AlignmentDirectional.centerStart,
      child: Text(s, maxLines: 1, style: style),
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (i, (label, value)) in stats.indexed) ...[
          if (i > 0) const SizedBox(width: Dimens.spacing12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                line(value, text.titleLarge),
                line(
                  label,
                  text.bodySmall?.copyWith(color: mutedColor(context)),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
