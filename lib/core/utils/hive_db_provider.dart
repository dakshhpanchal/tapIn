import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:opennutritracker/core/data/data_source/custom_activity_template_dbo.dart';
import 'package:opennutritracker/core/data/data_source/user_activity_dbo.dart';
import 'package:opennutritracker/core/data/dbo/config_dbo.dart';
import 'package:opennutritracker/core/data/dbo/favourite_meal_dbo.dart';
import 'package:opennutritracker/core/data/dbo/fasting_session_dbo.dart';
import 'package:opennutritracker/core/data/dbo/intake_dbo.dart';
import 'package:opennutritracker/core/data/dbo/meal_dbo.dart';
import 'package:opennutritracker/core/data/dbo/profile_dbo.dart';
import 'package:opennutritracker/core/data/dbo/recipe_dbo.dart';
import 'package:opennutritracker/core/data/dbo/tracked_day_dbo.dart';
import 'package:opennutritracker/core/data/dbo/user_dbo.dart';
import 'package:opennutritracker/core/data/dbo/daily_metrics_dbo.dart';
import 'package:opennutritracker/core/data/dbo/water_intake_dbo.dart';
import 'package:opennutritracker/core/data/dbo/weight_log_dbo.dart';
import 'package:opennutritracker/core/utils/off_micronutrient_repair.dart';
import 'package:opennutritracker/core/utils/hive_storage_integrity_exception.dart';
import 'package:opennutritracker/core/utils/hive_zero_tail.dart';
import 'package:opennutritracker/hive_registrar.g.dart';
import 'package:path_provider/path_provider.dart';

/// Owns every Hive box the app uses.
///
/// Boxes fall into two groups. The **global** ones are shared across every
/// profile: the Open Food Facts response cache, the profile registry, the
/// app-wide settings (theme, language, units, notifications, ...), and the
/// reusable content libraries (custom meals, recipes, activity templates).
/// The **per-profile** ones are each profile's own private data — the meal,
/// activity, weight, water and fasting logs, tracked-day totals, the user's
/// body stats, their favourites, and the personal nutrition goals in
/// ConfigBox.
///
/// Per-profile boxes are named by appending the active profile's
/// `boxSuffix`. The first profile carries an empty suffix, so it resolves
/// to the original box names already on disk; that is what lets an
/// existing user keep all their data untouched when they upgrade into a
/// multi-profile build. Switching profiles closes the current set and
/// opens the target's, so the per-profile getters always hand back the
/// boxes belonging to whoever is active right now.
class HiveDBProvider extends ChangeNotifier {
  static bool _adaptersRegistered = false;

  static const configBoxName = 'ConfigBox';
  static const intakeBoxName = 'IntakeBox';
  static const userActivityBoxName = 'UserActivityBox';
  static const userBoxName = 'UserBox';
  static const trackedDayBoxName = 'TrackedDayBox';
  static const customMealBoxName = 'CustomMealBox';
  static const recipeBoxName = 'RecipeBox';

  /// Meals saved with a name, one JSON string each. Shared by every profile,
  /// like recipes.
  static const savedMealBoxName = 'SavedMealBox';
  static const cachedOffMealBoxName = 'CachedOffMealBox';
  // Sidecar to cachedOffMealBox: maps meal `code` -> millisSinceEpoch of
  // last "touch" (creation or user re-select). Used by the TTL sweep so
  // unused cache entries age out after 90 days.
  static const cachedOffMealTimestampsBoxName = 'CachedOffMealTimestampsBox';
  // #70 follow-up: saved Custom activity templates (name + typical kcal).
  static const customActivityTemplateBoxName = 'CustomActivityTemplateBox';
  static const weightLogBoxName = 'WeightLogBox';
  // #32: per-entry water intake log keyed by uuid; one row per sip so the
  // dialog's "undo last" can roll a single entry back without losing the
  // rest of the day.
  static const waterIntakeBoxName = 'WaterIntakeBox';
  static const dailyMetricsBoxName = 'DailyMetricsBox';
  // #84: persisted fasting sessions, one record per start. The data layer
  // intentionally keeps cancelled and completed sessions side by side with no
  // success/failure label on the record — see `FastingSessionDBO`.
  static const fastingBoxName = 'FastingBox';
  // #1307: the foods and meals the user starred. Per-profile — it is the
  // list of what *this* person usually eats, unlike the shared custom-meal
  // and recipe libraries it may point into.
  static const favouriteMealBoxName = 'FavouriteMealBox';
  // tapIn habits: one JSON string per habit, with its entries. Per-profile.
  static const habitBoxName = 'HabitBox';
  // #471: registry of profiles. Global — shared across every profile so
  // the app can enumerate and switch profiles before any one of them is
  // active.
  static const profileBoxName = 'ProfileBox';
  // #471: app-wide settings shared across every profile (theme, language,
  // units, notifications, anonymous-data consent, view preferences, ...).
  // Only the genuinely personal nutrition goals live in the per-profile
  // ConfigBox; everything else is read from here.
  static const appConfigBoxName = 'AppConfigBox';
  // tapIn gym tracker: exercises, finished workouts, routines and the workout
  // in progress, each stored as JSON strings. Global rather than per-profile.
  static const gymExerciseBoxName = 'GymExerciseBox';
  static const gymSessionBoxName = 'GymSessionBox';
  static const gymRoutineBoxName = 'GymRoutineBox';
  static const gymMetaBoxName = 'GymMetaBox';

  // The base names of every per-profile box, used when opening, closing,
  // or deleting a profile's box-set. The custom-meal, recipe and
  // activity-template libraries are deliberately NOT here — they are shared
  // content (see the global boxes below), not per-profile data.
  static const perProfileBoxNames = <String>[
    configBoxName,
    intakeBoxName,
    userActivityBoxName,
    userBoxName,
    trackedDayBoxName,
    weightLogBoxName,
    waterIntakeBoxName,
    dailyMetricsBoxName,
    fastingBoxName,
    favouriteMealBoxName,
    habitBoxName,
  ];

  // Global boxes — opened once, never closed on a profile switch.
  Box<MealDBO>? _cachedOffMealBox;

  /// The search cache, once [openSearchCache] has opened it.
  Box<MealDBO> get cachedOffMealBox =>
      _requireBox(_cachedOffMealBox, cachedOffMealBoxName);

  Future<(Box<MealDBO>, Box<int>)>? _searchCache;

  /// Where it is not, its rows are repaired as it is opened.
  bool get searchCacheOpen => _cachedOffMealBox != null;

  /// Opens the search cache, the first time it is asked for. Not part of
  /// start-up: it can hold thousands of products, and no screen the app opens
  /// on reads it.
  Future<(Box<MealDBO>, Box<int>)> openSearchCache() =>
      _searchCache ??= _openSearchCache();

  Future<(Box<MealDBO>, Box<int>)> _openSearchCache() async {
    final boxes = await (
      _openEncryptedBox<MealDBO>(cachedOffMealBoxName, repair: true),
      _openEncryptedBox<int>(cachedOffMealTimestampsBoxName, repair: true),
    ).wait;
    // As at start-up for the other boxes, before anything reads it (#1152).
    await OffMicronutrientRepair.repairMealBox(boxes.$1);
    _cachedOffMealBox = boxes.$1;
    return boxes;
  }
  late final Box<ProfileDBO> profileBox;
  // Backed by a getter so a scoped provider (cross-profile writes) can point
  // it at the real shared box without going through initHiveDB.
  late final Box<ConfigDBO> _appConfigBox;
  Box<ConfigDBO> get appConfigBox => _appConfigBox;
  // Shared content libraries — reusable definitions, not personal logs, so
  // every profile draws from the same set.
  late final Box<MealDBO> customMealBox;
  late final Box<RecipeDBO> recipeBox;
  late final Box<String> savedMealBox;
  late final Box<CustomActivityTemplateDBO> customActivityTemplateBox;
  late final Box<String> gymExerciseBox;
  late final Box<String> gymSessionBox;
  late final Box<String> gymRoutineBox;
  late final Box<String> gymMetaBox;
  // False on providers that never ran [initHiveDB] (scoped providers, tests),
  // whose gym boxes were never opened.
  bool gymBoxesOpen = false;

  // Per-profile boxes. Nullable rather than `late` so that a read during
  // the brief close/open window of a profile switch throws a descriptive
  // error through `_requireBox` instead of Hive's opaque closed-box error.
  Box<ConfigDBO>? _configBox;
  Box<IntakeDBO>? _intakeBox;
  Box<UserActivityDBO>? _userActivityBox;
  Box<UserDBO>? _userBox;
  Box<TrackedDayDBO>? _trackedDayBox;
  Box<WeightLogDBO>? _weightLogBox;
  Box<WaterIntakeDBO>? _waterIntakeBox;
  Box<DailyMetricsDBO>? _dailyMetricsBox;
  Box<FastingSessionDBO>? _fastingBox;
  Box<FavouriteMealDBO>? _favouriteMealBox;
  Box<String>? _habitBox;

  /// Null while a profile switch is under way, and on providers whose
  /// profile was never opened.
  Box<String>? get habitBox => _switching ? null : _habitBox;

  late final HiveAesCipher _cipher;
  String _activeProfileId = '';
  String _activeBoxSuffix = '';
  bool _switching = false;

  String get activeProfileId => _activeProfileId;

  Box<ConfigDBO> get configBox => _requireBox(_configBox, configBoxName);
  Box<IntakeDBO> get intakeBox => _requireBox(_intakeBox, intakeBoxName);
  Box<UserActivityDBO> get userActivityBox =>
      _requireBox(_userActivityBox, userActivityBoxName);
  Box<UserDBO> get userBox => _requireBox(_userBox, userBoxName);
  Box<TrackedDayDBO> get trackedDayBox =>
      _requireBox(_trackedDayBox, trackedDayBoxName);
  Box<WeightLogDBO> get weightLogBox =>
      _requireBox(_weightLogBox, weightLogBoxName);
  Box<WaterIntakeDBO> get waterIntakeBox =>
      _requireBox(_waterIntakeBox, waterIntakeBoxName);
  Box<DailyMetricsDBO> get dailyMetricsBox =>
      _requireBox(_dailyMetricsBox, dailyMetricsBoxName);

  /// Null while a profile switch is under way, or where it was never opened.
  Box<DailyMetricsDBO>? get dailyMetricsBoxIfOpen =>
      _switching ? null : _dailyMetricsBox;
  Box<FastingSessionDBO> get fastingBox =>
      _requireBox(_fastingBox, fastingBoxName);
  Box<FavouriteMealDBO> get favouriteMealBox =>
      _requireBox(_favouriteMealBox, favouriteMealBoxName);

  Box<T> _requireBox<T>(Box<T>? box, String name) {
    if (_switching) {
      throw StateError(
        'Tried to read "$name" while a profile switch was in progress.',
      );
    }
    if (box == null) {
      throw StateError(
        'Tried to read "$name" before any profile box-set was opened.',
      );
    }
    return box;
  }

  /// Resolves a per-profile box name for a given profile suffix. The
  /// default profile (`suffix == ''`) keeps the legacy unsuffixed name.
  static String boxNameFor(String base, String suffix) =>
      suffix.isEmpty ? base : '${base}_$suffix';

  /// Opens the global boxes and registers all adapters. Per-profile
  /// boxes are opened separately via [openProfileBoxes] once the caller
  /// (the locator's startup migration) has decided which profile is
  /// active.
  Future<void> initHiveDB(Uint8List encryptionKey) async {
    _cipher = HiveAesCipher(encryptionKey);
    await Hive.initFlutter();
    // Delegate to the generated registrar so any new DBO type added to
    // the project is registered automatically on the next `just build`.
    // Registering by hand had drifted out of sync — `CaloriesProfileDBO`
    // (#7 on UserDBO) was missing, causing every save with a non-null
    // hormone profile to throw, which the previous broken async chains
    // swallowed silently. Result: profile reset to null on app relaunch.
    if (!_adaptersRegistered) {
      Hive.registerAdapters();
      _adaptersRegistered = true;
    }

    // Side by side: each is a file of its own.
    await Future.wait<void>([
      _open<ProfileDBO>(profileBoxName, (b) => profileBox = b),
      _open<ConfigDBO>(appConfigBoxName, (b) => _appConfigBox = b),
      _open<MealDBO>(customMealBoxName, (b) => customMealBox = b),
      _open<RecipeDBO>(recipeBoxName, (b) => recipeBox = b),
      _open<String>(savedMealBoxName, (b) => savedMealBox = b),
      _open<CustomActivityTemplateDBO>(
        customActivityTemplateBoxName,
        (b) => customActivityTemplateBox = b,
      ),
      _open<String>(gymExerciseBoxName, (b) => gymExerciseBox = b),
      _open<String>(gymSessionBoxName, (b) => gymSessionBox = b),
      _open<String>(gymRoutineBoxName, (b) => gymRoutineBox = b),
      _open<String>(gymMetaBoxName, (b) => gymMetaBox = b),
    ]);
    gymBoxesOpen = true;
  }

  /// Opens the per-profile box-set for [profileId] / [boxSuffix] and
  /// marks it active. Used once at startup for the active profile.
  Future<void> openProfileBoxes(String profileId, String boxSuffix) async {
    _activeProfileId = profileId;
    _activeBoxSuffix = boxSuffix;
    await _openActiveProfileBoxes();
  }

  /// Closes the current profile's box-set and opens [profileId]'s. The
  /// `_switching` guard makes any racing read fail loudly rather than
  /// hitting a half-open box. A second call while the first is still
  /// in-flight is silently ignored to avoid interleaving close/open
  /// cycles.
  Future<void> switchProfile(String profileId, String boxSuffix) async {
    if (profileId == _activeProfileId) return;
    if (_switching) return;
    _switching = true;
    try {
      await _closeActiveProfileBoxes();
      _activeProfileId = profileId;
      _activeBoxSuffix = boxSuffix;
      await _openActiveProfileBoxes();
    } finally {
      _switching = false;
    }
    notifyListeners();
  }

  Future<void> _openActiveProfileBoxes() async {
    final suffix = _activeBoxSuffix;
    String name(String base) => boxNameFor(base, suffix);
    await Future.wait<void>([
      _open<ConfigDBO>(name(configBoxName), (b) => _configBox = b),
      _open<IntakeDBO>(name(intakeBoxName), (b) => _intakeBox = b),
      _open<UserActivityDBO>(name(userActivityBoxName), (b) => _userActivityBox = b),
      _open<UserDBO>(name(userBoxName), (b) => _userBox = b),
      _open<TrackedDayDBO>(name(trackedDayBoxName), (b) => _trackedDayBox = b),
      _open<WeightLogDBO>(name(weightLogBoxName), (b) => _weightLogBox = b),
      _open<WaterIntakeDBO>(name(waterIntakeBoxName), (b) => _waterIntakeBox = b),
      _open<DailyMetricsDBO>(name(dailyMetricsBoxName), (b) => _dailyMetricsBox = b),
      _open<FastingSessionDBO>(name(fastingBoxName), (b) => _fastingBox = b),
      _open<FavouriteMealDBO>(name(favouriteMealBoxName), (b) => _favouriteMealBox = b),
      _open<String>(name(habitBoxName), (b) => _habitBox = b),
    ]);
  }

  Future<void> _open<E>(String name, void Function(Box<E>) opened) async =>
      opened(await _openEncryptedBox<E>(name));

  Future<void> _closeActiveProfileBoxes() async {
    await Future.wait([
      if (_configBox != null) _configBox!.close(),
      if (_intakeBox != null) _intakeBox!.close(),
      if (_userActivityBox != null) _userActivityBox!.close(),
      if (_userBox != null) _userBox!.close(),
      if (_trackedDayBox != null) _trackedDayBox!.close(),
      if (_weightLogBox != null) _weightLogBox!.close(),
      if (_waterIntakeBox != null) _waterIntakeBox!.close(),
      if (_dailyMetricsBox != null) _dailyMetricsBox!.close(),
      if (_fastingBox != null) _fastingBox!.close(),
      if (_favouriteMealBox != null) _favouriteMealBox!.close(),
      if (_habitBox != null) _habitBox!.close(),
    ]);
    _configBox = null;
    _intakeBox = null;
    _userActivityBox = null;
    _userBox = null;
    _trackedDayBox = null;
    _weightLogBox = null;
    _waterIntakeBox = null;
    _dailyMetricsBox = null;
    _fastingBox = null;
    _favouriteMealBox = null;
    _habitBox = null;
  }

  /// Opens (or returns the already-open) box for an arbitrary profile
  /// suffix, using the shared encryption cipher. Used to read/write a
  /// profile other than the active one — e.g. copying a meal into another
  /// profile — without disturbing the active box-set.
  Future<Box<E>> _openEncryptedBox<E>(
    String name, {
    bool repair = false,
    bool afterTailFix = false,
  }) async {
    try {
      return await Hive.openBox<E>(
        name,
        encryptionCipher: _cipher,
        // Wrong encryption key makes frame CRCs fail. Hive's default
        // crashRecovery=true then truncates the file to "repair" it, which
        // silently wipes user data after a secure-storage key loss. Fail loud
        // instead so the data files remain intact for recovery.
        // [repair] is for what can be fetched again.
        crashRecovery: repair,
      );
    } on HiveError catch (error, stackTrace) {
      // Typical message: "Wrong checksum in hive file $path. ..."
      final lower = error.message.toLowerCase();
      if (lower.contains('checksum') ||
          lower.contains('corrupted') ||
          lower.contains('crc')) {
        // Empty bytes left by a power cut hold no data: cut them off and try
        // once more. A wrong key still fails the second time.
        if (!afterTailFix && await _dropZeroTailOf(name)) {
          return _openEncryptedBox<E>(name, repair: repair, afterTailFix: true);
        }
        Error.throwWithStackTrace(
          HiveStorageIntegrityException.wrongKeyOrCorrupted(error),
          stackTrace,
        );
      }
      rethrow;
    }
  }

  Future<bool> _dropZeroTailOf(String name) async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      return await dropZeroTail(File('${dir.path}/${name.toLowerCase()}.hive'));
    } on Exception {
      return false;
    }
  }

  Future<Box<E>> openScopedBox<E>(String baseName, String boxSuffix) {
    return _openEncryptedBox<E>(boxNameFor(baseName, boxSuffix));
  }

  /// Closes a box previously opened via [openScopedBox]. Callers that open a
  /// scoped box-set for a one-off operation (e.g. copying an intake into a
  /// profile that isn't active) should close it afterwards so it doesn't
  /// stay resident — mirroring how switching profiles closes the outgoing
  /// box-set. A no-op if the box isn't open.
  Future<void> closeScopedBox<E>(String baseName, String boxSuffix) async {
    final name = boxNameFor(baseName, boxSuffix);
    if (Hive.isBoxOpen(name)) {
      await Hive.box<E>(name).close();
    }
  }

  /// Permanently removes the box-set belonging to [boxSuffix] from disk.
  /// The profile must not be active (close its boxes by switching away
  /// first). The global cache and profile-registry boxes are never
  /// touched here.
  Future<void> deleteProfileBoxes(String boxSuffix) async {
    for (final base in perProfileBoxNames) {
      await Hive.deleteBoxFromDisk(boxNameFor(base, boxSuffix));
    }
  }

  static List<int> generateNewHiveEncryptionKey() => Hive.generateSecureKey();
}
