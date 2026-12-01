// Ported from Loop Habit Tracker 2.3.1 (https://github.com/iSoron/uhabits),
// copyright (C) Alinson Santos Xavier and contributors, GPL-3.0-or-later.

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:opennutritracker/core/styles/app_palette.dart';
import 'package:opennutritracker/features/habits/presentation/loop_theme.dart';

/// Loop's twenty habit colours, for light and dark.
const habitColorsLight = [
  Color(0xFFD32F2F), Color(0xFFE64A19), Color(0xFFF57C00), Color(0xFFFF8F00), //
  Color(0xFFF9A825), Color(0xFFAFB42B), Color(0xFF7CB342), Color(0xFF388E3C), //
  Color(0xFF00897B), Color(0xFF00ACC1), Color(0xFF039BE5), Color(0xFF1976D2), //
  Color(0xFF303F9F), Color(0xFF5E35B1), Color(0xFF8E24AA), Color(0xFFD81B60), //
  Color(0xFF5D4037), Color(0xFF424242), Color(0xFF757575), Color(0xFF9E9E9E),
];
const habitColorsDark = [
  Color(0xFFEF9A9A), Color(0xFFFFAB91), Color(0xFFFFCC80), Color(0xFFFFECB3), //
  Color(0xFFFFF59D), Color(0xFFE6EE9C), Color(0xFFC5E1A5), Color(0xFF69F0AE), //
  Color(0xFF80CBC4), Color(0xFF80DEEA), Color(0xFF81D4FA), Color(0xFF64B5F6), //
  Color(0xFF9FA8DA), Color(0xFFB39DDB), Color(0xFFCE93D8), Color(0xFFF48FB1), //
  Color(0xFFBCAAA4), Color(0xFFF5F5F5), Color(0xFFE0E0E0), Color(0xFF9E9E9E),
];

Color habitColor(BuildContext context, int index) {
  final colors = Theme.of(context).brightness == Brightness.dark
      ? habitColorsDark
      : habitColorsLight;
  return colors[index.clamp(0, colors.length - 1)];
}

AppPalette paletteOf(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
    ? AppPalette.dark
    : AppPalette.light;

/// 1500 as "1.5k", 12.34 as "12.3".
String shortNumber(double v) {
  String trimmed(int digits) {
    final s = v.toStringAsFixed(digits);
    return s.contains('.')
        ? s.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '')
        : s;
  }

  if (v >= 1e9) return '${(v / 1e9).toStringAsFixed(1)}G';
  if (v >= 1e8) return '${(v / 1e6).toStringAsFixed(0)}M';
  if (v >= 1e6) return '${(v / 1e6).toStringAsFixed(1)}M';
  if (v >= 1e5) return '${(v / 1e3).toStringAsFixed(0)}k';
  if (v >= 1e3) return '${(v / 1e3).toStringAsFixed(1)}k';
  if (v >= 1e2) return v.round().toString();
  if (v >= 1e1) return trimmed(1);
  return trimmed(2);
}

/// The score ring before a habit's name.
class ScoreRing extends StatelessWidget {
  final double score;
  final Color color;
  final double size;
  final double thickness;

  /// Not in the sixteenths the list shows it in.
  final bool exact;

  const ScoreRing({
    super.key,
    required this.score,
    required this.color,
    this.size = 15,
    this.thickness = 3,
    this.exact = false,
  });

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: _RingPainter(
      exact ? score.clamp(0, 1) : (score.clamp(0, 1) * 16).round() / 16,
      color,
      LoopColors.of(context).contrast100.withValues(alpha: 0.15),
      thickness,
    ),
  );
}

class _RingPainter extends CustomPainter {
  final double score;
  final Color color;
  final Color track;
  final double thickness;

  const _RingPainter(this.score, this.color, this.track, this.thickness);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = thickness;
    final rect = (Offset.zero & size).deflate(thickness / 2);
    canvas.drawOval(rect, paint..color = track);
    canvas.drawArc(
      rect,
      -math.pi / 2,
      2 * math.pi * score,
      false,
      paint..color = color,
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.score != score || old.color != color || old.track != track;
}
