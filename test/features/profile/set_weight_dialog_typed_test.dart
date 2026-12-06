import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/domain/entity/body_weight_unit_entity.dart';
import 'package:opennutritracker/features/profile/presentation/widgets/set_weight_dialog.dart';
import 'package:opennutritracker/generated/l10n.dart';

void main() {
  Future<Object?> enter(
    WidgetTester tester,
    BodyWeightUnit unit,
    String text,
  ) async {
    Object? result = 'none';
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [S.delegate],
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => result = await showDialog<Object?>(
              context: context,
              builder: (_) => SetWeightDialog(initialKg: 72.4, unit: unit),
            ),
            child: const Text('go'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, text);
    await tester.pump();
    await tester.tap(find.bySemanticsIdentifier('set-weight-dialog-ok'));
    await tester.pumpAndSettle();
    return result;
  }

  testWidgets('two decimals in kg are kept', (tester) async {
    expect(await enter(tester, BodyWeightUnit.kg, '72.45'), 72.45);
  });

  testWidgets('a comma works too, and lb comes back as typed', (tester) async {
    final kg = await enter(tester, BodyWeightUnit.lb, '160,37') as double;
    expect(double.parse((kg * 2.20462).toStringAsFixed(2)), 160.37);
  });

  testWidgets('a third decimal is refused, keeping what was there', (
    tester,
  ) async {
    expect(await enter(tester, BodyWeightUnit.kg, '72.456'), 72.4);
  });

  testWidgets('the weight shown is selected, so typing replaces it', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [S.delegate],
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showDialog<Object?>(
              context: context,
              builder: (_) =>
                  SetWeightDialog(initialKg: 72.4, unit: BodyWeightUnit.kg),
            ),
            child: const Text('go'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    final field = tester.widget<TextField>(find.byType(TextField).first);
    expect(
      field.controller!.selection.textInside(field.controller!.text),
      '72.4',
    );
  });
}
