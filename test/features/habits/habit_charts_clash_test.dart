import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/styles/app_palette.dart';
import 'package:opennutritracker/core/styles/app_theme.dart';
import 'package:opennutritracker/features/habits/domain/habit.dart';
import 'package:opennutritracker/features/habits/domain/habit_summary.dart';
import 'package:opennutritracker/features/habits/presentation/habit_charts.dart';

import '../../helpers/text_clashes.dart';

/// Set AUDIT_SHOTS to a folder to get a picture of every chart.
final _shots = Platform.environment['AUDIT_SHOTS'];

void main() {
  setUpAll(() async {
    final loader = FontLoader('Nunito')
      ..addFont(
        Future.value(
          ByteData.sublistView(File('fonts/Nunito.ttf').readAsBytesSync()),
        ),
      );
    await loader.load();
  });

  // The turn of a year and the middle of one.
  final days = {
    'newyear': dayOf(DateTime(2026, 12, 31)),
    'jan': dayOf(DateTime(2027, 1, 4)),
    'mar': dayOf(DateTime(2027, 3, 2)),
    'aug': dayOf(DateTime(2026, 8, 19)),
  };
  Habit make(String kind, Day today) {
    final numeric = kind != 'yesno';
    final each = switch (kind) {
      'steps' => 12345,
      'huge' => 987654,
      'pages' => 14,
      'litres' => 2.75,
      _ => 0,
    };
    return Habit(
      id: 'h',
      name: 'H',
      type: numeric ? HabitType.numerical : HabitType.yesNo,
      targetValue: numeric ? each.toDouble() : 0,
      entries: {
        for (var i = 0; i < 900; i++)
          if (i % 11 != 3)
            today - i: HabitEntry(
              numeric ? (each * 1000 * (0.5 + (i * 7 % 10) / 10)).round() : 2,
            ),
      },
    );
  }

  // A card on the smallest phone, a usual one and a tablet.
  for (final width in [260.0, 332.0, 720.0]) {
    for (final scale in [1.0, 1.3, 2.0]) {
      testWidgets('no label over another, $width wide, text x$scale', (
        tester,
      ) async {
        tester.view.devicePixelRatio = 2;
        tester.view.physicalSize = Size(width * 2, 2400);
        addTearDown(tester.view.reset);
        final bad = <String>{};
        for (final MapEntry(key: season, value: today) in days.entries) {
          for (final kind in ['yesno', 'pages', 'litres', 'steps', 'huge']) {
            final h = make(kind, today);
            final numeric = kind != 'yesno';
            final charts = <String, Widget>{
              for (final b in Bucket.values)
                'score-${b.name}': ScoreChart(
                  values: scoresBy(h, b, today, 1),
                  bucket: b,
                  color: Colors.orange,
                ),
              for (final b in Bucket.values)
                if (numeric || b != Bucket.day)
                  'history-${b.name}': BarChart(
                    values: totalsBy(h, b, today, 1),
                    bucket: b,
                    color: Colors.orange,
                  ),
              'calendar': HabitCalendar(
                habit: h,
                today: today,
                firstWeekday: 1,
              ),
              'calendar-edit': HabitCalendar(
                habit: h,
                today: today,
                firstWeekday: 1,
                height: 350,
                padding: 10,
              ),
              'streaks': StreakChart(
                streaks: h.stats(today).best(10),
                color: Colors.orange,
              ),
              'frequency': FrequencyChart(
                frequency: weekdayFrequency(h),
                numerical: numeric,
                today: today,
                firstWeekday: 1,
                color: Colors.orange,
              ),
              if (numeric)
                'target': TargetChart(
                  rows: targetsOf(h, today, 1),
                  color: Colors.orange,
                ),
            };
            for (final MapEntry(key: name, value: chart) in charts.entries) {
              await tester.pumpWidget(
                MaterialApp(
                  theme: buildAppTheme(AppPalette.light),
                  home: MediaQuery(
                    data: MediaQueryData(textScaler: TextScaler.linear(scale)),
                    child: Scaffold(
                      body: Align(
                        alignment: Alignment.topCenter,
                        child: RepaintBoundary(
                          key: const Key('chart'),
                          child: KeyedSubtree(key: UniqueKey(), child: chart),
                        ),
                      ),
                    ),
                  ),
                ),
              );
              // Now and dragged a way back.
              for (final back in ['', '-back']) {
                if (back.isNotEmpty) {
                  if (chart is StreakChart || chart is TargetChart) break;
                  await tester.drag(
                    find.byKey(const Key('chart')),
                    const Offset(130, 0),
                  );
                  await tester.pumpAndSettle();
                }
                final box = tester.renderObject<RenderRepaintBoundary>(
                  find.byKey(const Key('chart')),
                );
                final texts = paintedTexts(box);
                final clashes = textClashes(texts, slack: -2);
                final cut = texts.where((t) => t.shown < 0.98).toList();
                if (cut.isNotEmpty) bad.add('$name $kind $season$back cut: $cut');
                if (clashes.isNotEmpty) {
                  bad.add('$name $kind $season$back: ${clashes.length}, ${clashes.first}');
                }
                final shots = _shots;
                if (shots != null &&
                    (season == 'jan' ||
                        clashes.isNotEmpty ||
                        cut.isNotEmpty)) {
                  await tester.runAsync(() async {
                    final image = await box.toImage(pixelRatio: 2);
                    final png = await image.toByteData(
                      format: ui.ImageByteFormat.png,
                    );
                    File(
                      '$shots/${width.round()}-$scale-$name-$kind-$season$back.png',
                    ).writeAsBytesSync(png!.buffer.asUint8List());
                    image.dispose();
                  });
                }
              }
            }
          }
        }
        expect(bad, isEmpty, reason: bad.join('\n'));
      });
    }
  }
}
