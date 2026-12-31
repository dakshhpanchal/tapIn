import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/features/profile/presentation/widgets/set_height_dialog.dart';
import 'package:opennutritracker/generated/l10n.dart';

/// The ruler has no width of its own, which a scrolling dialog asks for: it
/// must open, and on the current value, at every size.
void main() {
  for (final (width, scale) in [
    (320.0, 1.3),
    (360.0, 1.0),
    (411.0, 1.0),
    (411.0, 2.0),
    (800.0, 1.0),
  ]) {
    testWidgets('height ruler at $width wide, text x$scale', (tester) async {
      tester.view.physicalSize = Size(width, 800);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      double? picked;
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: const [
            S.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async => picked = await showDialog<double>(
                context: context,
                builder: (_) => const SetHeightDialog(
                  userHeightCm: 175,
                  usesImperialUnits: false,
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final wheel = tester.widget<ListWheelScrollView>(
        find.byType(ListWheelScrollView),
      );
      final controller = wheel.controller! as FixedExtentScrollController;
      expect(controller.selectedItem, 200, reason: 'the middle, 175 cm');
      await tester.tap(find.byType(FilledButton));
      await tester.pumpAndSettle();
      expect(picked, 175);
    });
  }
}
