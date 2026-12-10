import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/home/presentation/bloc/home_bloc.dart';
import 'package:opennutritracker/features/home/presentation/widgets/quick_steps_widget.dart';
import 'package:opennutritracker/generated/l10n.dart';

class _HomeBloc extends Fake implements HomeBloc {
  final saved = <int?>[];

  @override
  Future<void> setStepsToday(int? steps) async => saved.add(steps);
}

Future<void> _pump(WidgetTester tester, int? steps) => tester.pumpWidget(
  MaterialApp(
    localizationsDelegates: const [
      S.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    supportedLocales: S.supportedLocales,
    home: Scaffold(body: QuickStepsWidget(stepsToday: steps, stepGoal: 8000)),
  ),
);

void main() {
  late _HomeBloc home;
  setUp(() {
    home = _HomeBloc();
    locator.registerSingleton<HomeBloc>(home);
  });
  tearDown(() async => locator.reset());

  testWidgets('shows the day against the goal', (tester) async {
    await _pump(tester, 6240);
    expect(find.text('6,240 / 8,000 steps'), findsOneWidget);
  });

  testWidgets('typing sets the day, it does not add to it', (tester) async {
    await _pump(tester, 6240);
    await tester.tap(find.bySemanticsIdentifier('home-steps-chip'));
    await tester.pumpAndSettle();
    // The shown value is selected: typing replaces it.
    await tester.enterText(find.byType(TextField), '9100');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(home.saved, [9100]);
  });

  testWidgets('Clear empties the day; Cancel saves nothing', (tester) async {
    await _pump(tester, 6240);
    await tester.tap(find.bySemanticsIdentifier('home-steps-chip'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(home.saved, isEmpty);

    await tester.tap(find.bySemanticsIdentifier('home-steps-chip'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Clear'));
    await tester.pumpAndSettle();
    expect(home.saved, [null]);
  });
}
