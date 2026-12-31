import 'package:auto_size_text/auto_size_text.dart';
import 'package:flutter/material.dart';

/// A title for the top of a page: a long one goes smaller, then on to a second
/// line, before anything of it is cut off.
class PageTitle extends StatelessWidget {
  final String text;

  const PageTitle(this.text, {super.key});

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    // An app bar lets its title be any height and then cuts it.
    constraints: const BoxConstraints(maxHeight: kToolbarHeight),
    child: AutoSizeText(
      text,
      maxLines: 2,
      minFontSize: 9,
      stepGranularity: 0.5,
      wrapWords: false,
      overflow: TextOverflow.ellipsis,
    ),
  );
}
