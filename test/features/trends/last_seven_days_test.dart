import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/features/trends/presentation/trends_calc.dart';

void main() {
  final today = DateTime(2026, 12, 7);

  test('the weights of today and the six days before', () {
    final w = lastSevenDaysWeight([
      (date: DateTime(2026, 11, 30), kg: 70.0), // eight days back: left out
      (date: DateTime(2026, 12, 1), kg: 59.0),
      (date: DateTime(2026, 12, 4), kg: 58.5),
      (date: DateTime(2026, 12, 7, 8, 30), kg: 58.25), // this morning
    ], today)!;
    expect(w.count, 3);
    expect(w.averageKg, closeTo((59 + 58.5 + 58.25) / 3, 1e-9));
  });

  test('none weighed, nothing to show', () {
    expect(
      lastSevenDaysWeight([(date: DateTime(2026, 11, 1), kg: 60.0)], today),
      isNull,
    );
  });
}
