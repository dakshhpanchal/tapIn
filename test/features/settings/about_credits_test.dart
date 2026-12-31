import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/features/settings/presentation/widgets/about_credits.dart';
import 'package:opennutritracker/generated/l10n.dart';

void main() {
  testWidgets('credits both projects and opens each link', (tester) async {
    final opened = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: S.localizationsDelegates,
        home: Scaffold(
          body: AboutCredits(onOpen: (url) => opened.add('$url')),
        ),
      ),
    );
    for (final text in ['OpenNutriTracker', 'Loop Habit', 'Source code']) {
      await tester.tap(find.textContaining(text));
    }
    expect(opened, [
      'https://github.com/simonoppowa/OpenNutriTracker',
      'https://github.com/iSoron/uhabits',
      'https://github.com/dakshhpanchal/tapIn',
    ]);
  });
}
