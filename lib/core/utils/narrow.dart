import 'package:flutter/widgets.dart';

/// Whether the screen is narrow for the text size in use: a small phone, or a
/// normal one with very large text.
bool isNarrow(BuildContext context) =>
    MediaQuery.sizeOf(context).width /
        MediaQuery.textScalerOf(context).scale(1) <
    320;
