import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:korun/features/preview/services/hex_editor_service.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory tempDirectory;

  setUp(() async {
    tempDirectory = await Directory.systemTemp.createTemp('korun_hex_test_');
  });

  tearDown(() async {
    await tempDirectory.delete(recursive: true);
  });

  test('reads and saves a modified block without touching other bytes',
      () async {
    final path = p.join(tempDirectory.path, 'data.bin');
    final original = List<int>.generate(5000, (index) => index & 0xFF);
    await File(path).writeAsBytes(original);

    expect(await HexEditorService.length(path), 5000);
    expect(await HexEditorService.isWritable(path), isTrue);

    final firstBlock =
        await HexEditorService.readBlock(path, 0, HexEditorService.blockSize);
    expect(firstBlock.length, HexEditorService.blockSize);
    expect(firstBlock.sublist(0, 4), [0, 1, 2, 3]);

    final secondOffset = HexEditorService.blockSize;
    final secondLength = 5000 - secondOffset;
    final secondBlock =
        await HexEditorService.readBlock(path, secondOffset, secondLength);
    expect(secondBlock.length, secondLength);

    final edited = Uint8List.fromList(firstBlock);
    edited[2] = 0xAB;
    edited[3] = 0xCD;
    await HexEditorService.saveBlocks(path, {0: edited});

    final saved = await File(path).readAsBytes();
    expect(saved.length, original.length);
    expect(saved.sublist(0, 5), [0, 1, 0xAB, 0xCD, 4]);
    expect(saved.sublist(4), original.sublist(4));
  });

  test('detects read-only files', () async {
    final path = p.join(tempDirectory.path, 'readonly.bin');
    await File(path).writeAsBytes([1, 2, 3]);
    if (Platform.isWindows) return;
    await Process.run('chmod', ['444', path]);

    expect(await HexEditorService.isWritable(path), isFalse);
  });
}
