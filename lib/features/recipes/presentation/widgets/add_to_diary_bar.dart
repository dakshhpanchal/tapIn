import 'package:flutter/material.dart';
import 'package:opennutritracker/core/styles/app_palette.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/generated/l10n.dart';

/// The "Add to Diary" button that stays at the bottom of a recipe or a saved
/// meal, however many foods it has.
class AddToDiaryBar extends StatelessWidget {
  final VoidCallback? onPressed;
  final String identifier;

  const AddToDiaryBar({
    super.key,
    required this.onPressed,
    required this.identifier,
  });

  @override
  Widget build(BuildContext context) {
    final palette = Theme.of(context).brightness == Brightness.dark
        ? AppPalette.dark
        : AppPalette.light;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: palette.surface,
        border: Border(
          top: BorderSide(color: palette.border, width: Dimens.hairline),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.all(Dimens.spacing16),
          child: Semantics(
            identifier: identifier,
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    vertical: Dimens.spacing16,
                  ),
                  shape: Dimens.shapeM,
                ),
                onPressed: onPressed,
                icon: const Icon(Icons.add_rounded),
                label: Text(S.of(context).recipeLogCtaLabel),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
