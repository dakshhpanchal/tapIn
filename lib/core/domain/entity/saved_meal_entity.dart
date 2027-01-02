import 'package:opennutritracker/core/data/dbo/meal_dbo.dart';
import 'package:opennutritracker/core/data/dbo/recipe_ingredient_dbo.dart';
import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/core/domain/entity/recipe_ingredient_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';

/// One food of a saved meal: the food as it was when the meal was saved and
/// how much of it, kept the way the Diary keeps an entry.
class SavedMealItem {
  final MealEntity meal;

  /// In the food's base unit (grams or millilitres), whatever [unit] is.
  final double amount;
  final String unit;

  /// Set when the entry this came from had its own ingredients.
  final List<RecipeIngredientEntity>? ingredients;

  const SavedMealItem({
    required this.meal,
    required this.amount,
    required this.unit,
    this.ingredients,
  });

  factory SavedMealItem.fromIntake(IntakeEntity intake) => SavedMealItem(
    meal: intake.meal,
    amount: intake.amount,
    unit: intake.unit,
    ingredients: intake.ingredients,
  );

  factory SavedMealItem.fromJson(Map<String, dynamic> json) => SavedMealItem(
    meal: MealEntity.fromMealDBO(
      MealDBO.fromJson(json['meal'] as Map<String, dynamic>),
    ),
    amount: (json['amount'] as num).toDouble(),
    unit: json['unit'] as String,
    ingredients: (json['ingredients'] as List?)
        ?.map(
          (i) => RecipeIngredientEntity.fromDBO(
            RecipeIngredientDBO.fromJson(i as Map<String, dynamic>),
          ),
        )
        .toList(),
  );

  Map<String, dynamic> toJson() => {
    'meal': MealDBO.fromMealEntity(meal).toJson(),
    'amount': amount,
    'unit': unit,
    if (ingredients != null)
      'ingredients': [for (final i in ingredients!) i.toDBO().toJson()],
  };

  double get totalKcal => amount * (meal.nutriments.energyPerUnit ?? 0);
  double get totalCarbs =>
      amount * (meal.nutriments.carbohydratesPerUnit ?? 0);
  double get totalFat => amount * (meal.nutriments.fatPerUnit ?? 0);
  double get totalProtein => amount * (meal.nutriments.proteinsPerUnit ?? 0);

  /// This much of [food] instead, an edited version of the same one.
  SavedMealItem withFood(MealEntity food) {
    // "2 servings" stays two servings when the serving's size was changed.
    final before = meal.scalableServingQuantity;
    final after = food.scalableServingQuantity;
    return copyWith(
      meal: food,
      amount: unit == 'serving' && before != null && after != null
          ? amount * after / before
          : amount,
    );
  }

  SavedMealItem copyWith({MealEntity? meal, double? amount, String? unit}) =>
      SavedMealItem(
        meal: meal ?? this.meal,
        amount: amount ?? this.amount,
        unit: unit ?? this.unit,
        ingredients: ingredients,
      );
}

/// Several foods kept under one name, to be added to the Diary together.
/// Unlike a recipe, each food becomes an entry of its own.
class SavedMealEntity {
  final String id;
  final String name;
  final List<SavedMealItem> items;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// When it was last added to the Diary, and how often, for sorting.
  final DateTime? lastLoggedAt;
  final int timesLogged;

  const SavedMealEntity({
    required this.id,
    required this.name,
    required this.items,
    required this.createdAt,
    required this.updatedAt,
    this.lastLoggedAt,
    this.timesLogged = 0,
  });

  factory SavedMealEntity.fromJson(Map<String, dynamic> json) =>
      SavedMealEntity(
        id: json['id'] as String,
        name: json['name'] as String,
        items: [
          for (final i in json['items'] as List)
            SavedMealItem.fromJson(i as Map<String, dynamic>),
        ],
        createdAt: DateTime.parse(json['createdAt'] as String),
        updatedAt: DateTime.parse(json['updatedAt'] as String),
        lastLoggedAt: json['lastLoggedAt'] == null
            ? null
            : DateTime.parse(json['lastLoggedAt'] as String),
        timesLogged: (json['timesLogged'] as num?)?.toInt() ?? 0,
      );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'items': [for (final i in items) i.toJson()],
    'createdAt': createdAt.toIso8601String(),
    'updatedAt': updatedAt.toIso8601String(),
    if (lastLoggedAt != null) 'lastLoggedAt': lastLoggedAt!.toIso8601String(),
    'timesLogged': timesLogged,
  };

  double get totalKcal => items.fold(0, (sum, i) => sum + i.totalKcal);
  double get totalCarbs => items.fold(0, (sum, i) => sum + i.totalCarbs);
  double get totalFat => items.fold(0, (sum, i) => sum + i.totalFat);
  double get totalProtein => items.fold(0, (sum, i) => sum + i.totalProtein);

  SavedMealEntity copyWith({
    String? id,
    String? name,
    List<SavedMealItem>? items,
    DateTime? createdAt,
    DateTime? updatedAt,
    DateTime? lastLoggedAt,
    int? timesLogged,
  }) => SavedMealEntity(
    id: id ?? this.id,
    name: name ?? this.name,
    items: items ?? this.items,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    lastLoggedAt: lastLoggedAt ?? this.lastLoggedAt,
    timesLogged: timesLogged ?? this.timesLogged,
  );
}
