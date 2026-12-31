import 'package:flutter/material.dart';

/// The tapIn mark: two halves of a T that meet in the middle. The left half is
/// black on light and white on dark, the right half is always the brand orange,
/// whatever accent the user picked.
class TapInLogo extends StatelessWidget {
  static const orange = Color(0xFFE4713D);
  static const black = Color(0xFF0E0E11);

  final double size;

  /// How far the halves still are from each other, 0 when joined.
  final double gap;

  const TapInLogo({super.key, required this.size, this.gap = 0});

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: _MarkPainter(
      left: Theme.of(context).brightness == Brightness.dark
          ? Colors.white
          : black,
      gap: gap,
    ),
  );
}

class _MarkPainter extends CustomPainter {
  final Color left;
  final double gap;

  const _MarkPainter({required this.left, required this.gap});

  // Drawn on a 100 x 100 field, as in tools/icons/mark-on-dark.svg.
  static final Path _half = Path()
    ..moveTo(3, 10)
    ..lineTo(46.5, 10)
    ..lineTo(46.5, 77)
    ..lineTo(26, 90)
    ..lineTo(26, 35)
    ..lineTo(17.5, 35)
    ..close();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 100, size.height / 100);
    canvas.save();
    canvas.translate(-gap, 0);
    canvas.drawPath(_half, Paint()..color = left);
    canvas.restore();
    canvas.translate(100 + gap, 0);
    canvas.scale(-1, 1);
    canvas.drawPath(_half, Paint()..color = TapInLogo.orange);
  }

  @override
  bool shouldRepaint(_MarkPainter old) => old.left != left || old.gap != gap;
}
