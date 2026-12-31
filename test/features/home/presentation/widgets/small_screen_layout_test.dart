import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/domain/entity/body_weight_unit_entity.dart';
import 'package:opennutritracker/core/domain/entity/tracked_day_entity.dart';
import 'package:opennutritracker/core/presentation/widgets/macro_nutriments_widget.dart';
import 'package:opennutritracker/core/styles/app_palette.dart';
import 'package:opennutritracker/core/styles/app_theme.dart';
import 'package:opennutritracker/core/utils/energy_unit_provider.dart';
import 'package:opennutritracker/features/home/presentation/widgets/dashboard_widget.dart';
import 'package:opennutritracker/features/home/presentation/widgets/quick_weight_widget.dart';
import 'package:opennutritracker/generated/l10n.dart';
import 'package:percent_indicator/circular_percent_indicator.dart';
import 'package:provider/provider.dart';

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  required double width,
  required double textScale,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 900);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ChangeNotifierProvider(
      create: (_) => EnergyUnitProvider(usesKilojoules: false),
      child: MaterialApp(
        theme: buildAppTheme(AppPalette.baseLight),
        localizationsDelegates: const [
          S.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: S.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Scaffold(body: SingleChildScrollView(child: child)),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  // The real font: the test one is twice as wide.
  setUpAll(() async {
    final bytes = File('fonts/Nunito.ttf').readAsBytesSync();
    await (FontLoader(
      'Nunito',
    )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
  });

  for (final (width, scale) in [
    (320.0, 1.0),
    (360.0, 1.0),
    (393.0, 1.0),
    (320.0, 1.3),
    (393.0, 1.3),
    (393.0, 1.5),
    (412.0, 1.0),
  ]) {
    testWidgets('the weight stays clear of the ring at $width wide, text '
        'x$scale', (tester) async {
      await _pump(
        tester,
        const DashboardWidget(
          totalKcalSupplied: 1019,
          totalKcalBurned: 0,
          totalKcalDaily: 2234,
          totalKcalLeft: 1215,
          totalCarbsIntake: 152,
          totalFatsIntake: 30,
          totalProteinsIntake: 60,
          totalCarbsGoal: 336,
          totalFatsGoal: 69,
          totalProteinsGoal: 93,
          topRight: DashboardWeightStat(
            weightKg: 101.5,
            bodyWeightUnit: BodyWeightUnit.kg,
          ),
        ),
        width: width,
        textScale: scale,
      );
      expect(tester.takeException(), isNull);
      final ring = tester.getRect(find.byType(CircularPercentIndicator));
      final text = tester.getRect(find.textContaining('101.5'));
      // The nearest point of the text to the middle of the ring.
      final near = Offset(
        ring.center.dx.clamp(text.left, text.right),
        ring.center.dy.clamp(text.top, text.bottom),
      );
      final distance = (near - ring.center).distance;
      expect(distance, greaterThan(math.min(ring.width, ring.height) / 2 + 2));
    });
  }

  testWidgets('macro numbers are never cut off', (tester) async {
    await _pump(
      tester,
      const MacroNutrientsView(
        totalCarbsIntake: 152,
        totalFatsIntake: 130,
        totalProteinsIntake: 160,
        totalCarbsGoal: 336,
        totalFatsGoal: 169,
        totalProteinsGoal: 193,
      ),
      width: 320,
      textScale: 1.5,
    );
    expect(tester.takeException(), isNull);
    expect(find.text('152/336 g'), findsOneWidget);
    expect(
      tester
          .widgetList<Text>(find.textContaining(' g'))
          .every((t) => t.overflow != TextOverflow.ellipsis),
      isTrue,
    );
  });

  testWidgets('under goal is only bad once the day is over', (tester) async {
    late BuildContext context;
    await _pump(
      tester,
      Builder(
        builder: (c) {
          context = c;
          return const SizedBox();
        },
      ),
      width: 393,
      textScale: 1,
    );
    final error = Theme.of(context).colorScheme.error;
    TrackedDayEntity day(double kcal) => TrackedDayEntity(
      day: DateTime(2026, 12, 31),
      calorieGoal: 2234,
      caloriesTracked: kcal,
    );
    expect(day(1019).getCalendarDayRatingColor(context), error);
    expect(
      day(1019).getCalendarDayRatingColor(context, inProgress: true),
      isNot(error),
    );
    // Well over is over, at any time of day.
    expect(
      day(3000).getCalendarDayRatingColor(context, inProgress: true),
      error,
    );
  });
}
