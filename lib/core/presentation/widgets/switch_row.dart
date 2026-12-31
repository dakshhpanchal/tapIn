import 'package:opennutritracker/core/utils/narrow.dart';
import 'package:auto_size_text/auto_size_text.dart';
import 'package:flutter/material.dart';

/// A [SwitchListTile] for text. When the screen is narrow for the text size,
/// the subtitle goes under the switch instead of into the thin column beside
/// it, and a long word in the title shrinks instead of being split.
class SwitchRow extends StatelessWidget {
  final Widget? secondary;
  final String title;
  final TextStyle? titleStyle;
  final String? subtitle;
  final TextStyle? subtitleStyle;
  final bool value;
  final ValueChanged<bool>? onChanged;

  const SwitchRow({
    super.key,
    this.secondary,
    required this.title,
    this.titleStyle,
    this.subtitle,
    this.subtitleStyle,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final subtitle = this.subtitle;
    final onChanged = this.onChanged;
    if (!isNarrow(context)) {
      return SwitchListTile(
        secondary: secondary,
        title: Text(title, style: titleStyle),
        subtitle: subtitle == null ? null : Text(subtitle, style: subtitleStyle),
        value: value,
        onChanged: onChanged,
      );
    }
    final theme = Theme.of(context);
    return MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SwitchListTile(
            secondary: secondary,
            title: AutoSizeText(
              title,
              style: titleStyle,
              maxLines: 3,
              minFontSize: 10,
              wrapWords: false,
            ),
            value: value,
            onChanged: onChanged,
          ),
          if (subtitle != null)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onChanged == null ? null : () => onChanged(!value),
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  secondary == null ? 16 : 72,
                  0,
                  16,
                  12,
                ),
                child: Text(
                  subtitle,
                  style:
                      subtitleStyle ??
                      theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
