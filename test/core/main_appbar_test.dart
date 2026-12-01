import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/presentation/widgets/main_appbar.dart';
import 'package:opennutritracker/core/utils/navigation_options.dart';
import 'package:opennutritracker/generated/l10n.dart';

void main() {
  for (final scale in [1.0, 2.0]) {
    testWidgets('You, then apart from it the page icon and title ($scale x)', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: const [S.delegate],
          supportedLocales: S.supportedLocales,
          routes: {
            NavigationOptions.profileRoute: (_) =>
                const Scaffold(body: Text('you-screen')),
          },
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: const Scaffold(
            appBar: MainAppbar(title: 'Trends', icon: Icon(Icons.insights)),
          ),
        ),
      );
      final you = tester.getRect(find.byIcon(Icons.person_rounded));
      final icon = tester.getRect(find.byIcon(Icons.insights));
      final title = tester.getRect(find.text('Trends'));
      expect(you.right, lessThan(icon.left));
      expect(icon.right, lessThan(title.left));
      // The group is close together, and You stands clear of it.
      expect(title.left - icon.right, lessThanOrEqualTo(8));
      expect(icon.left - you.right, greaterThan(20));
      expect(you.width, greaterThan(icon.width));
      expect(tester.takeException(), isNull);

      await tester.tap(find.byIcon(Icons.person_rounded));
      await tester.pumpAndSettle();
      expect(find.text('you-screen'), findsOneWidget);
    });
  }
}
