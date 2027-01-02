import 'package:flutter/material.dart';
import 'package:opennutritracker/core/presentation/widgets/app_card.dart';
import 'package:opennutritracker/core/presentation/widgets/food_row_text.dart';
import 'package:opennutritracker/core/styles/app_palette.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/generated/l10n.dart';

/// The row of a food, a recipe or a saved meal wherever one can be added:
/// picture, name, calories, what it is, and the same three buttons (star,
/// menu, +) in the same places.
class FoodCard extends StatelessWidget {
  final Widget thumbnail;
  final String name;
  final String? brand;

  /// The line under the name: calories, and for a saved meal its foods.
  final String detail;

  /// What it is or where it comes from, on a grey chip.
  final String label;
  final Widget favourite;
  final Widget menu;
  final VoidCallback onTap;
  final VoidCallback onAdd;
  final VoidCallback? onLongPress;

  /// Null unless rows are being selected, when the buttons give way to a tick.
  final bool? selected;

  const FoodCard({
    super.key,
    required this.thumbnail,
    required this.name,
    this.brand,
    required this.detail,
    required this.label,
    required this.favourite,
    required this.menu,
    required this.onTap,
    required this.onAdd,
    this.onLongPress,
    this.selected,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final palette = isDark ? AppPalette.dark : AppPalette.light;
    final accent = Theme.of(context).colorScheme.primary;
    final nameStyle = Theme.of(context).textTheme.titleMedium?.copyWith(
      fontWeight: FontWeight.w700,
      color: palette.textStrong,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Dimens.spacing4),
      child: AppCard(
        color: selected == true ? accent.withValues(alpha: 0.12) : null,
        padding: EdgeInsets.zero,
        child: InkWell(
          borderRadius: Dimens.borderRadiusL,
          onTap: onTap,
          onLongPress: onLongPress,
          child: Padding(
            padding: const EdgeInsets.all(Dimens.spacing12),
            child: Row(
              children: [
                thumbnail,
                const SizedBox(width: Dimens.spacing12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        height: linesHeight(context, nameStyle, 2),
                        child: Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: FoodNameText(
                            name: name,
                            brand: brand,
                            style: nameStyle,
                          ),
                        ),
                      ),
                      // The buttons sit under the name, so that it has the
                      // whole width of the card.
                      LayoutBuilder(
                        builder: (context, box) {
                          final buttons = _buttons(context, palette, accent);
                          final room =
                              box.maxWidth - 3 * kMinInteractiveDimension;
                          // Large text on a small phone: the buttons go below.
                          final stacked =
                              room < MediaQuery.textScalerOf(context).scale(80);
                          final details = _details(
                            context,
                            palette,
                            stacked ? box.maxWidth : room,
                          );
                          if (stacked) {
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                details,
                                Align(
                                  alignment: AlignmentDirectional.centerEnd,
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Row(children: buttons),
                                  ),
                                ),
                              ],
                            );
                          }
                          return Row(
                            children: [
                              SizedBox(width: room, child: details),
                              ...buttons,
                            ],
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _details(BuildContext context, AppPalette palette, double width) {
    final chipStyle = Theme.of(context).textTheme.labelSmall?.copyWith(
      color: palette.textMuted,
      fontWeight: FontWeight.w700,
    );
    final detailStyle = foodEnergyStyle(
      context,
      Theme.of(context).textTheme.bodySmall,
      width,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: linesHeight(context, detailStyle),
          child: FoodDetailText(detail, style: detailStyle),
        ),
        const SizedBox(height: Dimens.spacing4),
        Container(
          height: linesHeight(context, chipStyle) + 2 * Dimens.spacing4,
          padding: const EdgeInsets.symmetric(
            horizontal: Dimens.spacing8,
            vertical: Dimens.spacing4,
          ),
          decoration: BoxDecoration(
            color: palette.textMuted.withValues(alpha: 0.12),
            borderRadius: Dimens.borderRadiusS,
          ),
          // Shrinks beside the buttons rather than reading "Open Fo…".
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(label, maxLines: 1, style: chipStyle),
          ),
        ),
      ],
    );
  }

  List<Widget> _buttons(
    BuildContext context,
    AppPalette palette,
    Color accent,
  ) {
    final selected = this.selected;
    if (selected != null) {
      // As wide as the three buttons, so that the text does not move.
      return [
        const SizedBox(width: 2 * kMinInteractiveDimension),
        SizedBox.square(
          dimension: kMinInteractiveDimension,
          child: Icon(
            selected
                ? Icons.check_circle_rounded
                : Icons.radio_button_unchecked_rounded,
            color: selected ? accent : palette.textMuted,
          ),
        ),
      ];
    }
    return [
      favourite,
      menu,
      Semantics(
        identifier: 'meal-item-add',
        child: IconButton(
          tooltip: S.of(context).addLabel,
          style: IconButton.styleFrom(
            foregroundColor: Theme.of(context).colorScheme.onPrimary,
            backgroundColor: accent,
            shape: const RoundedRectangleBorder(
              borderRadius: Dimens.borderRadiusM,
            ),
          ),
          icon: const Icon(Icons.add_rounded, size: 24),
          onPressed: onAdd,
        ),
      ),
    ];
  }
}
