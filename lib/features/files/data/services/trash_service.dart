import 'dart:io';

import 'package:path/path.dart' as p;

import '../models/trash_entry.dart';

class TrashService {
  TrashService({Directory? trashDir}) : _overrideDir = trashDir;

  final Directory? _overrideDir;

  Directory get _trashDir {
    if (_overrideDir != null) return _overrideDir;
    if (Platform.isWindows) {
      final base = Platform.environment['LOCALAPPDATA'] ??
          Platform.environment['USERPROFILE'] ??
          Directory.systemTemp.path;
      return Directory(p.join(base, 'Korun', 'Trash'));
    }
    final dataHome = Platform.environment['XDG_DATA_HOME'];
    final home = Platform.environment['HOME'] ?? Directory.systemTemp.path;
    final base = dataHome != null && dataHome.isNotEmpty
        ? dataHome
        : p.join(home, '.local', 'share');
    return Directory(p.join(base, 'Trash'));
  }

  Directory get _filesDir => Directory(p.join(_trashDir.path, 'files'));
  Directory get _infoDir => Directory(p.join(_trashDir.path, 'info'));

  Future<String> moveToTrash(String path) async {
    final type = await FileSystemEntity.type(path, followLinks: false);
    if (type == FileSystemEntityType.notFound) {
      throw FileSystemException('File not found', path);
    }
    await _filesDir.create(recursive: true);
    await _infoDir.create(recursive: true);
    final isDir = type == FileSystemEntityType.directory;
    final baseName = p.basename(path);
    final extension = isDir ? '' : p.extension(baseName);
    final stem = isDir ? baseName : p.basenameWithoutExtension(baseName);
    var name = baseName;
    var counter = 1;
    while (await FileSystemEntity.type(
              p.join(_filesDir.path, name),
              followLinks: false,
            ) !=
            FileSystemEntityType.notFound ||
        await File(p.join(_infoDir.path, '$name.trashinfo')).exists()) {
      name = '$stem ($counter)$extension';
      counter++;
    }
    final target = p.join(_filesDir.path, name);
    await _movePath(path, target);
    try {
      final info = '[Trash Info]\n'
          'Path=${Uri.encodeFull(path)}\n'
          'DeletionDate=${_formatDate(DateTime.now())}\n';
      await File(p.join(_infoDir.path, '$name.trashinfo'))
          .writeAsString(info);
    } catch (_) {
      await _movePath(target, path);
      rethrow;
    }
    return name;
  }

  Future<List<TrashEntry>> list() async {
    if (!await _infoDir.exists()) return const [];
    final entries = <TrashEntry>[];
    await for (final entity in _infoDir.list()) {
      if (entity is! File || !entity.path.endsWith('.trashinfo')) continue;
      final id = p.basenameWithoutExtension(entity.path);
      final storedPath = p.join(_filesDir.path, id);
      final type = await FileSystemEntity.type(storedPath, followLinks: false);
      if (type == FileSystemEntityType.notFound) continue;
      String? originalPath;
      var deletedAt = DateTime.fromMillisecondsSinceEpoch(0);
      try {
        final content = await entity.readAsString();
        for (final line in content.split('\n')) {
          if (line.startsWith('Path=')) {
            originalPath = Uri.decodeFull(line.substring(5).trim());
          } else if (line.startsWith('DeletionDate=')) {
            deletedAt =
                DateTime.tryParse(line.substring(13).trim()) ?? deletedAt;
          }
        }
      } catch (_) {
        continue;
      }
      if (originalPath == null || originalPath.isEmpty) continue;
      entries.add(
        TrashEntry(
          id: id,
          originalPath: originalPath,
          deletedAt: deletedAt,
          isDir: type == FileSystemEntityType.directory,
          storedPath: storedPath,
        ),
      );
    }
    entries.sort((a, b) => b.deletedAt.compareTo(a.deletedAt));
    return entries;
  }

  Future<String> restore(TrashEntry entry) async {
    final directory = p.dirname(entry.originalPath);
    await Directory(directory).create(recursive: true);
    var destination = entry.originalPath;
    if (await FileSystemEntity.type(destination, followLinks: false) !=
        FileSystemEntityType.notFound) {
      final extension =
          entry.isDir ? '' : p.extension(entry.originalPath);
      final stem = entry.isDir
          ? p.basename(entry.originalPath)
          : p.basenameWithoutExtension(entry.originalPath);
      var suffix = 1;
      while (await FileSystemEntity.type(destination, followLinks: false) !=
          FileSystemEntityType.notFound) {
        destination = p.join(directory, '$stem (restored $suffix)$extension');
        suffix++;
      }
    }
    await _movePath(entry.storedPath, destination);
    await _deleteInfo(entry.id);
    return destination;
  }

  Future<void> deleteEntry(TrashEntry entry) async {
    await _deletePath(entry.storedPath);
    await _deleteInfo(entry.id);
  }

  Future<void> empty() async {
    if (await _filesDir.exists()) {
      await _filesDir.delete(recursive: true);
    }
    if (await _infoDir.exists()) {
      await _infoDir.delete(recursive: true);
    }
  }

  Future<void> _deleteInfo(String id) async {
    final info = File(p.join(_infoDir.path, '$id.trashinfo'));
    if (await info.exists()) await info.delete();
  }

  Future<void> _movePath(String src, String dest) async {
    final type = await FileSystemEntity.type(src, followLinks: false);
    final isDir = type == FileSystemEntityType.directory;
    try {
      if (isDir) {
        await Directory(src).rename(dest);
      } else {
        await File(src).rename(dest);
      }
    } on FileSystemException {
      if (isDir) {
        await _copyDir(Directory(src), Directory(dest));
        await Directory(src).delete(recursive: true);
      } else {
        await File(src).copy(dest);
        await File(src).delete();
      }
    }
  }

  Future<void> _deletePath(String path) async {
    final type = await FileSystemEntity.type(path, followLinks: false);
    if (type == FileSystemEntityType.notFound) return;
    if (type == FileSystemEntityType.directory) {
      await Directory(path).delete(recursive: true);
    } else {
      await File(path).delete();
    }
  }

  Future<void> _copyDir(Directory src, Directory dest) async {
    await dest.create(recursive: true);
    await for (final entity in src.list(followLinks: false)) {
      final target = p.join(dest.path, p.basename(entity.path));
      if (entity is Directory) {
        await _copyDir(entity, Directory(target));
      } else if (entity is File) {
        await entity.copy(target);
      }
    }
  }

  String _formatDate(DateTime d) {
    String two(int value) => value.toString().padLeft(2, '0');
    return '${d.year.toString().padLeft(4, '0')}-${two(d.month)}-${two(d.day)}'
        'T${two(d.hour)}:${two(d.minute)}:${two(d.second)}';
  }
}
