import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:opennutritracker/core/data/data_source/config_data_source.dart';
import 'package:opennutritracker/core/data/data_source/custom_activity_template_data_source.dart';
import 'package:opennutritracker/core/data/data_source/custom_meal_data_source.dart';
import 'package:opennutritracker/core/data/data_source/saved_meal_data_source.dart';
import 'package:opennutritracker/core/domain/entity/saved_meal_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/core/data/data_source/favourite_meal_data_source.dart';
import 'package:opennutritracker/core/data/data_source/intake_data_source.dart';
import 'package:opennutritracker/core/data/data_source/recipe_data_source.dart';
import 'package:opennutritracker/core/data/data_source/tracked_day_data_source.dart';
import 'package:opennutritracker/core/data/data_source/user_activity_data_source.dart';
import 'package:opennutritracker/core/data/data_source/user_data_source.dart';
import 'package:opennutritracker/core/data/data_source/weight_log_data_source.dart';
import 'package:opennutritracker/core/data/dbo/app_theme_dbo.dart';
import 'package:opennutritracker/core/data/dbo/calories_profile_dbo.dart';
import 'package:opennutritracker/core/data/dbo/fasting_session_dbo.dart';
import 'package:opennutritracker/core/data/dbo/meal_nutriments_dbo.dart';
import 'package:opennutritracker/core/data/dbo/water_intake_dbo.dart';
import 'package:opennutritracker/features/gym/data/gym_repository.dart';
import 'package:opennutritracker/features/gym/domain/gym_models.dart';
import 'package:opennutritracker/features/settings/domain/full_backup.dart';
import 'package:opennutritracker/core/data/dbo/config_dbo.dart';
import 'package:opennutritracker/core/data/dbo/meal_dbo.dart';
import 'package:opennutritracker/core/data/dbo/user_dbo.dart';
import 'package:opennutritracker/core/data/dbo/user_gender_dbo.dart';
import 'package:opennutritracker/core/data/dbo/user_pal_dbo.dart';
import 'package:opennutritracker/core/data/dbo/user_weight_goal_dbo.dart';
import 'package:opennutritracker/core/data/repository/config_repository.dart';
import 'package:opennutritracker/core/data/repository/custom_activity_template_repository.dart';
import 'package:opennutritracker/core/data/repository/favourite_meal_repository.dart';
import 'package:opennutritracker/core/data/repository/intake_repository.dart';
import 'package:opennutritracker/core/data/repository/recipe_repository.dart';
import 'package:opennutritracker/core/data/repository/tracked_day_repository.dart';
import 'package:opennutritracker/core/data/repository/user_activity_repository.dart';
import 'package:opennutritracker/core/data/repository/weight_log_repository.dart';
import 'package:opennutritracker/features/settings/domain/export_import_failure.dart';
import 'package:opennutritracker/features/settings/domain/usecase/export_data_usecase.dart';
import 'package:opennutritracker/features/settings/domain/usecase/import_data_usecase.dart';
import 'package:opennutritracker/features/settings/presentation/bloc/export_import_bloc.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

import '../helpers/fake_hive_db_provider.dart';
import '../helpers/hive_test_setup.dart';

class _FakePathProvider extends PathProviderPlatform
    with MockPlatformInterfaceMixin {
  _FakePathProvider(this.root);

  final String root;

  @override
  Future<String?> getApplicationDocumentsPath() async => root;
}

/// Same shape as `import_data_usecase_upsert_test.dart`.
final class _PickedFile extends PlatformFile {
  _PickedFile(this.name, this.uri);

  @override
  final String name;

  @override
  final Uri uri;

  @override
  Never get xFile => throw UnimplementedError();

  @override
  int? lengthSync() => null;

  @override
  Future<int> length() => File(path!).length();

  @override
  Future<Uint8List> readAsBytes() => File(path!).readAsBytes();

  @override
  Stream<Uint8List> readAsByteStream() => File(path!).openRead().cast();
}

/// One phone: its own boxes, exporter and importer.
class _Phone {
  _Phone(this.name, this.dir);

  final String name;
  final Directory dir;
  final boxes = <Box<dynamic>>[];
  late final FakeHiveDBProvider db;
  late final GymRepository gym;
  late final ConfigDataSource config;
  late final ExportDataUsecase exporter;
  late final ImportDataUsecase importer;
  int gymReloads = 0;

  String get zip => '${dir.path}/backup.zip';

  Future<Box<T>> _open<T>(String box) async {
    final opened = await Hive.openBox<T>('full_backup_${name}_$box');
    boxes.add(opened);
    return opened;
  }

  Future<void> open() async {
    db = FakeHiveDBProvider(
      appConfigBox: await _open('app_config'),
      configBox: await _open('config'),
      intakeBox: await _open('intake'),
      trackedDayBox: await _open('tracked'),
      userActivityBox: await _open('activity'),
      recipeBox: await _open('recipe'),
      customMealBox: await _open('custom_meal'),
      weightLogBox: await _open('weight'),
      customActivityTemplateBox: await _open('template'),
      favouriteMealBox: await _open('favourite'),
      userBox: await _open('user'),
      waterIntakeBox: await _open('water'),
      fastingBox: await _open('fasting'),
      savedMealBox: await _open('saved_meal'),
    );
    gym = GymRepository(
      await _open('gym_ex'),
      await _open('gym_ses'),
      await _open('gym_rou'),
      await _open('gym_meta'),
    );
    config = ConfigDataSource(db);
    await config.initializeConfig();
    final activities = UserActivityRepository(UserActivityDataSource(db));
    final intakes = IntakeRepository(IntakeDataSource(db));
    final days = TrackedDayRepository(TrackedDayDataSource(db));
    final recipes = RecipeRepository(RecipeDataSource(db));
    final weight = WeightLogRepository(WeightLogDataSource(db));
    final templates = CustomActivityTemplateRepository(
      CustomActivityTemplateDataSource(db),
    );
    final configs = ConfigRepository(config);
    final favourites = FavouriteMealRepository(
      FavouriteMealDataSource(db),
      CustomMealDataSource(db),
      RecipeDataSource(db),
    );
    final backup = FullBackup(db, gym);
    exporter = ExportDataUsecase(
      activities,
      intakes,
      days,
      recipes,
      CustomMealDataSource(db),
      weight,
      templates,
      configs,
      favourites,
      fullBackup: backup,
    );
    importer = ImportDataUsecase(
      activities,
      intakes,
      days,
      recipes,
      weight,
      templates,
      configs,
      favourites,
      fullBackup: backup,
      onFullBackupRestored: () async => gymReloads++,
      pickFile: () async => _PickedFile('backup.zip', File(zip).uri),
    );
  }

  Future<Archive> archive({ExportFormat format = ExportFormat.json}) =>
      exporter.assembleArchive(
        format: format,
        userActivityJsonFileName: ExportImportBloc.userActivityJsonFileName,
        userIntakeJsonFileName: ExportImportBloc.userIntakeJsonFileName,
        trackedDayJsonFileName: ExportImportBloc.trackedDayJsonFileName,
        recipeJsonFileName: ExportImportBloc.recipeJsonFileName,
        weightLogJsonFileName: ExportImportBloc.weightLogJsonFileName,
        customActivityTemplateJsonFileName:
            ExportImportBloc.customActivityTemplateJsonFileName,
      );

  Future<bool> restore(Archive archive) {
    File(zip).writeAsBytesSync(ZipEncoder().encode(archive));
    return importer.importData(
      ExportImportBloc.userActivityJsonFileName,
      ExportImportBloc.userIntakeJsonFileName,
      ExportImportBloc.trackedDayJsonFileName,
      ExportImportBloc.recipeJsonFileName,
      ExportImportBloc.weightLogJsonFileName,
      ExportImportBloc.customActivityTemplateJsonFileName,
    );
  }

  /// Everything stored, as text, to compare two phones.
  Future<Map<String, String>> contents() => FullBackup(db, gym).export();

  Future<void> close() async {
    for (final box in boxes) {
      await box.deleteFromDisk();
    }
  }
}

MealDBO _food(String name, {String? photo}) => MealDBO(
  localImagePath: photo,
  code: 'code-$name',
  name: name,
  brands: null,
  thumbnailImageUrl: null,
  mainImageUrl: null,
  url: null,
  mealQuantity: '100',
  mealUnit: 'g',
  servingQuantity: 40,
  servingUnit: 'g',
  servingSize: '1 roti',
  nutriments: MealNutrimentsDBO(
    energyKcal100: 297,
    carbohydrates100: 46,
    fat100: 7,
    proteins100: 10,
    sugars100: 2,
    saturatedFat100: 1,
    fiber100: 9,
  ),
  source: MealSourceDBO.custom,
);

UserDBO _user(double kg) => UserDBO(
  birthday: DateTime(1998, 6, 15),
  heightCM: 178,
  weightKG: kg,
  gender: UserGenderDBO.male,
  goal: UserWeightGoalDBO.loseWeight,
  pal: UserPALDBO.active,
  weeklyWeightGoalKg: -0.5,
  caloriesProfile: CaloriesProfileDBO.averaged,
  targetWeightKg: 68,
  caloriesTaperEnabled: true,
);

const _bench = Exercise(
  id: 'bench',
  name: 'Bench Press',
  muscle: MuscleGroup.chest,
  isCustom: true,
);

/// A tapIn backup carries everything a new phone needs, not only the diary.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory dir;
  late PathProviderPlatform originalPathProvider;
  late _Phone old;
  late _Phone fresh;

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('full_backup_test');
    Hive.init(dir.path);
    registerHiveAdaptersOnce();
    originalPathProvider = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _FakePathProvider(dir.path);
    old = _Phone('old', dir);
    fresh = _Phone('fresh', dir);
    await old.open();
    await fresh.open();

    await old.gym.saveExercise(_bench);
    await old.gym.saveRoutine(
      Routine(
        id: 'push',
        name: 'Push',
        exercises: [
          WorkoutExercise.of(_bench, sets: const [SetEntry(weightKg: 60)]),
        ],
      ),
    );
    await old.gym.saveSession(
      WorkoutSession(
        id: 's1',
        name: 'Push',
        routineId: 'push',
        startedAt: DateTime(2026, 12, 30, 18),
        endedAt: DateTime(2026, 12, 30, 19),
        exercises: [
          WorkoutExercise.of(
            _bench,
            sets: const [SetEntry(weightKg: 62.5, reps: 8, rir: 2, done: true)],
          ),
        ],
      ),
    );
    await old.gym.saveRestDays({'2026-12-31'});
    await old.db.waterIntakeBox.put(
      'w1',
      WaterIntakeDBO(
        id: 'w1',
        dateTime: DateTime(2026, 12, 30, 9),
        amountMl: 250,
      ),
    );
    await old.db.fastingBox.put(
      'f1',
      FastingSessionDBO(
        id: 'f1',
        startedAt: DateTime(2026, 12, 29, 20),
        targetDurationMinutes: 960,
        completedAt: DateTime(2026, 12, 30, 12),
      ),
    );
    await CustomMealDataSource(old.db).saveCustomMeal(_food('Roti'));
    await SavedMealDataSource(old.db).save(
      SavedMealEntity(
        id: 'm1',
        name: 'Thali',
        items: [
          SavedMealItem(
            meal: MealEntity.fromMealDBO(
              _food('Roti', photo: 'meal_images/roti.webp'),
            ),
            amount: 80,
            unit: 'serving',
          ),
        ],
        createdAt: DateTime(2026, 12, 1),
        updatedAt: DateTime(2026, 12, 2),
        lastLoggedAt: DateTime(2026, 12, 3),
        timesLogged: 4,
      ),
    );
    await old.config.setConfigFavouriteSavedMeals(['m1']);
    await UserDataSource(old.db).saveUserData(_user(71.5));
    await old.config.setConfigTrackWater(true);
    await old.config.setConfigLockedKcalGoal(2200);
    await old.config.setConfigAppTheme(AppThemeDBO.dark);
    await old.config.setConfigBodyWeightUnitIndex(1);

    // The new phone has been set up already, with another weight.
    await UserDataSource(fresh.db).saveUserData(_user(80));
  });

  tearDown(() async {
    PathProviderPlatform.instance = originalPathProvider;
    await old.close();
    await fresh.close();
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  test('a new phone gets everything back', () async {
    expect(await fresh.restore(await old.archive()), isTrue);

    final set = fresh.gym.getSessions().single.exercises.single.sets.single;
    expect((set.weightKg, set.reps, set.rir), (62.5, 8, 2));
    expect((await UserDataSource(fresh.db).getUserData()).weightKG, 71.5);
    expect(fresh.db.waterIntakeBox.get('w1')!.amountMl, 250);
    expect(fresh.db.customMealBox.values.single.name, 'Roti');
    final thali = SavedMealDataSource(fresh.db).getAll().single;
    expect((thali.name, thali.timesLogged), ('Thali', 4));
    expect(thali.totalKcal, closeTo(237.6, .01));
    expect(fresh.config.getConfigNow().favouriteSavedMeals, ['m1']);
    final config = await fresh.config.getConfig();
    expect(config.trackWater, isTrue);
    expect(config.selectedAppTheme, AppThemeDBO.dark);
    expect(await fresh.contents(), await old.contents());
    expect(fresh.gymReloads, 1);
  });

  test('a photo only a saved meal has is in the backup', () async {
    final photo = File('${dir.path}/meal_images/roti.webp')
      ..createSync(recursive: true)
      ..writeAsBytesSync([1, 2, 3]);
    final names = (await old.archive()).files.map((f) => f.name);
    expect(names, contains('meal_images/roti.webp'));
    expect(photo.existsSync(), isTrue);
  });

  test('restoring twice makes no duplicates', () async {
    await fresh.restore(await old.archive());
    await fresh.restore(await old.archive());
    expect(await fresh.contents(), await old.contents());
  });

  test('what is only on the new phone is kept', () async {
    await fresh.gym.saveRestDays({'2026-12-28'});
    await CustomMealDataSource(fresh.db).saveCustomMeal(_food('Dal'));
    await fresh.restore(await old.archive());
    expect(fresh.gym.getRestDays(), {'2026-12-28', '2026-12-31'});
    expect(fresh.db.customMealBox.values.map((m) => m.name), ['Dal', 'Roti']);
  });

  test('a backup from before this still restores and clears nothing', () async {
    final archive = Archive();
    for (final f in (await old.archive()).files) {
      if (!FullBackup.files.contains(f.name)) archive.addFile(f);
    }
    await fresh.config.setConfigTrackWater(true);
    final before = await fresh.contents();
    expect(await fresh.restore(archive), isTrue);
    expect(await fresh.contents(), before);
  });

  for (final (name, text) in [
    (FullBackup.gymFile, '{"sessions": [{"id": "x"}]}'),
    (FullBackup.waterFile, '{"not": "a list"}'),
    (FullBackup.fastingFile, '[{"id": 1}]'),
    (FullBackup.customFoodsFile, '[{"name": 3}]'),
    (FullBackup.savedMealsFile, '[{"id": "x"}]'),
    (FullBackup.profileFile, '{"birthday": "x"}'),
    (FullBackup.settingsFile, '{"trackWater": "yes"}'),
    (FullBackup.settingsFile, 'not json'),
  ]) {
    test('a broken $name ($text) is refused, nothing written', () async {
      final archive = Archive();
      for (final f in (await old.archive()).files) {
        if (f.name != name) archive.addFile(f);
      }
      final bytes = utf8.encode(text);
      archive.addFile(ArchiveFile(name, bytes.length, bytes));
      final before = await fresh.contents();
      await expectLater(
        fresh.restore(archive),
        throwsA(
          isA<ExportImportFailure>().having(
            (e) => e.reason,
            'reason',
            ExportImportFailureReason.unreadableOrWrongFormat,
          ),
        ),
      );
      expect(await fresh.contents(), before);
    });
  }

  test('permissions, consents and health state do not travel', () async {
    final names = ConfigDBO.empty().toJson().keys.toSet();
    expect(names, containsAll(FullBackup.settingKeys));
    for (final key in [
      'hasAcceptedPolicy',
      'hasAcceptedSendAnonymousData',
      'notificationsEnabled',
      'healthImportEnabled',
      'stepsHealthSync',
      'trackedDaysOffsetMinutes',
    ]) {
      expect(FullBackup.settingKeys, isNot(contains(key)));
    }
  });

  test('a CSV export stays CSV only', () async {
    final archive = await old.archive(format: ExportFormat.csv);
    expect(archive.files.where((f) => f.name.endsWith('.json')), isEmpty);
  });
}
