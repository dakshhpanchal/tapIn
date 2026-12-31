import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:opennutritracker/core/utils/hive_zero_tail.dart';

void main() {
  late Directory dir;
  final cipher = HiveAesCipher(List<int>.generate(32, (i) => i));

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('zero_tail');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  Future<Box<String>> open(HiveCipher c) =>
      Hive.openBox<String>('box', encryptionCipher: c, crashRecovery: false);

  Future<File> filled() async {
    final box = await open(cipher);
    for (var i = 0; i < 20; i++) {
      await box.put('k$i', 'value $i');
    }
    await box.close();
    return File('${dir.path}/box.hive');
  }

  test('a power cut that leaves empty bytes loses no saved record', () async {
    final file = await filled();
    await file.writeAsBytes(Uint8List(461), mode: FileMode.append, flush: true);
    await expectLater(open(cipher), throwsA(isA<HiveError>()));

    expect(await dropZeroTail(file), isTrue);
    final box = await open(cipher);
    expect(box.length, 20);
    expect(box.get('k19'), 'value 19');
    await box.put('k20', 'new');
    await box.close();
    expect((await open(cipher)).get('k20'), 'new');
  });

  test('a healthy file, a damaged one and a missing one stay as they are',
      () async {
    final file = await filled();
    expect(await dropZeroTail(file), isFalse);

    await file.writeAsBytes([9, 0, 0, 0, 7, 0], mode: FileMode.append);
    final before = await file.readAsBytes();
    expect(await dropZeroTail(file), isFalse);
    expect(await file.readAsBytes(), before);

    expect(await dropZeroTail(File('${dir.path}/none.hive')), isFalse);
  });

  test('the wrong key still fails after the empty bytes are gone', () async {
    final file = await filled();
    await file.writeAsBytes(Uint8List(50), mode: FileMode.append);
    expect(await dropZeroTail(file), isTrue);
    final size = await file.length();
    await expectLater(
      open(HiveAesCipher(List<int>.filled(32, 3))),
      throwsA(isA<HiveError>()),
    );
    expect(await file.length(), size);
  });
}
