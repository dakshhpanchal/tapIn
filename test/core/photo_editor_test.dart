import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/presentation/widgets/photo_editor.dart';
import 'package:opennutritracker/generated/l10n.dart';

/// Left half red, right half blue.
Future<ui.Image> _photo(int w, int h) {
  final recorder = ui.PictureRecorder();
  Canvas(recorder)
    ..drawRect(
      Rect.fromLTWH(0, 0, w / 2, h.toDouble()),
      Paint()..color = const Color(0xFFFF0000),
    )
    ..drawRect(
      Rect.fromLTWH(w / 2, 0, w / 2, h.toDouble()),
      Paint()..color = const Color(0xFF0000FF),
    );
  return recorder.endRecording().toImage(w, h);
}

Future<String> _at(ui.Image image, double x, double y) async {
  final data = (await image.toByteData())!;
  final px = (x * (image.width - 1)).round();
  final py = (y * (image.height - 1)).round();
  final i = (py * image.width + px) * 4;
  final (r, g, b) = (
    data.getUint8(i),
    data.getUint8(i + 1),
    data.getUint8(i + 2),
  );
  if (r > 200 && g > 200 && b > 200) return 'white';
  return r > b ? 'red' : 'blue';
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const frame = Size(300, 300);

  testWidgets('what is in the frame is what is saved', (tester) async {
    await tester.runAsync(() async {
      final photo = await _photo(400, 200);
      Future<ui.Image> render({
        double scale = 1.5, // fills the frame
        Offset offset = Offset.zero,
        int turns = 0,
      }) => renderFrame(
        photo,
        frame: frame,
        scale: scale,
        offset: offset,
        quarterTurns: turns,
      );

      final filled = await render();
      expect(filled.width, filled.height);
      expect(await _at(filled, 0.1, 0.5), 'red');
      expect(await _at(filled, 0.9, 0.5), 'blue');

      // Moved right: only the left half is in the frame.
      final moved = await render(offset: const Offset(150, 0));
      expect(await _at(moved, 0.9, 0.5), 'red');

      // Zoomed out: all of it, with a border.
      final whole = await render(scale: 0.75);
      expect(await _at(whole, 0.5, 0.02), 'white');
      expect(await _at(whole, 0.02, 0.5), 'red');
      expect(await _at(whole, 0.98, 0.5), 'blue');

      // Turned clockwise, the left side is at the top.
      final turned = await render(turns: 1);
      expect(await _at(turned, 0.5, 0.1), 'red');
      expect(await _at(turned, 0.5, 0.9), 'blue');

      // Never blown up past what the photo has, nor past the limit.
      expect((await render(scale: 3)).width, lessThanOrEqualTo(300));
      expect(filled.width, 200);
    });
  });

  testWidgets('zoom, shape, turn and save', (tester) async {
    final dir = Directory.systemTemp.createTempSync();
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/p.png');
    await tester.runAsync(() async {
      final png = await (await _photo(
        400,
        200,
      )).toByteData(format: ui.ImageByteFormat.png);
      file.writeAsBytesSync(png!.buffer.asUint8List());
    });
    String? result;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [S.delegate],
        supportedLocales: S.supportedLocales,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async =>
                result = await reframePhoto(context, file.path),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.byType(Slider), findsOneWidget);
    await tester.drag(find.byType(Slider), const Offset(60, 0));
    await tester.pump();
    for (final shape in ['4:3', 'Original', 'Square']) {
      await tester.tap(find.text(shape));
      await tester.pump();
    }
    await tester.tap(find.byIcon(Icons.rotate_right_rounded));
    await tester.pump();
    await tester.tap(find.byIcon(Icons.restart_alt_rounded));
    await tester.pump();
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Save'));
    for (var i = 0; i < 20 && result == null; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(result, isNotNull);
    expect(File(result!).existsSync(), isTrue);
    expect(file.existsSync(), isTrue, reason: 'the original is kept');
    File(result!).deleteSync();
  });
}
