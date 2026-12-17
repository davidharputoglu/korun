import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'package:korun/features/files/data/services/file_operation_service.dart';

void main() {
  late Directory tempDirectory;
  late FileOperationService service;

  setUp(() async {
    tempDirectory = await Directory.systemTemp.createTemp('korun_ops_test_');
    service = FileOperationService();
  });

  tearDown(() async {
    if (await tempDirectory.exists()) {
      await tempDirectory.delete(recursive: true);
    }
  });

  test('copies files and nested folders and updates progress', () async {
    final source = Directory(p.join(tempDirectory.path, 'source'));
    await Directory(p.join(source.path, 'nested')).create(recursive: true);
    await File(p.join(source.path, 'a.txt')).writeAsString('alpha');
    await File(p.join(source.path, 'nested', 'b.txt')).writeAsString('beta');
    final destination = p.join(tempDirectory.path, 'destination');
    final progress = FileOperationProgress();

    final result = await service.copy(
      sources: [source.path],
      destinationDir: destination,
      progress: progress,
      resolveConflict: (_, __) async => ConflictChoice.skip,
    );

    expect(result.failed, 0);
    expect(result.cancelled, isFalse);
    expect(result.completed, 2);
    expect(progress.total, 2);
    expect(progress.completed, 2);
    expect(
      await File(p.join(destination, 'source', 'a.txt')).readAsString(),
      'alpha',
    );
    expect(
      await File(p.join(destination, 'source', 'nested', 'b.txt'))
          .readAsString(),
      'beta',
    );
  });

  test('moves a file and removes the source', () async {
    final source = File(p.join(tempDirectory.path, 'move.txt'));
    await source.writeAsString('moving');
    final destination = p.join(tempDirectory.path, 'moved');
    final progress = FileOperationProgress();

    final result = await service.move(
      sources: [source.path],
      destinationDir: destination,
      progress: progress,
      resolveConflict: (_, __) async => ConflictChoice.skip,
    );

    expect(result.completed, 1);
    expect(result.failed, 0);
    expect(await source.exists(), isFalse);
    expect(
      await File(p.join(destination, 'move.txt')).readAsString(),
      'moving',
    );
  });

  test('skips an existing destination', () async {
    final source = File(p.join(tempDirectory.path, 'same.txt'));
    await source.writeAsString('new');
    final destinationDir = Directory(p.join(tempDirectory.path, 'dest'));
    await destinationDir.create();
    final existing = File(p.join(destinationDir.path, 'same.txt'));
    await existing.writeAsString('old');
    final progress = FileOperationProgress();

    final result = await service.copy(
      sources: [source.path],
      destinationDir: destinationDir.path,
      progress: progress,
      resolveConflict: (_, __) async => ConflictChoice.skip,
    );

    expect(result.skipped, 1);
    expect(result.completed, 0);
    expect(await existing.readAsString(), 'old');
    expect(progress.completed, progress.total);
  });

  test('renames an existing destination with a numbered suffix', () async {
    final source = File(p.join(tempDirectory.path, 'same.txt'));
    await source.writeAsString('new');
    final destinationDir = Directory(p.join(tempDirectory.path, 'dest'));
    await destinationDir.create();
    final existing = File(p.join(destinationDir.path, 'same.txt'));
    await existing.writeAsString('old');
    final progress = FileOperationProgress();

    final result = await service.copy(
      sources: [source.path],
      destinationDir: destinationDir.path,
      progress: progress,
      resolveConflict: (_, __) async => ConflictChoice.rename,
    );

    expect(result.completed, 1);
    expect(await existing.readAsString(), 'old');
    expect(
      await File(p.join(destinationDir.path, 'same (1).txt')).readAsString(),
      'new',
    );
  });

  test('replaces an existing destination when requested', () async {
    final source = File(p.join(tempDirectory.path, 'same.txt'));
    await source.writeAsString('new');
    final destinationDir = Directory(p.join(tempDirectory.path, 'dest'));
    await destinationDir.create();
    final existing = File(p.join(destinationDir.path, 'same.txt'));
    await existing.writeAsString('old');
    final progress = FileOperationProgress();

    final result = await service.copy(
      sources: [source.path],
      destinationDir: destinationDir.path,
      progress: progress,
      resolveConflict: (_, __) async => ConflictChoice.replace,
    );

    expect(result.completed, 1);
    expect(await existing.readAsString(), 'new');
  });

  test('stops when the conflict resolver cancels', () async {
    final first = File(p.join(tempDirectory.path, 'first.txt'));
    final second = File(p.join(tempDirectory.path, 'second.txt'));
    await first.writeAsString('1');
    await second.writeAsString('2');
    final destinationDir = Directory(p.join(tempDirectory.path, 'dest'));
    await destinationDir.create();
    final existing = File(p.join(destinationDir.path, 'first.txt'));
    await existing.writeAsString('old');
    final progress = FileOperationProgress();

    final result = await service.copy(
      sources: [first.path, second.path],
      destinationDir: destinationDir.path,
      progress: progress,
      resolveConflict: (_, __) async => ConflictChoice.cancel,
    );

    expect(result.cancelled, isTrue);
    expect(progress.cancelled, isTrue);
    expect(await existing.readAsString(), 'old');
    expect(await File(p.join(destinationDir.path, 'second.txt')).exists(), isFalse);
  });

  test('pausing blocks until resumed', () async {
    final source = File(p.join(tempDirectory.path, 'slow.txt'));
    await source.writeAsString('x');
    final destinationDir = p.join(tempDirectory.path, 'dest');
    final progress = FileOperationProgress();

    final future = service.copy(
      sources: [source.path],
      destinationDir: destinationDir,
      progress: progress,
      resolveConflict: (_, __) async => ConflictChoice.skip,
    );
    progress.pause();
    await Future<void>.delayed(const Duration(milliseconds: 80));
    expect(
      await File(p.join(destinationDir, 'slow.txt')).exists(),
      isFalse,
    );
    progress.resume();
    final result = await future;
    expect(result.completed, 1);
    expect(await File(p.join(destinationDir, 'slow.txt')).exists(), isTrue);
  });
}
