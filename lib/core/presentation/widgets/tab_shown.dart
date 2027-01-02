import 'package:flutter/widgets.dart';

/// Tells a main tab whether it is the one on screen. The tabs not shown stay
/// built, and can leave expensive work until they are.
class TabShown extends InheritedWidget {
  final bool shown;

  const TabShown({super.key, required this.shown, required super.child});

  /// True outside the main tabs.
  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<TabShown>()?.shown ?? true;

  @override
  bool updateShouldNotify(TabShown oldWidget) => shown != oldWidget.shown;
}
