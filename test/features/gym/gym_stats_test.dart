import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/features/gym/presentation/gym_format.dart';
import 'package:opennutritracker/features/gym/presentation/gym_stats.dart';

void main() {
  test('counts read as one or many', () {
    expect(counted(1, 'exercise'), '1 exercise');
    expect(counted(0, 'set'), '0 sets');
  });

  testWidgets('the numbers stay on one line at 320 wide and large text', (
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
    final tops = [
      for (final t in ['3', '2.5', '12', '148'])
        tester.getTopLeft(find.text(t)).dx,
    ];
    expect(tops, [...tops]..sort());
    expect(tester.getTopLeft(find.text('148')).dy, lessThan(40));
  });
}
