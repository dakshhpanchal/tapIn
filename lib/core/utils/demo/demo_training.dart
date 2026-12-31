import 'dart:convert';

import 'package:opennutritracker/features/gym/domain/gym_transfer.dart';
import 'package:opennutritracker/features/habits/domain/habit.dart';

/// Two workouts and their last weeks, as the file the Gym tab imports, so the
/// demo goes through the same checks as a real one.
String demoWorkoutsJson(DateTime today, int daysOfHistory) {
  const plan = {
    'Push Day': [
      ('Bench Press', 'chest', 60.0, 3),
      ('Overhead Press', 'shoulders', 35.0, 3),
      ('Triceps Pushdown', 'triceps', 25.0, 2),
    ],
    'Pull Day': [
      ('Barbell Row', 'back', 55.0, 3),
      ('Lat Pulldown', 'back', 50.0, 3),
      ('Biceps Curl', 'biceps', 12.0, 2),
    ],
    'Leg Day': [
      ('Squat', 'quads', 80.0, 3),
      ('Romanian Deadlift', 'hamstrings', 70.0, 3),
      ('Calf Raise', 'calves', 60.0, 2),
    ],
  };
  List<Map<String, dynamic>> exercises(String workout, int week, bool done) => [
    for (final (name, muscle, weight, sets) in plan[workout]!)
      {
        'exercise': name,
        'muscle': muscle,
        'sets': [
          for (var set = 0; set < sets; set++)
            {
              // A little more every week.
              'weight': weight + 2.5 * week,
              'reps': done ? 10 - set : 0,
              if (done) 'rir': set == sets - 1 ? 1 : 2,
            },
        ],
      },
  ];

  final names = plan.keys.toList();
  final weeks = (daysOfHistory / 7).ceil().clamp(1, 8);
  final history = <Map<String, dynamic>>[];
  // Every other day, leaving today free to start one.
  for (var daysAgo = 1; daysAgo < weeks * 7; daysAgo += 2) {
    final name = names[(daysAgo ~/ 2) % names.length];
    final day = DateTime(today.year, today.month, today.day - daysAgo, 18, 5);
    history.add({
      'name': name,
      'date': day.toIso8601String(),
      'durationMinutes': 48 + daysAgo % 11,
      'exercises': exercises(name, weeks - 1 - daysAgo ~/ 7, true),
    });
  }
  return jsonEncode({
    'format': gymTransferFormat,
    'version': 1,
    'workouts': [
      for (final name in names)
        {'name': name, 'exercises': exercises(name, weeks - 1, false)},
    ],
    'history': history,
  });
}

/// Three habits with a few gaps, today still to do.
List<Habit> demoHabits(DateTime today, int daysOfHistory) {
  final now = dayOf(today);
  final days = daysOfHistory.clamp(1, 60);
  Habit habit(
    int position,
    String name,
    int color,
    bool Function(int daysAgo) done,
  ) => Habit(
    id: 'demo-$position',
    name: name,
    color: color,
    position: position,
    entries: {
      for (var ago = 1; ago < days; ago++)
        now - ago: HabitEntry(done(ago) ? EntryValue.yesManual : EntryValue.no),
    },
  );
  return [
    habit(0, 'Stretch for 10 Minutes', 8, (ago) => ago % 6 != 0),
    habit(1, 'Read Before Bed', 3, (ago) => ago % 4 != 3),
    habit(2, 'No Sugar in Tea', 12, (ago) => ago % 9 != 5),
  ];
}
