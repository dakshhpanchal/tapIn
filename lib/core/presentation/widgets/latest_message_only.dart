import 'package:flutter/material.dart';

/// Shows a new message at once and drops the ones before it. The stock
/// messenger queues them, so ten quick taps would keep repeating a message
/// long after, on every page opened meanwhile.
class LatestMessageOnly extends ScaffoldMessenger {
  const LatestMessageOnly({super.key, required super.child});

  @override
  ScaffoldMessengerState createState() => _LatestMessageOnlyState();
}

class _LatestMessageOnlyState extends ScaffoldMessengerState {
  @override
  ScaffoldFeatureController<SnackBar, SnackBarClosedReason> showSnackBar(
    SnackBar snackBar, {
    AnimationStyle? snackBarAnimationStyle,
  }) {
    clearSnackBars();
    return super.showSnackBar(
      snackBar,
      snackBarAnimationStyle: snackBarAnimationStyle,
    );
  }
}
