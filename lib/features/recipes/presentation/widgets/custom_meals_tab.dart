import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:opennutritracker/core/domain/entity/intake_type_entity.dart';
import 'package:opennutritracker/core/presentation/widgets/meal_photo.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/core/utils/navigation_options.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/edit_meal/presentation/edit_meal_screen.dart';
import 'package:opennutritracker/features/settings/presentation/bloc/custom_meals_bloc.dart';

/// What the My foods list does with a food the user made.
abstract final class CustomMealsTab {
  static String keyFor(MealEntity meal) => meal.code ?? meal.name ?? '';

  static Future<void> openEditMeal(
    BuildContext context,
    MealEntity meal,
    bool usesImperialUnits,
  ) async {
    final bloc = context.read<CustomMealsBloc>();
    await Navigator.of(context).pushNamed(
      NavigationOptions.editMealRoute,
      arguments: EditMealScreenArguments(
        DateTime.now(),
        meal,
        IntakeTypeEntity.breakfast,
        usesImperialUnits,
        editOnly: true,
      ),
    );
    bloc.add(LoadCustomMealsEvent());
  }
}

/// Leading avatar for a custom meal row. Shows the user-attached photo
/// when one exists, otherwise a soft fallback icon matching the recipe
/// list's visual rhythm. Resolution is async because the absolute path
/// is recomposed against the documents directory at render time —
/// see [UserImageStorage.absolutePath] for the reasoning.
class MealLeadingThumbnail extends StatelessWidget {
  final MealEntity meal;

  const MealLeadingThumbnail({super.key, required this.meal});

  static const double _size = 52;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    final fallback = Container(
      width: _size,
      height: _size,
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.14),
        borderRadius: Dimens.borderRadiusS,
      ),
      child: Icon(Icons.restaurant_rounded, color: accent, size: 24),
    );
    return ClipRRect(
      borderRadius: Dimens.borderRadiusS,
      child: MealPhoto(
        localImagePath: meal.localImagePath,
        imageUrl: meal.thumbnailImageUrl,
        width: _size,
        height: _size,
        fallback: fallback,
      ),
    );
  }
}
