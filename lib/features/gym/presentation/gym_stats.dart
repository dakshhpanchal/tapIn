import 'package:flutter/material.dart';
import 'package:auto_size_text/auto_size_text.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/core/utils/narrow.dart';
import 'package:opennutritracker/features/gym/presentation/gym_format.dart';

/// Numbers with their names underneath, on one line in equal columns; two in a
/// row on a narrow screen, where more would be too small to read.
class GymStats extends StatelessWidget {
  final List<(String label, String value)> stats;

  const GymStats(this.stats, {super.key});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    // One text size for all the numbers, and one for all the labels.
    final values = AutoSizeGroup();
    final labels = AutoSizeGroup();
    Widget line(String s, TextStyle? style, AutoSizeGroup group) =>
        AutoSizeText(
          s,
          group: group,
          maxLines: 1,
          minFontSize: 6,
          stepGranularity: 0.5,
          style: style,
        );
    final perRow = isNarrow(context) && stats.length > 2 ? 2 : stats.length;
    return Column(
      children: [
        for (var from = 0; from < stats.length; from += perRow) ...[
          if (from > 0) const SizedBox(height: Dimens.spacing12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = from; i < from + perRow; i++) ...[
                if (i > from) const SizedBox(width: Dimens.spacing12),
                Expanded(
                  child: i >= stats.length
                      ? const SizedBox.shrink()
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            line(stats[i].$2, text.titleLarge, values),
                            line(
                              stats[i].$1,
                              text.bodySmall?.copyWith(
                                color: mutedColor(context),
                              ),
                              labels,
                            ),
                          ],
                        ),
                ),
              ],
            ],
          ),
        ],
      ],
    );
  }
}
