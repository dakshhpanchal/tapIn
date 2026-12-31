import 'package:flutter/material.dart';

/// The RIR column's name; a tap says what it stands for.
class RirLabel extends StatelessWidget {
  const RirLabel({super.key});

  @override
  Widget build(BuildContext context) => Semantics(
    identifier: 'rir-help',
    child: const Tooltip(
      message: 'Reps in reserve: how many more you could have done',
      triggerMode: TooltipTriggerMode.tap,
      showDuration: Duration(seconds: 4),
      child: Text('RIR'),
    ),
  );
}
