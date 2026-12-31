import 'dart:async';

import 'package:flutter/material.dart';
import 'package:opennutritracker/core/presentation/widgets/tapin_logo.dart';
import 'package:opennutritracker/core/utils/navigation_options.dart';

/// First screen of the first run: the two halves of the tapIn mark slide in and
/// join, a soft ripple spreads, and the app moves on.
///
/// It sits on the app's own background, light or dark, which is also the colour
/// of the native launch screen, so the hand-off is seamless.
class SplashScreen extends StatefulWidget {
  /// Whether the user has already completed onboarding. Decides where the
  /// splash routes once the animation finishes.
  final bool userInitialized;

  const SplashScreen({super.key, required this.userInitialized});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  static const _markSize = 132.0;

  static const _startDelay = Duration(milliseconds: 250);
  static const _duration = Duration(milliseconds: 1200);
  static const _hold = Duration(milliseconds: 250);

  late final AnimationController _controller;
  late final Animation<double> _join;
  late final Animation<double> _ripple;
  Timer? _timer;
  bool _navigated = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: _duration);
    _join = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0, 0.5, curve: Curves.easeInCubic),
    );
    _ripple = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.5, 1, curve: Curves.easeOutCubic),
    );
    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        // A short beat on the finished logo before moving on.
        _timer = Timer(_hold, _goNext);
      }
    });

    // Honour the OS "reduce motion" setting: skip the animation and move on.
    final reduceMotion = WidgetsBinding
        .instance
        .platformDispatcher
        .accessibilityFeatures
        .disableAnimations;
    if (reduceMotion) {
      _controller.value = 1;
      _timer?.cancel();
      _timer = Timer(const Duration(milliseconds: 600), _goNext);
    } else {
      _timer = Timer(_startDelay, () {
        if (mounted) _controller.forward();
      });
    }
  }

  void _goNext() {
    if (_navigated || !mounted) return;
    _navigated = true;
    Navigator.of(context).pushReplacementNamed(
      widget.userInitialized
          ? NavigationOptions.mainRoute
          : NavigationOptions.onboardingRoute,
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) => CustomPaint(
          painter: _RipplePainter(_ripple.value),
          child: Opacity(
            opacity: (_join.value * 2).clamp(0.0, 1.0),
            child: TapInLogo(size: _markSize, gap: 40 * (1 - _join.value)),
          ),
        ),
      ),
    ),
  );
}

/// A thin ring spreading from the mark as its halves meet.
class _RipplePainter extends CustomPainter {
  final double t;

  const _RipplePainter(this.t);

  @override
  void paint(Canvas canvas, Size size) {
    if (t <= 0 || t >= 1) return;
    canvas.drawCircle(
      size.center(Offset.zero),
      size.width * (0.55 + 0.6 * t),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..color = TapInLogo.orange.withValues(alpha: 0.45 * (1 - t)),
    );
  }

  @override
  bool shouldRepaint(_RipplePainter old) => old.t != t;
}
