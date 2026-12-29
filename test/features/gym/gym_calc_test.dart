import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/features/gym/domain/gym_calc.dart';
import 'package:opennutritracker/features/gym/domain/gym_models.dart';

WorkoutExercise _ex(String id, List<SetEntry> sets) => WorkoutExercise(
  exerciseId: id,
  name: id,
  muscle: MuscleGroup.chest,
  sets: sets,
);

SetEntry _set(double kg, int reps, {bool done = true, bool warmup = false}) =>
    SetEntry(weightKg: kg, reps: reps, done: done, warmup: warmup);

WorkoutSession _session(
  String id,
  DateTime start,
  List<WorkoutExercise> exercises, {
  bool finished = true,
}) => WorkoutSession(
  id: id,
  name: id,
  startedAt: start,
  endedAt: finished ? start.add(const Duration(hours: 1)) : null,
  exercises: exercises,
);

void main() {
  test('estimateOneRepMax uses Epley and caps extrapolation at 12 reps', () {
    expect(estimateOneRepMax(100, 1), 100);
    expect(estimateOneRepMax(100, 5), closeTo(116.67, 0.01));
    expect(estimateOneRepMax(100, 30), estimateOneRepMax(100, 12));
    expect(estimateOneRepMax(0, 5), 0);
    expect(estimateOneRepMax(100, 0), 0);
  });

  test('RIR counts as reps that were left: blank is 0', () {
    // 8 reps with 2 left is like 10 to failure.
    expect(estimateOneRepMax(100, 8, rir: 2), estimateOneRepMax(100, 10));
    // A single with reps left is more than the weight.
    expect(estimateOneRepMax(100, 1, rir: 1), estimateOneRepMax(100, 2));
    expect(estimateOneRepMax(100, 10, rir: 5), estimateOneRepMax(100, 12));
    expect(
      setOneRepMax(const SetEntry(weightKg: 100, reps: 5, done: true)),
      estimateOneRepMax(100, 5),
    );
    final e = WorkoutExercise(
      exerciseId: 'b',
      name: 'Bench',
      muscle: MuscleGroup.chest,
      sets: const [
        SetEntry(weightKg: 100, reps: 5, done: true, rir: 3),
        SetEntry(weightKg: 100, reps: 6, done: true),
      ],
    );
    expect(bestOneRepMax(e), estimateOneRepMax(100, 8));
  });

  test('RIR is saved only when entered', () {
    const blank = SetEntry(weightKg: 60, reps: 8);
    expect(blank.toJson().containsKey('rir'), isFalse);
    expect(SetEntry.fromJson(blank.toJson()).rir, isNull);
    expect(blank.rirOrZero, 0);
    final withRir = blank.copyWith(rir: 2);
    expect(SetEntry.fromJson(withRir.toJson()).rir, 2);
    expect(withRir.copyWith(reps: 9).rir, 2);
    expect(withRir.copyWith(clearRir: true).rir, isNull);
  });

  test('previousSet matches working set numbers, skipping warm-ups', () {
    WorkoutExercise ex(List<SetEntry> sets) => WorkoutExercise(
      exerciseId: 'b',
      name: 'Bench',
      muscle: MuscleGroup.chest,
      sets: sets,
    );
    final before = ex(const [
      SetEntry(weightKg: 20, reps: 10, done: true, warmup: true),
      SetEntry(weightKg: 60, reps: 8, done: true, rir: 1),
    ]);
    final now = ex(const [SetEntry(warmup: true), SetEntry(), SetEntry()]);
    expect(previousSet(now, 0, before), isNull);
    expect(previousSet(now, 1, before)!.rir, 1);
    expect(previousSet(now, 2, before), isNull);
  });

  test('volume counts finished working sets only', () {
    final e = _ex('bench', [
      _set(40, 10, warmup: true),
      _set(60, 10),
      _set(60, 8),
      _set(60, 8, done: false),
    ]);
    expect(exerciseVolume(e), 60 * 10 + 60 * 8);
    expect(bestWeight(e), 60);
    expect(sessionSetCount(_session('s', DateTime(2026), [e])), 2);
  });

  test('exerciseHistory is oldest first and skips unfinished sessions', () {
    final sessions = [
      _session('b', DateTime(2026, 2), [
        _ex('bench', [_set(70, 5)]),
      ]),
      _session('a', DateTime(2026, 1), [
        _ex('bench', [_set(60, 5)]),
      ]),
      _session('open', DateTime(2026, 3), [
        _ex('bench', [_set(90, 5)]),
      ], finished: false),
    ];
    final history = exerciseHistory(sessions, 'bench');
    expect(history.map((p) => p.bestWeightKg), [60, 70]);
  });

  test('lastPerformance returns the newest finished session', () {
    final sessions = [
      _session('old', DateTime(2026, 1), [
        _ex('bench', [_set(60, 5)]),
      ]),
      _session('new', DateTime(2026, 2), [
        _ex('bench', [_set(65, 5)]),
      ]),
    ];
    expect(lastPerformance(sessions, 'bench')!.sets.first.weightKg, 65);
    expect(
      lastPerformance(
        sessions,
        'bench',
        excludeSessionId: 'new',
      )!.sets.first.weightKg,
      60,
    );
    expect(lastPerformance(sessions, 'squat'), isNull);
  });

  test('detectRecords flags new bests but not a first performance', () {
    final before = [
      _session('a', DateTime(2026, 1), [
        _ex('bench', [_set(60, 8)]),
      ]),
    ];
    final first = _session('f', DateTime(2026, 2), [
      _ex('squat', [_set(100, 5)]),
    ]);
    expect(detectRecords(first, before), isEmpty);

    final better = _session('b', DateTime(2026, 2), [
      _ex('bench', [_set(62.5, 8)]),
    ]);
    final records = detectRecords(better, before)['bench']!;
    expect(records, containsAll([RecordKind.weight, RecordKind.oneRepMax]));
    expect(records, contains(RecordKind.volume));

    final worse = _session('w', DateTime(2026, 2), [
      _ex('bench', [_set(50, 8)]),
    ]);
    expect(detectRecords(worse, before), isEmpty);
  });

  test('setsPerMuscle tallies working sets', () {
    final s = _session('s', DateTime(2026), [
      _ex('bench', [_set(60, 5), _set(60, 5)]),
    ]);
    expect(setsPerMuscle([s]), {MuscleGroup.chest: 2});
  });

  test('session JSON round-trips', () {
    final s = _session('s', DateTime(2026, 5, 4, 10), [
      _ex('bench', [_set(60, 5), _set(40, 10, warmup: true, done: false)]),
    ]);
    final back = WorkoutSession.decode(s.encode());
    expect(back.id, 's');
    expect(back.isFinished, isTrue);
    expect(back.exercises.single.sets[1].warmup, isTrue);
    expect(back.exercises.single.sets[0].weightKg, 60);
  });

  test('weight conversion and formatting', () {
    expect(formatWeight(60), '60');
    expect(formatWeight(62.5), '62.5');
    expect(formatWeight(62.25), '62.25');
    expect(lbToKg(kgToLb(80)), closeTo(80, 1e-9));
  });
}
