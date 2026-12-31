import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/styles/app_palette.dart';
import 'package:opennutritracker/core/styles/app_theme.dart';
import 'package:opennutritracker/features/gym/presentation/exercise_progress_chart.dart';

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

  List<ProgressPoint> series(int n, double Function(int) kg, int Function(int) reps) => [
    for (var i = 0; i < n; i++)
      ProgressPoint(
        date: DateTime(2026, 12, 31).subtract(Duration(days: 4 * (n - i))),
        weight: kg(i),
        reps: reps(i),
        rir: i.isEven ? i % 5 : null,
        sessionId: '$i',
      ),
  ];
  final data = {
    'one': series(1, (_) => 60, (_) => 8),
    'two': series(2, (i) => 60.0 + i, (i) => 8 + i),
    'steady': series(12, (_) => 60, (_) => 8),
    'rising': series(12, (i) => 100 + i * 2.5, (i) => 6 + i % 5),
    'steps': series(12, (i) => 100 + (i ~/ 3) * 2.5, (i) => 6 + i % 5),
    'heavy': series(30, (i) => 1102.3 + i * 11.1, (i) => 1 + i % 30),
    'bodyweight': series(40, (_) => 0, (i) => 95 + i),
  };

  for (final width in [260.0, 332.0, 720.0]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('no label over another, $width wide, text x$scale', (
        tester,
      ) async {
        tester.view.devicePixelRatio = 2;
        tester.view.physicalSize = Size(width * 2, 2400);
        addTearDown(tester.view.reset);
        final bad = <String>[];
        for (final style in ProgressStyle.values) {
          for (final MapEntry(key: name, value: points) in data.entries) {
            for (final unit in ['kg', 'plates']) {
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
                          child: ColoredBox(
                            color: Colors.white,
                            child: ExerciseProgressChart(
                              key: UniqueKey(),
                              points: points,
                              unit: unit,
                              initialStyle: style,
                              onView: (_) {},
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              );
              expect(tester.takeException(), isNull);
              final box = tester.renderObject<RenderRepaintBoundary>(
                find.byKey(const Key('chart')),
              );
              final texts = paintedTexts(box);
              final id = '${style.name} $name $unit';
              final clashes = textClashes(texts, slack: -1);
              if (clashes.isNotEmpty) bad.add('$id: ${clashes.first}');
              final out = texts
                  .where((t) => t.box.left < 0 || t.box.right > width)
                  .toList();
              if (out.isNotEmpty) bad.add('$id outside: $out');
              final shots = _shots;
              if (shots != null) {
                await tester.runAsync(() async {
                  final image = await box.toImage(pixelRatio: 2);
                  final png = await image.toByteData(
                    format: ui.ImageByteFormat.png,
                  );
                  File(
                    '$shots/${width.round()}-$scale-${id.replaceAll(' ', '-')}.png',
                  ).writeAsBytesSync(png!.buffer.asUint8List());
                  image.dispose();
                });
              }
            }
          }
        }
        expect(bad, isEmpty, reason: bad.join('\n'));
      });
    }
  }
}
