import 'package:flutter/material.dart';

/// The time picker, never cut off on a small phone.
Future<TimeOfDay?> pickTime(
  BuildContext context, {
  required TimeOfDay initialTime,
}) => showTimePicker(
  context: context,
  initialTime: initialTime,
  builder: fitPicker,
);

/// The `builder` for Flutter's date and time pickers. They need 360 of width
/// and cut themselves off on a narrower phone; there they are laid out at 360
/// and drawn smaller.
Widget fitPicker(BuildContext context, Widget? child) {
  const wide = 360.0;
  final media = MediaQuery.of(context);
  if (child == null) return const SizedBox();
  if (media.size.width >= wide) return child;
  final scale = wide / media.size.width;
  final size = media.size * scale;
  return FittedBox(
    child: SizedBox.fromSize(
      size: size,
      child: MediaQuery(
        data: media.copyWith(
          size: size,
          textScaler: TextScaler.noScaling,
          padding: media.padding * scale,
          viewPadding: media.viewPadding * scale,
          viewInsets: media.viewInsets * scale,
        ),
        child: child,
      ),
    ),
  );
}
