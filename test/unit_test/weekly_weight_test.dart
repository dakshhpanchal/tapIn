import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/domain/entity/weight_log_entity.dart';
import 'package:opennutritracker/features/trends/presentation/weekly_weight.dart';

WeightLogEntity w(int month, int day, double kg) =>
    WeightLogEntity(date: DateTime(2026, month, day), weightKg: kg);

void main() {
  // 4 December 2026 is a Friday; that week starts Monday 30 November.
  final friday = DateTime(2026, 12, 4);

  test('the average of what was logged, skipped days left out', () {
    final weeks = weeklyWeights([
      w(11, 30, 71.0),
      w(12, 1, 70.0),
      // 2 and 3 December skipped
      w(12, 4, 68.45),
    ], friday);
    expect(weeks.first.start, DateTime(2026, 11, 30));
    expect(weeks.first.loggedDays, 3);
    expect(weeks.first.averageKg, closeTo((71 + 70 + 68.45) / 3, 1e-9));
  });

  test('weeks split on Monday, newest first, empty weeks not listed', () {
    final weeks = weeklyWeights([
      w(11, 22, 72.0), // Sunday
      w(11, 23, 71.0), // Monday
      w(11, 29, 70.0), // Sunday
      w(11, 10, 73.0),
    ], friday);
    expect(weeks.map((x) => x.start), [
      DateTime(2026, 11, 23),
      DateTime(2026, 11, 16),
      DateTime(2026, 11, 9),
    ]);
    expect(weeks.first.averageKg, closeTo(70.5, 1e-9));
    expect(weeks[1].averageKg, 72.0);
  });

  test('nothing after today, nothing logged nothing shown', () {
    expect(weeklyWeights([w(12, 9, 99)], friday), isEmpty);
    expect(weeklyWeights(const [], friday), isEmpty);
  });
}
