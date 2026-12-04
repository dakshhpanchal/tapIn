import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

/// The pop-up over a chart, the same on every chart: the value in bold, and
/// under it what it is for, such as the day.
abstract final class ChartTooltip {
  static Color background(BuildContext context) =>
      Theme.of(context).colorScheme.inverseSurface;

  static TextStyle _value(BuildContext context) =>
      (Theme.of(context).textTheme.labelLarge ?? const TextStyle()).copyWith(
        color: Theme.of(context).colorScheme.onInverseSurface,
        fontWeight: FontWeight.w800,
      );

  static TextStyle _note(BuildContext context) =>
      (Theme.of(context).textTheme.labelSmall ?? const TextStyle()).copyWith(
        color: Theme.of(
          context,
        ).colorScheme.onInverseSurface.withValues(alpha: 0.75),
        fontWeight: FontWeight.w600,
      );

  static List<TextSpan> _under(BuildContext context, String? note) => [
    if (note != null && note.isNotEmpty)
      TextSpan(text: '\n$note', style: _note(context)),
  ];

  static LineTooltipItem line(
    BuildContext context,
    String value, {
    String? note,
  }) => LineTooltipItem(
    value,
    _value(context),
    children: _under(context, note),
  );

  static BarTooltipItem bar(
    BuildContext context,
    String value, {
    String? note,
  }) => BarTooltipItem(
    value,
    _value(context),
    children: _under(context, note),
  );

  static LineTouchTooltipData lineData(
    BuildContext context,
    List<LineTooltipItem?> Function(List<LineBarSpot>) items,
  ) => LineTouchTooltipData(
    fitInsideHorizontally: true,
    fitInsideVertically: true,
    getTooltipColor: (_) => background(context),
    tooltipBorderRadius: BorderRadius.circular(8),
    getTooltipItems: items,
  );

  static BarTouchTooltipData barData(
    BuildContext context,
    BarTooltipItem? Function(BarChartGroupData, int, BarChartRodData, int)
    item,
  ) => BarTouchTooltipData(
    fitInsideHorizontally: true,
    fitInsideVertically: true,
    getTooltipColor: (_) => background(context),
    tooltipBorderRadius: BorderRadius.circular(8),
    getTooltipItem: item,
  );
}
