import 'package:flutter/material.dart';
import 'package:opennutritracker/core/domain/entity/intake_type_entity.dart';
import 'package:opennutritracker/core/domain/usecase/get_config_usecase.dart';
import 'package:opennutritracker/core/presentation/widgets/app_sheet.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/core/utils/meal_type_suggester.dart';
import 'package:opennutritracker/features/add_meal/presentation/add_meal_type.dart';
import 'package:opennutritracker/generated/l10n.dart';

/// Asks which meal to add to, the one for this time of day marked.
Future<IntakeTypeEntity?> pickMealType(BuildContext context) async {
  IntakeTypeEntity? suggested;
  if (locator.isRegistered<GetConfigUsecase>()) {
    final config = await locator<GetConfigUsecase>().getConfig();
    suggested = MealTypeSuggester.suggestFromTime(
      DateTime.now(),
      mealSharesPct: config.mealKcalSharesPct,
    );
  }
  if (!context.mounted) return null;
  return showAppSheet<IntakeTypeEntity>(
    context: context,
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final type in const [
              IntakeTypeEntity.breakfast,
              IntakeTypeEntity.lunch,
              IntakeTypeEntity.dinner,
              IntakeTypeEntity.snack,
            ])
              _MealTypeTile(type: type, suggested: type == suggested),
          ],
        ),
      ),
    ),
  );
}

class _MealTypeTile extends StatelessWidget {
  final IntakeTypeEntity type;
  final bool suggested;

  const _MealTypeTile({required this.type, required this.suggested});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Semantics(
      identifier: 'pick-meal-${type.name}',
      child: ListTile(
        leading: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: scheme.primary.withValues(alpha: 0.14),
            borderRadius: Dimens.borderRadiusS,
          ),
          child: Icon(type.getIconData(), color: scheme.primary, size: 22),
        ),
        title: Text(
          AddMealExtension.fromIntakeTypeEntity(type).getTypeName(context),
          style: text.titleMedium?.copyWith(fontWeight: FontWeight.w600),
        ),
        trailing: suggested
            ? Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: Dimens.spacing4,
                ),
                decoration: BoxDecoration(
                  color: scheme.secondaryContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  S.of(context).suggestedLabel,
                  style: text.labelSmall?.copyWith(
                    color: scheme.onSecondaryContainer,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              )
            : null,
        onTap: () => Navigator.of(context).pop(type),
      ),
    );
  }
}
