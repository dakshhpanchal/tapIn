import 'package:flutter/material.dart';
import 'package:opennutritracker/core/presentation/widgets/page_title.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:opennutritracker/core/domain/entity/recipe_entity.dart';
import 'package:opennutritracker/core/domain/usecase/get_config_usecase.dart';
import 'package:opennutritracker/core/presentation/widgets/meal_photo.dart';
import 'package:opennutritracker/core/presentation/widgets/meal_type_sheet.dart';
import 'package:opennutritracker/core/styles/app_palette.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/core/utils/navigation_options.dart';
import 'package:opennutritracker/features/add_meal/presentation/widgets/favourite_toggle_button.dart';
import 'package:opennutritracker/features/meal_detail/meal_detail_screen.dart';
import 'package:opennutritracker/features/recipes/presentation/bloc/recipe_detail_bloc.dart';
import 'package:opennutritracker/features/recipes/presentation/food_actions.dart';
import 'package:opennutritracker/features/recipes/presentation/widgets/add_to_diary_bar.dart';
import 'package:opennutritracker/features/recipes/presentation/widgets/ingredient_list_item.dart';
import 'package:opennutritracker/features/recipes/presentation/widgets/recipe_nutrition_summary.dart';
import 'package:opennutritracker/generated/l10n.dart';

class RecipeDetailArguments {
  final String recipeId;

  /// The Diary day to add to; today when null.
  final DateTime? day;

  const RecipeDetailArguments({required this.recipeId, this.day});
}

class RecipeDetailScreen extends StatefulWidget {
  const RecipeDetailScreen({super.key});

  @override
  State<RecipeDetailScreen> createState() => _RecipeDetailScreenState();
}

class _RecipeDetailScreenState extends State<RecipeDetailScreen> {
  late RecipeDetailBloc _bloc;
  bool _initialized = false;
  DateTime? _day;

  @override
  void initState() {
    super.initState();
    _bloc = locator<RecipeDetailBloc>();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      _initialized = true;
      final args = ModalRoute.of(context)?.settings.arguments
          as RecipeDetailArguments;
      _day = args.day;
      _bloc.add(LoadRecipeEvent(args.recipeId));
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<RecipeDetailBloc, RecipeDetailState>(
      bloc: _bloc,
      listener: (context, state) {
        if (state is RecipeDetailMissing) {
          Navigator.of(context).pop();
        }
      },
      builder: (context, state) {
        if (state is RecipeDetailLoaded) {
          return _buildLoaded(context, state.recipe);
        }
        return const Scaffold(
          body: Center(child: CircularProgressIndicator()),
        );
      },
    );
  }

  Widget _buildLoaded(BuildContext context, RecipeEntity recipe) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final palette = isDark ? AppPalette.dark : AppPalette.light;
    final textTheme = Theme.of(context).textTheme;
    final meal = recipe.toMealEntity();
    return Scaffold(
      appBar: AppBar(
        title: PageTitle(recipe.name),
        actions: [
          FavouriteToggleButton(
            meal: meal,
            semanticsIdentifier: 'recipe-detail-favourite',
          ),
          FoodMenuButton(
            actions: () => FoodAction.own,
            onSelected: (action) => _onFoodAction(action, recipe),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(Dimens.spacing16),
        children: [
          if (meal.localImagePath != null ||
              (meal.mainImageUrl ?? '').isNotEmpty) ...[
            ClipRRect(
              borderRadius: Dimens.borderRadiusL,
              child: MealPhoto(
                localImagePath: meal.localImagePath,
                imageUrl: meal.mainImageUrl,
                width: double.infinity,
                height: 200,
                fallback: const SizedBox.shrink(),
              ),
            ),
            const SizedBox(height: Dimens.spacing16),
          ],
          if (recipe.description != null && recipe.description!.isNotEmpty) ...[
            Text(
              recipe.description!,
              style: textTheme.bodyMedium?.copyWith(color: palette.textMuted),
            ),
            const SizedBox(height: Dimens.spacing16),
          ],
          RecipeNutritionSummary(
            nutrimentsPer100: recipe.aggregatedNutrimentsPer100,
            totalWeightG: recipe.totalWeightG,
          ),
          const SizedBox(height: Dimens.spacing24),
          Text(
            S.of(context).recipeIngredientsLabel,
            style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: Dimens.spacing8),
          ...recipe.ingredients.map(
            (i) => IngredientListItem(ingredient: i),
          ),
        ],
      ),
      bottomNavigationBar: AddToDiaryBar(
        identifier: 'recipe-detail-add',
        onPressed: () => _onLogPressed(context, recipe),
      ),
    );
  }

  Future<void> _onFoodAction(FoodAction action, RecipeEntity recipe) async {
    final result = await runFoodAction(
      context,
      action,
      recipe.toMealEntity(),
      usesImperialUnits: false,
    );
    if (!mounted) return;
    if (result.deleted) {
      Navigator.of(context).pop();
    } else {
      _bloc.add(LoadRecipeEvent(recipe.id));
    }
  }

  Future<void> _onLogPressed(BuildContext context, RecipeEntity recipe) async {
    final intakeType = await pickMealType(context);
    if (intakeType == null || !context.mounted) return;
    final config = await locator<GetConfigUsecase>().getConfig();
    if (!context.mounted) return;
    Navigator.of(context).pushNamed(
      NavigationOptions.mealDetailRoute,
      arguments: MealDetailScreenArguments(
        recipe.toMealEntity(),
        intakeType,
        _day ?? DateTime.now(),
        config.usesImperialFoodUnits,
      ),
    );
  }
}
