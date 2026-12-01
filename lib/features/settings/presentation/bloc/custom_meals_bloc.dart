import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:logging/logging.dart';
import 'package:opennutritracker/core/data/data_source/custom_meal_data_source.dart';
import 'package:opennutritracker/core/data/repository/favourite_meal_repository.dart';
import 'package:opennutritracker/core/utils/hidden_recents.dart';
import 'package:opennutritracker/core/utils/tracked_day_lock.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';

part 'custom_meals_event.dart';
part 'custom_meals_state.dart';

class CustomMealsBloc extends Bloc<CustomMealsEvent, CustomMealsState> {
  final log = Logger('CustomMealsBloc');

  final CustomMealDataSource _customMealDataSource;
  final FavouriteMealRepository _favouriteMealRepository; // #1307

  CustomMealsBloc(
    this._customMealDataSource,
    this._favouriteMealRepository, {
    HiddenRecents? hiddenRecents,
  }) : super(CustomMealsInitial()) {
    on<LoadCustomMealsEvent>((event, emit) async {
      emit(CustomMealsLoadingState());
      try {
        final meals = _customMealDataSource
            .getAllCustomMeals()
            .map(MealEntity.fromMealDBO)
            .toList();
        emit(CustomMealsLoadedState(meals: meals));
      } catch (error) {
        log.severe(error);
        emit(CustomMealsFailedState());
      }
    });

    on<DeleteCustomMealEvent>((event, emit) async {
      emit(CustomMealsLoadingState());
      try {
        final deleted = await withTrackedDayLockOnProfile(() async {
          // A starred meal stays on Favourites as its snapshot; bring that
          // up to the version being deleted first.
          await _favouriteMealRepository.keepLatestCustomMealSnapshot(
            event.mealKey,
          );
          await _customMealDataSource.deleteCustomMeal(event.mealKey);
          // The diary is not touched: an entry holds its own copy of the food
          // it logged, so what was eaten stays eaten, like with a recipe.
          // It is no longer offered for logging, though: Recents and search
          // would otherwise bring it back from those entries.
          await hiddenRecents?.hideKey(event.mealKey);
          return true;
        });
        if (deleted != true) return;
        add(LoadCustomMealsEvent());
      } catch (error) {
        log.severe(error);
        emit(CustomMealsFailedState());
      }
    });
  }
}
