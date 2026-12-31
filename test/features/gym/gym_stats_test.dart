import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/features/gym/presentation/gym_format.dart';
import 'package:opennutritracker/features/gym/presentation/gym_stats.dart';

void main() {
  test('counts read as one or many', () {
    expect(counted(1, 'exercise'), '1 exercise');
    expect(counted(0, 'set'), '0 sets');
  });

  testWidgets('the numbers stand two in a row at 320 wide and large text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(1.6)),
          child: Scaffold(
            body: GymStats([
              ('This Week', '3'),
              ('Per Week', '2.5'),
              ('Week Streak', '12'),
              ('Workouts', '148'),
            ]),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    Offset at(String t) => tester.getTopLeft(find.text(t));
    // Equal columns, level rows, the second row clear of the first.
    expect(at('3').dy, at('2.5').dy);
    expect(at('12').dy, at('148').dy);
    expect(at('3').dx, at('12').dx);
    expect(at('2.5').dx, at('148').dx);
    expect(at('3').dx, lessThan(at('2.5').dx));
    expect(
      at('12').dy,
      greaterThan(tester.getBottomLeft(find.text('This Week')).dy),
    );
    // Each number on a single line.
    expect(
      tester.getSize(find.text('148')).height,
      tester.getSize(find.text('3')).height,
    );
  });
}
