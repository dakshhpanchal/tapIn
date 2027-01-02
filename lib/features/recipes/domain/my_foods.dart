import 'package:opennutritracker/core/data/data_source/custom_meal_data_source.dart';
import 'package:opennutritracker/core/data/repository/intake_repository.dart';
import 'package:opennutritracker/core/data/repository/recipe_repository.dart';
import 'package:opennutritracker/core/domain/entity/recipe_entity.dart';
import 'package:opennutritracker/core/domain/entity/saved_meal_entity.dart';
import 'package:opennutritracker/core/utils/hidden_recents.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/recipes/domain/saved_meals.dart';

enum MyFoodsTab {
  all,
  foods,
  recipes,
  meals;

  static MyFoodsTab named(String? name) =>
      values.where((t) => t.name == name).firstOrNull ?? all;

  bool holds(MyFoodItem item) => switch (this) {
    all => true,
    foods => item.recipe == null && item.savedMeal == null,
    recipes => item.recipe != null,
    meals => item.savedMeal != null,
  };
}

enum MyFoodsSort {
  added,
  eaten,
  mostEaten,
  nameAsc,
  nameDesc;

  static MyFoodsSort named(String? name) =>
      values.where((s) => s.name == name).firstOrNull ?? added;

  List<MyFoodItem> apply(Iterable<MyFoodItem> items) {
    int byName(MyFoodItem a, MyFoodItem b) =>
        a.name.toLowerCase().compareTo(b.name.toLowerCase());
    // The newest first, and what has no date after everything that has.
    int byDate(DateTime? a, DateTime? b) => switch ((a, b)) {
      (null, null) => 0,
      (null, _) => 1,
      (_, null) => -1,
      (final a?, final b?) => b.compareTo(a),
    };
    int compare(MyFoodItem a, MyFoodItem b) {
      final order = switch (this) {
        added => switch (byDate(a.addedAt, b.addedAt)) {
          // Neither has a date: the one saved last is the newer.
          0 when a.addedAt == null => b.position.compareTo(a.position),
          final order => order,
        },
        eaten => byDate(a.lastEaten, b.lastEaten),
        mostEaten => b.timesEaten.compareTo(a.timesEaten),
        nameAsc => byName(a, b),
        nameDesc => byName(b, a),
      };
      return order != 0 ? order : byName(a, b);
    }

    return [...items]..sort(compare);
  }
}

/// One row of My Foods: a food, a recipe or a saved meal.
class MyFoodItem {
  /// The food, or the recipe as one. Null for a saved meal.
  final MealEntity? meal;
  final RecipeEntity? recipe;
  final SavedMealEntity? savedMeal;

  final DateTime? addedAt;
  final DateTime? lastEaten;
  final int timesEaten;

  /// Where it is in storage; later is newer.
  final int position;

  const MyFoodItem({
    this.meal,
    this.recipe,
    this.savedMeal,
    this.addedAt,
    this.lastEaten,
    this.timesEaten = 0,
    this.position = 0,
  });

  String get name => savedMeal?.name ?? meal?.name ?? '';

  String get key => savedMeal != null
      ? 's:${savedMeal!.id}'
      : recipe != null
      ? 'r:${recipe!.id}'
      : 'm:${meal!.code ?? meal!.name ?? ''}';

  bool matches(String query) {
    final words = query.toLowerCase().split(RegExp(r'\s+'));
    final text = '$name ${meal?.brands ?? ''}'.toLowerCase();
    return words.every(text.contains);
  }
}

/// Everything in My Foods, with when each was added and eaten.
class MyFoods {
  final CustomMealDataSource _customMeals;
  final RecipeRepository _recipes;
  final SavedMeals _savedMeals;
  final IntakeRepository _intakes;

  MyFoods(this._customMeals, this._recipes, this._savedMeals, this._intakes);

  Future<List<MyFoodItem>> load() async {
    final eaten = <String, ({DateTime first, DateTime last, int times})>{};
    for (final intake in await _intakes.getAllIntakesDBO()) {
      final key = intake.meal.code ?? intake.meal.name ?? '';
      final day = intake.dateTime;
      final so = eaten[key];
      eaten[key] = (
        first: so == null || day.isBefore(so.first) ? day : so.first,
        last: so == null || day.isAfter(so.last) ? day : so.last,
        times: (so?.times ?? 0) + 1,
      );
    }
    final foods = _customMeals.getAllCustomMeals();
    return [
      for (final (i, food) in foods.indexed)
        if (MealEntity.fromMealDBO(food) case final meal)
          MyFoodItem(
            meal: meal,
            // Foods from before the date was kept: the day first eaten.
            addedAt: food.createdAt ?? eaten[HiddenRecents.keyOf(meal)]?.first,
            lastEaten: eaten[HiddenRecents.keyOf(meal)]?.last,
            timesEaten: eaten[HiddenRecents.keyOf(meal)]?.times ?? 0,
            position: i,
          ),
      for (final recipe in _recipes.getAllRecipes())
        MyFoodItem(
          meal: recipe.toMealEntity(),
          recipe: recipe,
          addedAt: recipe.createdAt,
          lastEaten: eaten[recipe.id]?.last,
          timesEaten: eaten[recipe.id]?.times ?? 0,
        ),
      for (final saved in _savedMeals.getAll())
        MyFoodItem(
          savedMeal: saved,
          addedAt: saved.createdAt,
          lastEaten: saved.lastLoggedAt,
          timesEaten: saved.timesLogged,
        ),
    ];
  }

  Stream<void> watch() => _savedMeals.watch();
}
