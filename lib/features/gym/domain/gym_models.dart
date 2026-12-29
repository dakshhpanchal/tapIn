import 'dart:convert';

/// Muscle groups an exercise is filed under, in the order the picker lists
/// them.
enum MuscleGroup {
  chest('Chest'),
  back('Back'),
  shoulders('Shoulders'),
  biceps('Biceps'),
  triceps('Triceps'),
  forearms('Forearms'),
  quads('Quads'),
  hamstrings('Hamstrings'),
  glutes('Glutes'),
  calves('Calves'),
  abs('Abs'),
  fullBody('Full Body');

  final String label;
  const MuscleGroup(this.label);

  static MuscleGroup fromName(String? name) => MuscleGroup.values.firstWhere(
    (m) => m.name == name,
    orElse: () => MuscleGroup.fullBody,
  );
}

/// How an exercise is logged: weight × reps, or reps with optional extra
/// weight (pull-ups, dips).
enum ExerciseKind {
  weighted,
  bodyweight;

  static ExerciseKind fromName(String? name) => ExerciseKind.values.firstWhere(
    (k) => k.name == name,
    orElse: () => ExerciseKind.weighted,
  );
}

class Exercise {
  final String id;
  final String name;
  final MuscleGroup muscle;
  final ExerciseKind kind;
  final String equipment;
  final bool isCustom;

  /// Weight is logged in machine plates (stack position), not kg or lb.
  final bool plates;

  const Exercise({
    required this.id,
    required this.name,
    required this.muscle,
    this.kind = ExerciseKind.weighted,
    this.equipment = '',
    this.isCustom = false,
    this.plates = false,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'muscle': muscle.name,
    'kind': kind.name,
    'equipment': equipment,
    'isCustom': isCustom,
    'plates': plates,
  };

  factory Exercise.fromJson(Map<String, dynamic> json) => Exercise(
    id: json['id'] as String,
    name: json['name'] as String,
    muscle: MuscleGroup.fromName(json['muscle'] as String?),
    kind: ExerciseKind.fromName(json['kind'] as String?),
    equipment: (json['equipment'] as String?) ?? '',
    isCustom: (json['isCustom'] as bool?) ?? false,
    plates: (json['plates'] as bool?) ?? false,
  );
}

/// One set. Weight is always stored in kilograms; the UI converts for display.
class SetEntry {
  final double weightKg;
  final int reps;
  final bool done;
  final bool warmup;

  /// Reps in reserve: how many more reps were left. Null when not entered,
  /// which counts as 0 (to failure); see [rirOrZero].
  final int? rir;

  const SetEntry({
    this.weightKg = 0,
    this.reps = 0,
    this.done = false,
    this.warmup = false,
    this.rir,
  });

  int get rirOrZero => rir ?? 0;

  /// Use [clearRir] to blank the RIR; a null [rir] keeps the current one.
  SetEntry copyWith({
    double? weightKg,
    int? reps,
    bool? done,
    bool? warmup,
    int? rir,
    bool clearRir = false,
  }) => SetEntry(
    weightKg: weightKg ?? this.weightKg,
    reps: reps ?? this.reps,
    done: done ?? this.done,
    warmup: warmup ?? this.warmup,
    rir: clearRir ? null : (rir ?? this.rir),
  );

  Map<String, dynamic> toJson() => {
    'w': weightKg,
    'r': reps,
    'd': done,
    'wu': warmup,
    if (rir != null) 'rir': rir,
  };

  factory SetEntry.fromJson(Map<String, dynamic> json) => SetEntry(
    weightKg: (json['w'] as num?)?.toDouble() ?? 0,
    reps: (json['r'] as num?)?.toInt() ?? 0,
    done: (json['d'] as bool?) ?? false,
    warmup: (json['wu'] as bool?) ?? false,
    rir: (json['rir'] as num?)?.toInt(),
  );
}

/// An exercise inside a workout (or routine), with the name and muscle group
/// copied in so history stays readable if the exercise is later renamed or
/// deleted.
class WorkoutExercise {
  final String exerciseId;
  final String name;
  final MuscleGroup muscle;
  final ExerciseKind kind;
  final List<SetEntry> sets;

  /// A note for next time, shown the next time this exercise comes up.
  final String note;

  /// Free text for the machine or equipment setup (seat height, pin, grip).
  final String setting;

  /// A standing note from the workout plan ("keep elbows tucked"), shown
  /// while you do the exercise. Separate from [note], which is for next time.
  final String planNote;

  /// Weights are machine plates; `SetEntry.weightKg` then holds the plate
  /// count as is, with no kg/lb conversion.
  final bool plates;

  /// Skipped for today: kept in the workout so it can be brought back, but
  /// left out when the workout is finished.
  final bool skipped;

  const WorkoutExercise({
    required this.exerciseId,
    required this.name,
    required this.muscle,
    this.kind = ExerciseKind.weighted,
    this.sets = const [],
    this.note = '',
    this.setting = '',
    this.planNote = '',
    this.plates = false,
    this.skipped = false,
  });

  factory WorkoutExercise.of(Exercise e, {List<SetEntry> sets = const []}) =>
      WorkoutExercise(
        exerciseId: e.id,
        name: e.name,
        muscle: e.muscle,
        kind: e.kind,
        sets: sets,
        plates: e.plates,
      );

  WorkoutExercise copyWith({
    String? name,
    MuscleGroup? muscle,
    List<SetEntry>? sets,
    String? note,
    String? setting,
    String? planNote,
    bool? plates,
    bool? skipped,
  }) => WorkoutExercise(
    exerciseId: exerciseId,
    name: name ?? this.name,
    muscle: muscle ?? this.muscle,
    kind: kind,
    sets: sets ?? this.sets,
    note: note ?? this.note,
    setting: setting ?? this.setting,
    planNote: planNote ?? this.planNote,
    plates: plates ?? this.plates,
    skipped: skipped ?? this.skipped,
  );

  Map<String, dynamic> toJson() => {
    'exerciseId': exerciseId,
    'name': name,
    'muscle': muscle.name,
    'kind': kind.name,
    'sets': [for (final s in sets) s.toJson()],
    'note': note,
    'setting': setting,
    if (planNote.isNotEmpty) 'planNote': planNote,
    'plates': plates,
    if (skipped) 'skipped': true,
  };

  factory WorkoutExercise.fromJson(Map<String, dynamic> json) =>
      WorkoutExercise(
        exerciseId: json['exerciseId'] as String,
        name: json['name'] as String,
        muscle: MuscleGroup.fromName(json['muscle'] as String?),
        kind: ExerciseKind.fromName(json['kind'] as String?),
        sets: [
          for (final s in (json['sets'] as List? ?? const []))
            SetEntry.fromJson(Map<String, dynamic>.from(s as Map)),
        ],
        note: (json['note'] as String?) ?? '',
        setting: (json['setting'] as String?) ?? '',
        planNote: (json['planNote'] as String?) ?? '',
        plates: (json['plates'] as bool?) ?? false,
        skipped: (json['skipped'] as bool?) ?? false,
      );
}

class WorkoutSession {
  final String id;
  final String name;
  final DateTime startedAt;
  final DateTime? endedAt;
  final String notes;
  final List<WorkoutExercise> exercises;

  /// The workout plan this one was started from, so weights and units changed
  /// during the workout can be carried back into the plan. Null for an empty
  /// workout and for everything saved before this existed.
  final String? routineId;

  const WorkoutSession({
    required this.id,
    required this.name,
    required this.startedAt,
    this.endedAt,
    this.notes = '',
    this.exercises = const [],
    this.routineId,
  });

  bool get isFinished => endedAt != null;

  Duration get duration => (endedAt ?? DateTime.now()).difference(startedAt);

  WorkoutSession copyWith({
    String? name,
    DateTime? startedAt,
    DateTime? endedAt,
    String? notes,
    List<WorkoutExercise>? exercises,
  }) => WorkoutSession(
    id: id,
    name: name ?? this.name,
    startedAt: startedAt ?? this.startedAt,
    endedAt: endedAt ?? this.endedAt,
    notes: notes ?? this.notes,
    exercises: exercises ?? this.exercises,
    routineId: routineId,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'startedAt': startedAt.toIso8601String(),
    'endedAt': endedAt?.toIso8601String(),
    'notes': notes,
    'exercises': [for (final e in exercises) e.toJson()],
    if (routineId != null) 'routineId': routineId,
  };

  factory WorkoutSession.fromJson(Map<String, dynamic> json) => WorkoutSession(
    id: json['id'] as String,
    name: json['name'] as String,
    startedAt: DateTime.parse(json['startedAt'] as String),
    endedAt: json['endedAt'] == null
        ? null
        : DateTime.parse(json['endedAt'] as String),
    notes: (json['notes'] as String?) ?? '',
    exercises: [
      for (final e in (json['exercises'] as List? ?? const []))
        WorkoutExercise.fromJson(Map<String, dynamic>.from(e as Map)),
    ],
    routineId: json['routineId'] as String?,
  );

  String encode() => jsonEncode(toJson());
  factory WorkoutSession.decode(String raw) =>
      WorkoutSession.fromJson(jsonDecode(raw) as Map<String, dynamic>);
}

/// A reusable workout plan: the exercises and how many sets to start with.
class Routine {
  final String id;
  final String name;
  final List<WorkoutExercise> exercises;

  /// Position in the "My workouts" list; the user can reorder it.
  final int order;

  const Routine({
    required this.id,
    required this.name,
    this.exercises = const [],
    this.order = 0,
  });

  Routine copyWith({List<WorkoutExercise>? exercises, int? order}) => Routine(
    id: id,
    name: name,
    exercises: exercises ?? this.exercises,
    order: order ?? this.order,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'exercises': [for (final e in exercises) e.toJson()],
    'order': order,
  };

  factory Routine.fromJson(Map<String, dynamic> json) => Routine(
    id: json['id'] as String,
    name: json['name'] as String,
    exercises: [
      for (final e in (json['exercises'] as List? ?? const []))
        WorkoutExercise.fromJson(Map<String, dynamic>.from(e as Map)),
    ],
    order: (json['order'] as num?)?.toInt() ?? 0,
  );

  String encode() => jsonEncode(toJson());
  factory Routine.decode(String raw) =>
      Routine.fromJson(jsonDecode(raw) as Map<String, dynamic>);
}
