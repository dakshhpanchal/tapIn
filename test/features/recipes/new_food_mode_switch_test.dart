import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/utils/navigation_options.dart';
import 'package:opennutritracker/features/recipes/presentation/widgets/new_food_mode_switch.dart';
import 'package:opennutritracker/generated/l10n.dart';

void main() {
  testWidgets('New food is only over once the swapped screen closes', (
    tester,
  ) async {
    Object? result = 'waiting';
    Widget page(NewFoodMode mode) => Builder(
      builder: (context) => Scaffold(
        appBar: AppBar(bottom: NewFoodModeSwitch(current: mode)),
        body: TextButton(
          onPressed: () => Navigator.of(context).pop('saved ${mode.name}'),
          child: const Text('save'),
        ),
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [S.delegate],
        supportedLocales: S.supportedLocales,
        routes: {
          NavigationOptions.editMealRoute: (_) => page(NewFoodMode.nutrition),
          NavigationOptions.recipeBuilderRoute: (_) =>
              page(NewFoodMode.ingredients),
        },
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async =>
                result = await openNewFood(context, NewFoodMode.nutrition),
            child: const Text('new'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('new'));
    await tester.pumpAndSettle();
    final s = S.of(tester.element(find.byType(NewFoodModeSwitch)));
    await tester.tap(find.text(s.foodModeIngredientsLabel));
    await tester.pumpAndSettle();
    await tester.tap(find.text(s.foodModeNutritionLabel));
    await tester.pumpAndSettle();
    await tester.tap(find.text(s.foodModeIngredientsLabel));
    await tester.pumpAndSettle();
    expect(result, 'waiting');
    await tester.tap(find.text('save'));
    await tester.pumpAndSettle();
    expect(result, 'saved ingredients');
  });
}
