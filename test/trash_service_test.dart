import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:korun/features/files/data/services/trash_service.dart';
import 'package:path/path.dart' as p;

void main() {
  test('moves, lists, restores and empties trash', () async {
    final root = await Directory.systemTemp.createTemp('korun-trash-test-');
    addTearDown(() => root.delete(recursive: true));
    final trash = TrashService(trashDir: Directory(p.join(root.path, 'Trash')));
    final file = File(p.join(root.path, 'note.txt'));
    await file.writeAsString('hello');
    final folder = Directory(p.join(root.path, 'folder'));
    await folder.create();
    await File(p.join(folder.path, 'inner.txt')).writeAsString('inner');

    final firstId = await trash.moveToTrash(file.path);
    final secondId = await trash.moveToTrash(folder.path);
    expect(firstId, 'note.txt');
    expect(secondId, 'folder');
    expect(await file.exists(), isFalse);
    expect(await folder.exists(), isFalse);

    final entries = await trash.list();
    expect(entries.length, 2);
    final note = entries.firstWhere((entry) => entry.name == 'note.txt');
    expect(note.originalPath, file.path);
    expect(note.isDir, isFalse);

    final restoredPath = await trash.restore(note);
    expect(restoredPath, file.path);
    expect(await file.readAsString(), 'hello');
    expect((await trash.list()).length, 1);

    await trash.empty();
    expect(await trash.list(), isEmpty);
    expect(await folder.exists(), isFalse);
  });
}
