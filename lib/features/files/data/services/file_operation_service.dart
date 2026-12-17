import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

enum ConflictChoice { replace, skip, rename, cancel }

class FileOperationProgress extends ChangeNotifier {
  int _total = 0;
  int _completed = 0;
  String? _currentName;
  bool _paused = false;
  bool _cancelled = false;
  String? _error;

  int get total => _total;
  int get completed => _completed;
  String? get currentName => _currentName;
  bool get paused => _paused;
  bool get cancelled => _cancelled;
  String? get error => _error;

  void reset(int total) {
    _total = total < 0 ? 0 : total;
    _completed = 0;
    _currentName = null;
    _paused = false;
    _cancelled = false;
    _error = null;
    notifyListeners();
  }

  void setTotal(int total) {
    _total = total < 0 ? 0 : total;
    if (_completed > _total) _completed = _total;
    notifyListeners();
  }

  void setCurrent(String? name) {
    if (_currentName == name) return;
    _currentName = name;
    notifyListeners();
  }

  void advance([int amount = 1]) {
    if (amount <= 0) return;
    final limit = _total == 0 ? amount : _total;
    _completed = (_completed + amount).clamp(0, limit).toInt();
    notifyListeners();
  }

  void setError(String? error) {
    _error = error;
    notifyListeners();
  }

  void pause() {
    if (_paused || _cancelled) return;
    _paused = true;
    notifyListeners();
  }

  void resume() {
    if (!_paused) return;
    _paused = false;
    notifyListeners();
  }

  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    _paused = false;
    notifyListeners();
  }

  Future<void> waitIfPaused() async {
    while (_paused && !_cancelled) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
  }
}

class FileOperationResult {
  FileOperationResult({
    this.completed = 0,
    this.skipped = 0,
    this.failed = 0,
    this.cancelled = false,
    List<String>? failures,
  }) : failures = failures ?? <String>[];

  int completed;
  int skipped;
  int failed;
  bool cancelled;
  final List<String> failures;
}

typedef ConflictResolver = Future<ConflictChoice> Function(
  String sourcePath,
  String destinationPath,
);

class FileOperationService {
  Future<FileOperationResult> copy({
    required List<String> sources,
    required String destinationDir,
    required FileOperationProgress progress,
    required ConflictResolver resolveConflict,
  }) {
    return _run(
      sources: sources,
      destinationDir: destinationDir,
      progress: progress,
      resolveConflict: resolveConflict,
      move: false,
    );
  }

  Future<FileOperationResult> move({
    required List<String> sources,
    required String destinationDir,
    required FileOperationProgress progress,
    required ConflictResolver resolveConflict,
  }) {
    return _run(
      sources: sources,
      destinationDir: destinationDir,
      progress: progress,
      resolveConflict: resolveConflict,
      move: true,
    );
  }

  Future<FileOperationResult> _run({
    required List<String> sources,
    required String destinationDir,
    required FileOperationProgress progress,
    required ConflictResolver resolveConflict,
    required bool move,
  }) async {
    final result = FileOperationResult();
    progress.reset(0);
    progress.setError(null);

    if (sources.isEmpty) return result;

    final destRoot = p.normalize(destinationDir);
    try {
      await Directory(destRoot).create(recursive: true);
    } catch (error) {
      result.failed++;
      result.failures.add('$destinationDir: $error');
      progress.setError('$error');
      return result;
    }

    var total = 0;
    for (final source in sources) {
      total += await _countSource(source);
    }
    progress.setTotal(total);

    final state = _RunState(
      service: this,
      progress: progress,
      resolveConflict: resolveConflict,
      result: result,
      move: move,
    );

    for (final source in sources) {
      if (_shouldStop(progress)) break;
      await progress.waitIfPaused();
      if (_shouldStop(progress)) break;
      final normalizedSource = p.normalize(source);
      final type = await _typeOf(normalizedSource);
      if (type == _EntryType.missing) {
        result.failed++;
        result.failures.add('$source: not found');
        continue;
      }
      final destination = p.join(destRoot, p.basename(normalizedSource));
      if (type == _EntryType.directory &&
          (p.equals(normalizedSource, destRoot) ||
              p.isWithin(normalizedSource, destRoot))) {
        result.failed++;
        result.failures.add('$source: cannot copy a folder into itself');
        continue;
      }
      await state.process(normalizedSource, destination);
    }

    result.cancelled = progress.cancelled;
    if (progress.cancelled) {
      progress.setCurrent(null);
    }
    progress.advance(0);
    return result;
  }

  bool _shouldStop(FileOperationProgress progress) => progress.cancelled;

  Future<_EntryType> _typeOf(String path) async {
    try {
      final type = await FileSystemEntity.type(path, followLinks: false);
      return switch (type) {
        FileSystemEntityType.file => _EntryType.file,
        FileSystemEntityType.directory => _EntryType.directory,
        FileSystemEntityType.link => _EntryType.link,
        _ => _EntryType.missing,
      };
    } catch (_) {
      return _EntryType.missing;
    }
  }

  Future<int> _countSource(String path) async {
    final type = await _typeOf(path);
    switch (type) {
      case _EntryType.file:
      case _EntryType.link:
        return 1;
      case _EntryType.directory:
        var count = 0;
        try {
          await for (final entity in Directory(path).list(followLinks: false)) {
            count += await _countSource(entity.path);
          }
        } catch (_) {
          return 1;
        }
        return count == 0 ? 1 : count;
      case _EntryType.missing:
        return 1;
    }
  }

  Future<int> _countTree(String path) async => _countSource(path);

  Future<String> _uniquePath(String path) async {
    final parent = p.dirname(path);
    final name = p.basename(path);
    final extension = p.extension(name);
    final base = extension.isEmpty ? name : name.substring(0, name.length - extension.length);
    var index = 1;
    while (true) {
      final candidate = p.join(parent, '$base ($index)$extension');
      if (!await _exists(candidate)) return candidate;
      index++;
    }
  }
}

enum _EntryType { file, directory, link, missing }

Future<bool> _exists(String path) async {
  return await FileSystemEntity.type(path, followLinks: false) !=
      FileSystemEntityType.notFound;
}

Future<void> _deleteIfExists(String path) async {
  final type = await FileSystemEntity.type(path, followLinks: false);
  if (type == FileSystemEntityType.notFound) return;
  if (type == FileSystemEntityType.directory) {
    await Directory(path).delete(recursive: true);
  } else if (type == FileSystemEntityType.link) {
    await Link(path).delete();
  } else {
    await File(path).delete();
  }
}

class _RunState {
  _RunState({
    required this.service,
    required this.progress,
    required this.resolveConflict,
    required this.result,
    required this.move,
  });

  final FileOperationService service;
  final FileOperationProgress progress;
  final ConflictResolver resolveConflict;
  final FileOperationResult result;
  final bool move;

  Future<void> process(String source, String destination) async {
    if (progress.cancelled) return;
    await progress.waitIfPaused();
    if (progress.cancelled) return;

    final type = await service._typeOf(source);
    if (type == _EntryType.missing) {
      result.failed++;
      result.failures.add('$source: not found');
      return;
    }

    progress.setCurrent(p.basename(source));

    var target = destination;
    if (await _exists(target)) {
      ConflictChoice choice;
      try {
        choice = await resolveConflict(source, target);
      } catch (error) {
        choice = ConflictChoice.skip;
        result.failures.add('$source: $error');
      }
      switch (choice) {
        case ConflictChoice.cancel:
          progress.cancel();
          return;
        case ConflictChoice.skip:
          final count = await service._countTree(source);
          result.skipped += count;
          progress.advance(count);
          return;
        case ConflictChoice.rename:
          target = await service._uniquePath(target);
        case ConflictChoice.replace:
          try {
            await _deleteIfExists(target);
          } catch (error) {
            result.failed++;
            result.failures.add('$source: $error');
            return;
          }
      }
    }

    if (progress.cancelled) return;

    switch (type) {
      case _EntryType.file:
        if (move) {
          await _moveFile(source, target);
        } else {
          await _copyFile(source, target);
        }
      case _EntryType.link:
        if (move) {
          await _moveLink(source, target);
        } else {
          await _copyLink(source, target);
        }
      case _EntryType.directory:
        if (move) {
          await _moveDirectory(source, target);
        } else {
          await _copyDirectory(source, target);
        }
      case _EntryType.missing:
        result.failed++;
        result.failures.add('$source: not found');
    }
  }

  Future<void> _copyFile(String source, String target) async {
    try {
      await Directory(p.dirname(target)).create(recursive: true);
      await File(source).copy(target);
      result.completed++;
      progress.advance(1);
    } catch (error) {
      result.failed++;
      result.failures.add('$source: $error');
      progress.advance(1);
    }
  }

  Future<void> _moveFile(String source, String target) async {
    try {
      await Directory(p.dirname(target)).create(recursive: true);
      try {
        await File(source).rename(target);
      } on FileSystemException {
        await File(source).copy(target);
        await File(source).delete();
      }
      result.completed++;
      progress.advance(1);
    } catch (error) {
      result.failed++;
      result.failures.add('$source: $error');
      progress.advance(1);
    }
  }

  Future<void> _copyLink(String source, String target) async {
    try {
      await Directory(p.dirname(target)).create(recursive: true);
      final link = Link(source);
      final linkTarget = await link.target();
      await Link(target).create(linkTarget);
      result.completed++;
      progress.advance(1);
    } catch (_) {
      // Fall back to copying link content as a regular file when supported.
      try {
        final file = File(source);
        if (await file.exists()) {
          await File(source).copy(target);
          result.completed++;
        } else {
          result.failed++;
          result.failures.add('$source: cannot copy link');
        }
      } catch (error) {
        result.failed++;
        result.failures.add('$source: $error');
      }
      progress.advance(1);
    }
  }

  Future<void> _moveLink(String source, String target) async {
    try {
      await Directory(p.dirname(target)).create(recursive: true);
      try {
        await Link(source).rename(target);
      } on FileSystemException {
        final linkTarget = await Link(source).target();
        await Link(target).create(linkTarget);
        await Link(source).delete();
      }
      result.completed++;
      progress.advance(1);
    } catch (error) {
      result.failed++;
      result.failures.add('$source: $error');
      progress.advance(1);
    }
  }

  Future<void> _copyDirectory(String source, String target) async {
    try {
      await Directory(target).create(recursive: true);
    } catch (error) {
      result.failed++;
      result.failures.add('$source: $error');
      final count = await service._countTree(source);
      progress.advance(count);
      return;
    }

    final children = <FileSystemEntity>[];
    try {
      await for (final entity in Directory(source).list(followLinks: false)) {
        children.add(entity);
      }
    } catch (error) {
      result.failed++;
      result.failures.add('$source: $error');
      return;
    }
    children.sort((a, b) => a.path.compareTo(b.path));

    if (children.isEmpty) {
      result.completed++;
      progress.advance(1);
      return;
    }

    for (final child in children) {
      if (progress.cancelled) return;
      await process(child.path, p.join(target, p.basename(child.path)));
    }
  }

  Future<void> _moveDirectory(String source, String target) async {
    final count = await service._countTree(source);
    try {
      await Directory(p.dirname(target)).create(recursive: true);
      try {
        await Directory(source).rename(target);
        result.completed += count;
        progress.advance(count);
        return;
      } on FileSystemException {
        // Cross-device or non-empty target: move recursively.
      }
    } catch (error) {
      result.failed++;
      result.failures.add('$source: $error');
      progress.advance(count);
      return;
    }

    try {
      await Directory(target).create(recursive: true);
    } catch (error) {
      result.failed++;
      result.failures.add('$source: $error');
      progress.advance(count);
      return;
    }

    final children = <FileSystemEntity>[];
    try {
      await for (final entity in Directory(source).list(followLinks: false)) {
        children.add(entity);
      }
    } catch (error) {
      result.failed++;
      result.failures.add('$source: $error');
      return;
    }
    children.sort((a, b) => a.path.compareTo(b.path));

    if (children.isEmpty) {
      try {
        await Directory(source).delete();
      } catch (_) {
        // Best effort: a non-empty directory is kept.
      }
      result.completed++;
      progress.advance(1);
      return;
    }

    for (final child in children) {
      if (progress.cancelled) return;
      await process(child.path, p.join(target, p.basename(child.path)));
    }

    if (!progress.cancelled) {
      try {
        await Directory(source).delete();
      } catch (_) {
        // Best effort: contents may have changed concurrently.
      }
    }
  }
}
