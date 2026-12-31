import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/presentation/widgets/value_ruler.dart';

void main() {
  double? picked;

  Future<void> pump(WidgetTester tester, double initial, {double min = 1}) =>
      tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 300,
                child: ValueRuler(
                  min: min,
                  max: 95,
                  step: 0.1,
                  initial: initial,
                  unit: 'kg',
                  onChanged: (v) => picked = v,
                ),
              ),
            ),
          ),
        ),
      );

  setUp(() => picked = null);

  testWidgets('starts on the given value, not on the middle of the range', (
    tester,
  ) async {
    await pump(tester, 45);
    expect(find.text('45 kg'), findsOneWidget);
    expect(find.text('45'), findsOneWidget, reason: 'its numbered tick');
    expect(picked, isNull);
  });

  testWidgets('dragging moves by whole steps and reports the value shown', (
    tester,
  ) async {
    await pump(tester, 45);
    await tester.drag(find.byType(ListWheelScrollView), const Offset(-100, 0));
    await tester.pumpAndSettle();
    expect(picked, isNotNull);
    expect(picked, greaterThan(45));
    final shown = picked!.toStringAsFixed(1).replaceFirst(RegExp(r'\.0$'), '');
    expect(find.text('$shown kg'), findsOneWidget);
  });

  testWidgets('stops at the ends', (tester) async {
    await pump(tester, 2);
    await tester.drag(find.byType(ListWheelScrollView), const Offset(2000, 0));
    await tester.pumpAndSettle();
    expect(picked, 1);
    expect(find.text('1 kg'), findsOneWidget);
  });
}
