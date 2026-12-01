import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

/// The burst of paper Loop answers a done habit with, over [child].
class Confetti extends StatefulWidget {
  final Widget child;

  const Confetti({super.key, required this.child});

  @override
  ConfettiState createState() => ConfettiState();
}

/// Moves as the konfetti library does: a sixtieth of a second at a time.
class _Piece {
  Offset at = Offset.zero;
  Offset velocity;
  double fall = 0;
  double turn = 0;
  double flip;
  final double size;
  final double mass;
  final bool round;
  final double spin;
  final double flipSpeed;
  final Color color;

  _Piece._(
    this.velocity,
    this.size,
    this.mass,
    this.round,
    this.spin,
    this.flipSpeed,
    this.flip,
    this.color,
  );

  factory _Piece(math.Random r, List<Color> colors) {
    final angle = r.nextDouble() * 2 * math.pi;
    final speed = r.nextDouble() * 16;
    final (size, mass) = const [
      (6.0, 4.0),
      (8.0, 5.0),
      (10.0, 6.0),
    ][r.nextInt(3)];
    return _Piece._(
      Offset(math.cos(angle), math.sin(angle)) * speed,
      size,
      mass,
      r.nextBool(),
      (r.nextDouble() - 0.5) * 0.2,
      0.05 + r.nextDouble() * 0.06,
      r.nextDouble(),
      colors[r.nextInt(colors.length)],
    );
  }

  void step() {
    fall += 0.02 / mass;
    velocity = (velocity + Offset(0, fall)) * 0.9;
    at += velocity;
    turn += spin;
    flip = (flip + flipSpeed) % 1;
  }
}

class _Burst {
  final Offset from;
  final List<_Piece> pieces;
  final Duration start;
  int frame = 0;

  _Burst(this.from, this.pieces, this.start);

  static const frames = 51;
}

class ConfettiState extends State<Confetti>
    with SingleTickerProviderStateMixin {
  final _bursts = <_Burst>[];
  final _repaint = ValueNotifier(0);
  Duration _now = Duration.zero;
  late final Ticker _ticker;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick);
  }

  /// [at] is in global coordinates.
  void burst(Offset at, Color color) {
    if (!mounted || MediaQuery.disableAnimationsOf(context)) return;
    final box = context.findRenderObject();
    if (box is! RenderBox) return;
    final random = math.Random();
    Color hue(double by) {
      final hsv = HSVColor.fromColor(color);
      return hsv.withHue((hsv.hue + by) % 360).toColor();
    }

    final colors = [hue(180), hue(20), hue(-20), color];
    if (!_ticker.isActive) {
      _now = Duration.zero;
      _ticker.start();
    }
    _bursts.add(
      _Burst(box.globalToLocal(at), [
        for (var i = 0; i < 25; i++) _Piece(random, colors),
      ], _now),
    );
  }

  void _tick(Duration elapsed) {
    _now = elapsed;
    for (final b in _bursts) {
      final due = (elapsed - b.start).inMicroseconds * 60 ~/ 1000000;
      while (b.frame < due && b.frame < _Burst.frames) {
        for (final p in b.pieces) {
          p.step();
        }
        b.frame++;
      }
    }
    _bursts.removeWhere((b) => b.frame >= _Burst.frames);
    if (_bursts.isEmpty) _ticker.stop();
    _repaint.value++;
  }

  @override
  void dispose() {
    _ticker.dispose();
    _repaint.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Positioned.fill(child: widget.child),
      Positioned.fill(
        child: IgnorePointer(
          // The list beneath is not drawn again for it.
          child: RepaintBoundary(child: CustomPaint(painter: _Painter(this))),
        ),
      ),
    ],
  );
}

class _Painter extends CustomPainter {
  final ConfettiState state;

  _Painter(this.state) : super(repaint: state._repaint);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();
    for (final b in state._bursts) {
      final alpha = 1 - b.frame / _Burst.frames;
      for (final p in b.pieces) {
        paint.color = p.color.withValues(alpha: alpha);
        final rect = Rect.fromCircle(center: Offset.zero, radius: p.size / 2);
        canvas
          ..save()
          ..translate(b.from.dx + p.at.dx, b.from.dy + p.at.dy)
          ..rotate(p.turn * 2 * math.pi)
          ..scale((p.flip - 0.5).abs() * 2, 1);
        p.round ? canvas.drawOval(rect, paint) : canvas.drawRect(rect, paint);
        canvas.restore();
      }
    }
  }

  @override
  bool shouldRepaint(_Painter old) => false;
}
