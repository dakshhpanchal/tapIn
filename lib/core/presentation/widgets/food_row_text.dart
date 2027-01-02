import 'dart:math' as math;

import 'package:auto_size_text/auto_size_text.dart';
import 'package:flutter/material.dart';
import 'package:opennutritracker/core/styles/app_palette.dart';
import 'package:opennutritracker/core/utils/energy_display.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/generated/l10n.dart';

/// The height of [lines] lines of [style] at the current text size.
double linesHeight(BuildContext context, TextStyle? style, [int lines = 1]) {
  final painter = TextPainter(
    text: TextSpan(text: 'X', style: style),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
  )..layout();
  final height = painter.height * lines;
  painter.dispose();
  return height.ceilToDouble();
}

/// "130 kcal / 100 g", so raw and cooked rice can be told apart before one is
/// opened. A food typed in as one serving, and a recipe that makes a number of
/// them, read per serving.
String foodEnergyText(BuildContext context, MealEntity meal) {
  final s = S.of(context);
  final serving = meal.source == MealSourceEntity.recipe
      ? meal.servingQuantity
      : null;
  final perServing = meal.isOneServing || (serving != null && serving > 0);
  final kcal100 = meal.nutriments.energyKcal100;
  final kcal = serving == null || kcal100 == null
      ? kcal100
      : kcal100 * serving / 100;
  final energy = kcal == null
      ? '–'
      : EnergyDisplay.formatWithUnit(context, kcal);
  if (perServing) return '$energy / 1 ${s.measureUnitServing(1)}';
  return '$energy / 100 ${meal.isLiquid ? s.milliliterUnit : s.gramUnit}';
}

/// [style], small enough for the calories of a recipe ("276 kcal / 1 serving",
/// the longest usual line) to fit in [width]. Every row uses it, so that foods
/// and recipes in one list have the same text size.
TextStyle? foodEnergyStyle(
  BuildContext context,
  TextStyle? style,
  double width,
) {
  final size = style?.fontSize;
  if (size == null) return style;
  final painter = TextPainter(
    text: TextSpan(
      text:
          '${EnergyDisplay.formatWithUnit(context, 888)}'
          ' / 1 ${S.of(context).measureUnitServing(1)}',
      style: style,
    ),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
  )..layout();
  final needed = painter.width;
  painter.dispose();
  if (needed <= width) return style;
  return style!.copyWith(
    fontSize: math.max(8, (size * width / needed * 2).floorToDouble() / 2),
  );
}

/// A food's name, with its brand in grey, on at most two lines. A long one
/// gets smaller rather than making its row taller than the others.
class FoodNameText extends StatelessWidget {
  final String name;
  final String? brand;
  final TextStyle? style;

  const FoodNameText({super.key, required this.name, this.brand, this.style});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final palette = isDark ? AppPalette.dark : AppPalette.light;
    final brand = this.brand?.trim() ?? '';
    return AutoSizeText.rich(
      TextSpan(
        text: name,
        children: [
          if (brand.isNotEmpty)
            TextSpan(
              text: ' $brand',
              style: TextStyle(
                color: palette.textMuted,
                fontWeight: FontWeight.w400,
              ),
            ),
        ],
      ),
      style: style,
      maxLines: 2,
      minFontSize: 9,
      stepGranularity: 0.5,
      overflow: TextOverflow.ellipsis,
    );
  }
}

/// The text of a food row: the name and one line under it. Always as tall as
/// two lines of name, so that every row in a list has the same height.
class FoodRowText extends StatelessWidget {
  final String name;
  final String? brand;
  final TextStyle? nameStyle;
  final Widget detail;
  final TextStyle? detailStyle;

  const FoodRowText({
    super.key,
    required this.name,
    this.brand,
    required this.nameStyle,
    required this.detail,
    required this.detailStyle,
  });

  @override
  Widget build(BuildContext context) => SizedBox(
    height:
        linesHeight(context, nameStyle, 2) +
        2 +
        linesHeight(context, detailStyle),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Flexible(
          child: FoodNameText(name: name, brand: brand, style: nameStyle),
        ),
        const SizedBox(height: 2),
        detail,
      ],
    ),
  );
}

/// One line under a food's name, smaller when it does not fit.
class FoodDetailText extends StatelessWidget {
  final String text;
  final TextStyle? style;

  const FoodDetailText(this.text, {super.key, this.style});

  @override
  Widget build(BuildContext context) => AutoSizeText(
    text,
    style: style,
    maxLines: 1,
    minFontSize: 8,
    stepGranularity: 0.5,
    overflow: TextOverflow.ellipsis,
  );
}
