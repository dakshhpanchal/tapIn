import 'package:flutter/material.dart';

/// A dialog title with an action beside it. The action moves under the title
/// when both do not fit on one line, so the title is never cut.
class TitleWithReset extends StatelessWidget {
  final String title;
  final Widget action;

  const TitleWithReset({super.key, required this.title, required this.action});

  @override
  Widget build(BuildContext context) => Wrap(
    // No `spacing`: Wrap leaves it out of its own width, so a dialog that
    // fits the title and action exactly would still break the line.
    alignment: WrapAlignment.spaceBetween,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [Text(title), action],
  );
}
