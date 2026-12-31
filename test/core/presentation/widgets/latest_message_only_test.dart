import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/presentation/widgets/latest_message_only.dart';

void main() {
  testWidgets('a new message replaces the ones before it', (tester) async {
    var n = 0;
    await tester.pumpWidget(
      MaterialApp(
        builder: (_, child) => LatestMessageOnly(child: child!),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => ScaffoldMessenger.of(
                context,
              ).showSnackBar(SnackBar(content: Text('message ${++n}'))),
              child: const Text('tap'),
            ),
          ),
        ),
      ),
    );
    for (var i = 0; i < 5; i++) {
      await tester.tap(find.text('tap'));
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pumpAndSettle();
    expect(find.text('message 5'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing, reason: 'nothing is queued');
  });
}
