import 'package:opennutritracker/core/data/dbo/meal_dbo.dart';
import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/core/domain/entity/recipe_entity.dart';
import 'package:opennutritracker/core/domain/entity/recipe_ingredient_entity.dart';
import 'package:opennutritracker/core/domain/usecase/compute_recipe_nutrition_usecase.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';

/// The ingredients of one logged recipe, scaled to the amount that was eaten,
/// so they can be changed without touching the recipe.
class EntryIngredients {
  final IntakeEntity intake;
  final List<RecipeIngredientEntity> ingredients;

  /// The recipe was edited after this was logged, so [ingredients] are not
  /// necessarily what the entry was made of.
  final bool recipeChangedSince;

  /// Grams eaten per gram of ingredients: below 1 when cooking lost weight.
  final double _yield;

  const EntryIngredients._(
    this.intake,
    this.ingredients,
    this.recipeChangedSince,
    this._yield,
  );

  /// Null when the entry has no ingredients to edit: not a recipe, or a recipe
  /// that has been deleted.
  static EntryIngredients? of(IntakeEntity intake, RecipeEntity? recipe) {
    if (intake.meal.source != MealSourceEntity.recipe) return null;
    final own = intake.ingredients;
    final batch = own ?? recipe?.ingredients;
    final batchWeight = own != null
        ? double.tryParse(intake.meal.mealQuantity ?? '')
        : recipe?.totalWeightG;
    if (batch == null || batch.isEmpty) return null;
    if (batchWeight == null || batchWeight <= 0 || intake.amount <= 0) {
      return null;
    }
    final share = intake.amount / batchWeight;
    final scaled = [
      for (final i in batch)
        i.copyWith(
          amount: double.parse((i.amount * share).toStringAsFixed(2)),
          convertedAmountG: i.convertedAmountG * share,
        ),
    ];
    final raw = _weight(scaled);
    if (raw <= 0) return null;
    return EntryIngredients._(
      intake,
      scaled,
      own == null &&
          recipe != null &&
          recipe.updatedAt.isAfter(intake.dateTime),
      intake.amount / raw,
    );
  }

  static double _weight(List<RecipeIngredientEntity> list) =>
      list.fold(0, (sum, i) => sum + i.convertedAmountG);

  double amountOf(List<RecipeIngredientEntity> list) => _weight(list) * _yield;

  ComputeRecipeNutritionResult nutritionOf(List<RecipeIngredientEntity> list) =>
      ComputeRecipeNutritionUseCase().compute(
        list,
        totalWeightOverride: amountOf(list),
      );

  /// What to store on the entry once its ingredients are [list].
  Map<String, dynamic> fieldsFor(List<RecipeIngredientEntity> list) {
    final meal = intake.meal;
    final amount = amountOf(list);
    final serving = meal.servingQuantity;
    final edited = MealEntity(
      code: meal.code,
      name: meal.name,
      brands: meal.brands,
      url: meal.url,
      thumbnailImageUrl: meal.thumbnailImageUrl,
      mainImageUrl: meal.mainImageUrl,
      mealQuantity: amount.toString(),
      mealUnit: meal.mealUnit,
      // The same number of servings as before, of the new size.
      servingQuantity: serving == null
          ? null
          : serving * amount / intake.amount,
      servingUnit: meal.servingUnit,
      servingSize: meal.servingSize,
      nutriments: nutritionOf(list).perHundredG,
      source: meal.source,
      localImagePath: meal.localImagePath,
    );
    return {
      'amount': amount,
      'meal': MealDBO.fromMealEntity(edited),
      'ingredients': [for (final i in list) i.toDBO()],
    };
  }
}
