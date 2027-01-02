import 'dart:convert';

import 'package:opennutritracker/core/data/data_source/config_data_source.dart';
import 'package:opennutritracker/core/data/data_source/custom_meal_data_source.dart';
import 'package:opennutritracker/core/data/data_source/saved_meal_data_source.dart';
import 'package:opennutritracker/core/data/data_source/user_data_source.dart';
import 'package:opennutritracker/core/data/dbo/calories_profile_dbo.dart';
import 'package:opennutritracker/core/data/dbo/config_dbo.dart';
import 'package:opennutritracker/core/data/dbo/fasting_session_dbo.dart';
import 'package:opennutritracker/core/data/dbo/meal_dbo.dart';
import 'package:opennutritracker/core/data/dbo/user_dbo.dart';
import 'package:opennutritracker/core/data/dbo/user_gender_dbo.dart';
import 'package:opennutritracker/core/data/dbo/user_pal_dbo.dart';
import 'package:opennutritracker/core/data/dbo/user_weight_goal_dbo.dart';
import 'package:opennutritracker/core/data/dbo/water_intake_dbo.dart';
import 'package:opennutritracker/core/domain/entity/saved_meal_entity.dart';
import 'package:opennutritracker/core/utils/hive_db_provider.dart';
import 'package:opennutritracker/features/gym/data/gym_repository.dart';
import 'package:opennutritracker/features/gym/domain/gym_models.dart';

/// tapIn: the parts of a JSON backup that upstream leaves out. Workouts,
/// water, fasting, custom foods, the profile and the settings.
///
/// Each part is one file in the zip, and each is optional on the way in, so
/// backups made before this still import.
class FullBackup {
  static const gymFile = 'user_workouts.json';
  static const waterFile = 'user_water.json';
  static const fastingFile = 'user_fasting.json';
  static const customFoodsFile = 'user_custom_foods.json';
  static const savedMealsFile = 'user_saved_meals.json';
  static const profileFile = 'user_profile.json';
  static const settingsFile = 'user_settings.json';

  static const files = [
    gymFile,
    waterFile,
    fastingFile,
    customFoodsFile,
    savedMealsFile,
    profileFile,
    settingsFile,
  ];

  /// The settings that travel. Left out on purpose: consents, anything that
  /// needs a permission on the new phone (reminders, Health Connect), import
  /// bookkeeping, the language, and the day boundary, which moves the tracked
  /// days when it changes. The goals are in `goal_settings.json`.
  static const settingKeys = [
    'selectedAppTheme',
    'usesImperialUnits',
    'usesImperialFoodUnits',
    'usesImperialHeightUnits',
    'bodyWeightUnitIndex',
    'showActivityTracking',
    'showMealMacros',
    'showMicronutrients',
    'usesKilojoules',
    'customMealFormMode',
    'nutrientPanelVisibility',
    'diarySortPreferences',
    'useMaterialYou',
    'accentColor',
    'scannerPortraitLock',
    'foodSourceToggles',
    'defaultToRawFoodUnits',
    'trackWater',
    'trackSteps',
    'stepsHabitId',
    'lockedKcalGoal',
    'kcalSuggestions',
    'lastKcalSuggestionApplied',
    'maintenanceFrom',
    'myFoodsTab',
    'myFoodsSort',
    'favouriteSavedMeals',
  ];

  final HiveDBProvider _db;
  final GymRepository _gym;

  FullBackup(this._db, this._gym);

  /// The photos of the foods in saved meals: one of a food since deleted is
  /// nowhere else.
  Iterable<String?> get savedMealPhotos => [
    for (final meal in SavedMealDataSource(_db).getAll())
      for (final item in meal.items) item.meal.localImagePath,
  ];

  /// The files to add to the zip, by name.
  Future<Map<String, String>> export() async {
    final users = UserDataSource(_db);
    final config = (await ConfigDataSource(_db).getConfig()).toJson();
    return {
      gymFile: jsonEncode({
        'exercises': [for (final e in await _gym.getExercises()) e.toJson()],
        'routines': [for (final r in _gym.getRoutines()) r.toJson()],
        'sessions': [for (final s in _gym.getSessions()) s.toJson()],
        'restDays': _gym.getRestDays().toList()..sort(),
      }),
      waterFile: jsonEncode([
        for (final w in _db.waterIntakeBox.values) w.toJson(),
      ]),
      fastingFile: jsonEncode([
        for (final f in _db.fastingBox.values) f.toJson(),
      ]),
      customFoodsFile: jsonEncode([
        for (final m in _db.customMealBox.values) m.toJson(),
      ]),
      savedMealsFile: jsonEncode([
        for (final m in SavedMealDataSource(_db).getAll()) m.toJson(),
      ]),
      if (await users.hasUserData())
        profileFile: jsonEncode(_userToJson(await users.getUserData())),
      settingsFile: jsonEncode({
        for (final key in settingKeys)
          if (config[key] != null) key: config[key],
      }),
    };
  }

  /// Reads the decoded [files] without writing anything. Throws when one of
  /// them is malformed.
  static FullBackupData parse(Map<String, Object?> files) {
    List<Map<String, dynamic>>? list(Object? raw) =>
        raw == null ? null : (raw as List).cast<Map<String, dynamic>>().toList();
    final gym = files[gymFile] as Map<String, dynamic>?;
    final settings = files[settingsFile] as Map<String, dynamic>?;
    final known = settings == null
        ? null
        : {
            for (final key in settingKeys)
              if (settings[key] != null) key: settings[key],
          };
    // Building a config proves every value has the right type.
    if (known != null) {
      ConfigDBO.fromJson({...ConfigDBO.empty().toJson(), ...known});
    }
    return FullBackupData(
      exercises: [
        for (final e in list(gym?['exercises']) ?? const [])
          Exercise.fromJson(e),
      ],
      routines: [
        for (final r in list(gym?['routines']) ?? const []) Routine.fromJson(r),
      ],
      sessions: [
        for (final s in list(gym?['sessions']) ?? const [])
          WorkoutSession.fromJson(s),
      ],
      restDays: {...((gym?['restDays'] as List?) ?? const []).cast<String>()},
      water: [
        for (final w in list(files[waterFile]) ?? const [])
          WaterIntakeDBO.fromJson(w),
      ],
      fasting: [
        for (final f in list(files[fastingFile]) ?? const [])
          FastingSessionDBO.fromJson(f),
      ],
      customFoods: [
        for (final m in list(files[customFoodsFile]) ?? const [])
          MealDBO.fromJson(m),
      ],
      savedMeals: [
        for (final m in list(files[savedMealsFile]) ?? const [])
          SavedMealEntity.fromJson(m),
      ],
      profile: files[profileFile] == null
          ? null
          : _userFromJson(files[profileFile] as Map<String, dynamic>),
      settings: known,
    );
  }

  /// Adds [data] to what is stored. An entry already here is replaced by the
  /// backup's copy, and entries not in the backup are kept.
  Future<void> restore(FullBackupData data) async {
    for (final e in data.exercises) {
      await _gym.saveExercise(e);
    }
    for (final r in data.routines) {
      await _gym.saveRoutine(r);
    }
    for (final s in data.sessions) {
      await _gym.saveSession(s);
    }
    if (data.restDays.isNotEmpty) {
      await _gym.saveRestDays({..._gym.getRestDays(), ...data.restDays});
    }
    if (data.water.isNotEmpty) {
      await _db.waterIntakeBox.putAll({for (final w in data.water) w.id: w});
    }
    if (data.fasting.isNotEmpty) {
      await _db.fastingBox.putAll({for (final f in data.fasting) f.id: f});
    }
    final foods = CustomMealDataSource(_db);
    for (final m in data.customFoods) {
      await foods.saveCustomMeal(m, isNew: false);
    }
    final savedMeals = SavedMealDataSource(_db);
    for (final m in data.savedMeals) {
      await savedMeals.save(m);
    }
    final profile = data.profile;
    if (profile != null) await UserDataSource(_db).saveUserData(profile);
    final settings = data.settings;
    if (settings != null) {
      final configs = ConfigDataSource(_db);
      await configs.addConfig(
        ConfigDBO.fromJson({
          ...(await configs.getConfig()).toJson(),
          // A setting left at its default is not in the file, so clear it.
          for (final key in settingKeys)
            if (key != 'selectedAppTheme') key: null,
          ...settings,
        }),
      );
    }
  }

  static Map<String, dynamic> _userToJson(UserDBO u) => {
    'birthday': u.birthday.toIso8601String(),
    'heightCM': u.heightCM,
    'weightKG': u.weightKG,
    'gender': u.gender.name,
    'goal': u.goal.name,
    'pal': u.pal.name,
    'weeklyWeightGoalKg': u.weeklyWeightGoalKg,
    'caloriesProfile': u.caloriesProfile?.name,
    'targetWeightKg': u.targetWeightKg,
    'caloriesTaperEnabled': u.caloriesTaperEnabled,
  };

  static UserDBO _userFromJson(Map<String, dynamic> j) => UserDBO(
    birthday: DateTime.parse(j['birthday'] as String),
    heightCM: (j['heightCM'] as num).toDouble(),
    weightKG: (j['weightKG'] as num).toDouble(),
    gender: UserGenderDBO.values.byName(j['gender'] as String),
    goal: UserWeightGoalDBO.values.byName(j['goal'] as String),
    pal: UserPALDBO.values.byName(j['pal'] as String),
    weeklyWeightGoalKg: (j['weeklyWeightGoalKg'] as num?)?.toDouble(),
    caloriesProfile: j['caloriesProfile'] == null
        ? null
        : CaloriesProfileDBO.values.byName(j['caloriesProfile'] as String),
    targetWeightKg: (j['targetWeightKg'] as num?)?.toDouble(),
    caloriesTaperEnabled: j['caloriesTaperEnabled'] as bool? ?? false,
  );
}

/// What [FullBackup.parse] read, ready to be written.
class FullBackupData {
  final List<Exercise> exercises;
  final List<Routine> routines;
  final List<WorkoutSession> sessions;
  final Set<String> restDays;
  final List<WaterIntakeDBO> water;
  final List<FastingSessionDBO> fasting;
  final List<MealDBO> customFoods;
  final List<SavedMealEntity> savedMeals;
  final UserDBO? profile;
  final Map<String, Object?>? settings;

  const FullBackupData({
    required this.exercises,
    required this.routines,
    required this.sessions,
    required this.restDays,
    required this.water,
    required this.fasting,
    required this.customFoods,
    required this.savedMeals,
    required this.profile,
    required this.settings,
  });
}
