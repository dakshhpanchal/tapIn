import 'package:opennutritracker/core/data/data_source/custom_meal_data_source.dart';
import 'package:opennutritracker/core/data/dbo/meal_dbo.dart';
import 'package:opennutritracker/core/data/repository/intake_repository.dart';
import 'package:opennutritracker/core/data/repository/recipe_repository.dart';
import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/core/domain/entity/intake_type_entity.dart';
import 'package:opennutritracker/core/utils/calc/day_boundary_calc.dart';
import 'package:opennutritracker/core/utils/hidden_recents.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';

class GetIntakeUsecase {
  final IntakeRepository _intakeRepository;
  final RecipeRepository _recipeRepository;

  /// Foods the user took off Recents. Optional so a usecase built without it
  /// (tests, tools) shows everything.
  final HiddenRecents? _hiddenRecents;

  /// The user's own foods, so Recents offers them as they are now.
  final CustomMealDataSource? _customMeals;

  GetIntakeUsecase(
    this._intakeRepository,
    this._recipeRepository, {
    HiddenRecents? hiddenRecents,
    CustomMealDataSource? customMeals,
  }) : _hiddenRecents = hiddenRecents,
       _customMeals = customMeals;

  /// Takes a food off Recents. The diary is not touched.
  Future<void> hideFromRecents(MealEntity meal) async =>
      _hiddenRecents?.hide(meal);

  /// Puts a food back on Recents (the Undo of [hideFromRecents]).
  Future<void> showInRecents(MealEntity meal) async =>
      _hiddenRecents?.show(meal);

  /// The day label the `getToday…` reads below filter on. The queries
  /// take a label, so the boundary has to be resolved here rather than
  /// handed a raw `DateTime.now()` — otherwise a 02:00 reading on a
  /// 06:00 boundary would ask for the wrong day (#586).
  DateTime _logicalToday(int offsetHours, int offsetMinutes) =>
      DayBoundaryCalc.currentLogicalDayLabel(offsetHours, offsetMinutes);

  /// Every logged entry, of every day.
  Future<List<IntakeEntity>> getAllIntakes() async => [
    for (final dbo in await _intakeRepository.getAllIntakesDBO())
      IntakeEntity.fromIntakeDBO(dbo),
  ];

  Future<List<IntakeEntity>> _getIntakeByDay(
    IntakeTypeEntity type,
    DateTime day, {
    int dayStartOffsetHours = 0,
    int dayStartOffsetMinutes = 0,
  }) async {
    return await _intakeRepository.getIntakeByDateAndType(
      type,
      day,
      dayStartOffsetHours: dayStartOffsetHours,
      dayStartOffsetMinutes: dayStartOffsetMinutes,
    );
  }

  // #139: callers pass [dayStartOffsetHours] (and, since the follow-up,
  // [dayStartOffsetMinutes]) when they have the user's configured boundary.
  // Both default to 0 so every existing caller keeps wall-clock-midnight
  // behaviour exactly the same.
  Future<List<IntakeEntity>> getBreakfastIntakeByDay(
    DateTime day, {
    int dayStartOffsetHours = 0,
    int dayStartOffsetMinutes = 0,
  }) async =>
      await _getIntakeByDay(IntakeTypeEntity.breakfast, day,
          dayStartOffsetHours: dayStartOffsetHours,
          dayStartOffsetMinutes: dayStartOffsetMinutes);

  Future<List<IntakeEntity>> getTodayBreakfastIntake({
    int dayStartOffsetHours = 0,
    int dayStartOffsetMinutes = 0,
  }) async =>
      getBreakfastIntakeByDay(
          _logicalToday(dayStartOffsetHours, dayStartOffsetMinutes),
          dayStartOffsetHours: dayStartOffsetHours,
          dayStartOffsetMinutes: dayStartOffsetMinutes);

  Future<List<IntakeEntity>> getLunchIntakeByDay(
    DateTime day, {
    int dayStartOffsetHours = 0,
    int dayStartOffsetMinutes = 0,
  }) async =>
      await _getIntakeByDay(IntakeTypeEntity.lunch, day,
          dayStartOffsetHours: dayStartOffsetHours,
          dayStartOffsetMinutes: dayStartOffsetMinutes);

  Future<List<IntakeEntity>> getTodayLunchIntake({
    int dayStartOffsetHours = 0,
    int dayStartOffsetMinutes = 0,
  }) async =>
      await getLunchIntakeByDay(
          _logicalToday(dayStartOffsetHours, dayStartOffsetMinutes),
          dayStartOffsetHours: dayStartOffsetHours,
          dayStartOffsetMinutes: dayStartOffsetMinutes);

  Future<List<IntakeEntity>> getDinnerIntakeByDay(
    DateTime day, {
    int dayStartOffsetHours = 0,
    int dayStartOffsetMinutes = 0,
  }) async =>
      await _getIntakeByDay(IntakeTypeEntity.dinner, day,
          dayStartOffsetHours: dayStartOffsetHours,
          dayStartOffsetMinutes: dayStartOffsetMinutes);

  Future<List<IntakeEntity>> getTodayDinnerIntake({
    int dayStartOffsetHours = 0,
    int dayStartOffsetMinutes = 0,
  }) async =>
      await getDinnerIntakeByDay(
          _logicalToday(dayStartOffsetHours, dayStartOffsetMinutes),
          dayStartOffsetHours: dayStartOffsetHours,
          dayStartOffsetMinutes: dayStartOffsetMinutes);

  Future<List<IntakeEntity>> getSnackIntakeByDay(
    DateTime day, {
    int dayStartOffsetHours = 0,
    int dayStartOffsetMinutes = 0,
  }) async =>
      await _getIntakeByDay(IntakeTypeEntity.snack, day,
          dayStartOffsetHours: dayStartOffsetHours,
          dayStartOffsetMinutes: dayStartOffsetMinutes);

  Future<List<IntakeEntity>> getTodaySnackIntake({
    int dayStartOffsetHours = 0,
    int dayStartOffsetMinutes = 0,
  }) async =>
      await getSnackIntakeByDay(
          _logicalToday(dayStartOffsetHours, dayStartOffsetMinutes),
          dayStartOffsetHours: dayStartOffsetHours,
          dayStartOffsetMinutes: dayStartOffsetMinutes);

  /// Recents are built from the meal snapshot each intake stored, which is
  /// right for the diary and wrong for re-logging: after a recipe is edited,
  /// its old name, nutrition and servings kept being offered (#1276). A
  /// recipe that still exists is offered as it is now, and a deleted one is
  /// not offered at all. The intakes themselves are never touched.
  Future<List<IntakeEntity>> getRecentIntake() async {
    final all = await _intakeRepository.getRecentIntake();
    final hidden = _hiddenRecents;
    final recent = hidden == null
        ? all
        : [
            for (final intake in all)
              if (!hidden.isHidden(intake.meal, intake.dateTime)) intake,
          ];
    final offered = recent.where(
      (intake) =>
          intake.meal.source != MealSourceEntity.recipe ||
          intake.meal.code == null ||
          _recipeRepository.getRecipeById(intake.meal.code!) != null,
    );
    final own = {
      for (final dbo in _customMeals?.getAllCustomMeals() ?? const <MealDBO>[])
        dbo.code ?? dbo.name ?? '': dbo,
    };
    return offered.map((intake) {
      final meal = intake.meal;
      if (meal.source != MealSourceEntity.recipe) {
        // Saved under the same barcode or name: an edit shows at once, not
        // only after the food has been logged again.
        final saved = own[meal.code ?? meal.name ?? ''];
        return saved == null
            ? intake
            : IntakeEntity(
                id: intake.id,
                unit: intake.unit,
                amount: intake.amount,
                type: intake.type,
                meal: MealEntity.fromMealDBO(saved),
                dateTime: intake.dateTime,
              );
      }
      if (meal.code == null) return intake;
      final recipe = _recipeRepository.getRecipeById(meal.code!);
      if (recipe == null) return intake;
      return IntakeEntity(
        id: intake.id,
        unit: intake.unit,
        amount: intake.amount,
        type: intake.type,
        meal: recipe.toMealEntity(),
        dateTime: intake.dateTime,
      );
    }).toList();
  }

  Future<IntakeEntity?> getIntakeById(String intakeId) async {
    return _intakeRepository.getIntakeById(intakeId);
  }

  Future<List<IntakeEntity>> getCustomMealIntakes() async {
    return _intakeRepository.getCustomMealIntakes();
  }
}
