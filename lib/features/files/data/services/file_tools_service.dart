import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

enum HashAlgorithm { md5, sha1, sha256 }

extension HashAlgorithmLabel on HashAlgorithm {
  String get label => switch (this) {
        HashAlgorithm.md5 => 'MD5',
        HashAlgorithm.sha1 => 'SHA-1',
        HashAlgorithm.sha256 => 'SHA-256',
      };
}

class DuplicateGroup {
  const DuplicateGroup({required this.size, required this.files});

  final int size;
  final List<String> files;
}

enum CompareStatus { same, leftOnly, rightOnly, different }

class CompareEntry {
  const CompareEntry({
    required this.relativePath,
    required this.status,
    this.isDirectory = false,
  });

  final String relativePath;
  final CompareStatus status;
  final bool isDirectory;
}

class _DigestSink implements Sink<Digest> {
  Digest? value;

  @override
  void add(Digest data) {
    value = data;
  }

  @override
  void close() {}
}

class FileToolsService {
  static const int _chunkSize = 1024 * 1024;

  static Future<String> hashFile(String path, HashAlgorithm algorithm) async {
    final Hash hasher = switch (algorithm) {
      HashAlgorithm.md5 => md5,
      HashAlgorithm.sha1 => sha1,
      HashAlgorithm.sha256 => sha256,
    };
    final sink = _DigestSink();
    final input = hasher.startChunkedConversion(sink);
    final file = await File(path).open();
    try {
      while (true) {
        final chunk = await file.read(_chunkSize);
        if (chunk.isEmpty) break;
        input.add(chunk);
      }
    } finally {
      await file.close();
    }
    input.close();
    return (sink.value ?? hasher.convert(const [])).toString();
  }

  static Future<int> folderSize(
    String path, {
    void Function(int bytes)? onProgress,
    bool Function()? isCancelled,
  }) async {
    var total = 0;
    final directory = Directory(path);
    if (!await directory.exists()) return 0;
    try {
      await for (final entity in directory.list(recursive: true, followLinks: false)) {
        if (isCancelled?.call() ?? false) break;
        if (entity is! File) continue;
        try {
          total += await entity.length();
          onProgress?.call(total);
        } catch (_) {
          // Ignore files that disappear or cannot be read.
        }
      }
    } catch (_) {
      // Ignore folders that cannot be listed.
    }
    return total;
  }

  static Future<List<DuplicateGroup>> findDuplicates(
    String root, {
    void Function(int scanned)? onProgress,
    bool Function()? isCancelled,
  }) async {
    final bySize = <int, List<String>>{};
    var scanned = 0;
    try {
      await for (final entity in Directory(root).list(recursive: true, followLinks: false)) {
        if (isCancelled?.call() ?? false) return const [];
        if (entity is! File) continue;
        try {
          final length = await entity.length();
          if (length <= 0) continue;
          bySize.putIfAbsent(length, () => []).add(entity.path);
          scanned++;
          onProgress?.call(scanned);
        } catch (_) {
          // Ignore unreadable files.
        }
      }
    } catch (_) {
      // Ignore unreadable root.
    }

    final groups = <DuplicateGroup>[];
    for (final entry in bySize.entries) {
      if (entry.value.length < 2) continue;
      if (isCancelled?.call() ?? false) return groups;
      final byHash = <String, List<String>>{};
      for (final file in entry.value) {
        if (isCancelled?.call() ?? false) return groups;
        try {
          final digest = await hashFile(file, HashAlgorithm.sha256);
          byHash.putIfAbsent(digest, () => []).add(file);
        } catch (_) {
          // Ignore files that cannot be hashed.
        }
      }
      for (final files in byHash.values) {
        if (files.length < 2) continue;
        final sorted = [...files]..sort();
        groups.add(DuplicateGroup(size: entry.key, files: sorted));
      }
    }
    groups.sort((a, b) {
      final byTotal = (b.size * b.files.length).compareTo(a.size * a.files.length);
      if (byTotal != 0) return byTotal;
      return b.size.compareTo(a.size);
    });
    return groups;
  }

  static Future<Map<String, FileSystemEntity>> _collect(String root) async {
    final result = <String, FileSystemEntity>{};
    final directory = Directory(root);
    if (!await directory.exists()) return result;
    try {
      await for (final entity in directory.list(recursive: true, followLinks: false)) {
        final relative = p.relative(entity.path, from: root).replaceAll('\\', '/');
        if (relative.isEmpty || relative == '.') continue;
        result[relative] = entity;
      }
    } catch (_) {
      // Ignore unreadable subfolders.
    }
    return result;
  }

  static Future<List<CompareEntry>> compareDirectories(
    String leftPath,
    String rightPath,
  ) async {
    final left = await _collect(leftPath);
    final right = await _collect(rightPath);
    final keys = <String>{...left.keys, ...right.keys}.toList()..sort();
    final entries = <CompareEntry>[];
    for (final key in keys) {
      final l = left[key];
      final r = right[key];
      if (l != null && r != null) {
        if (l is Directory || r is Directory) {
          if ((l is Directory) != (r is Directory)) {
            entries.add(CompareEntry(relativePath: key, status: CompareStatus.different));
          }
          continue;
        }
        if (l is File && r is File) {
          var same = false;
          try {
            final ls = await l.stat();
            final rs = await r.stat();
            same = ls.size == rs.size && ls.modified.millisecondsSinceEpoch == rs.modified.millisecondsSinceEpoch;
          } catch (_) {
            same = false;
          }
          if (!same) {
            entries.add(CompareEntry(relativePath: key, status: CompareStatus.different));
          }
        }
      } else if (l != null) {
        entries.add(CompareEntry(
          relativePath: key,
          status: CompareStatus.leftOnly,
          isDirectory: l is Directory,
        ));
      } else {
        entries.add(CompareEntry(
          relativePath: key,
          status: CompareStatus.rightOnly,
          isDirectory: r is Directory,
        ));
      }
    }
    return entries;
  }

  static Future<void> copyRelative(
    String sourceRoot,
    String destRoot,
    String relativePath,
  ) async {
    final source = p.join(sourceRoot, relativePath);
    final destination = p.join(destRoot, relativePath);
    final type = await FileSystemEntity.type(source, followLinks: false);
    if (type == FileSystemEntityType.directory) {
      if (await FileSystemEntity.isFile(destination)) {
        await File(destination).delete();
      }
      await Directory(destination).create(recursive: true);
      await _copyDirectory(Directory(source), Directory(destination));
    } else {
      if (await FileSystemEntity.isDirectory(destination)) {
        await Directory(destination).delete(recursive: true);
      }
      await Directory(p.dirname(destination)).create(recursive: true);
      await File(source).copy(destination);
    }
  }

  static Future<void> _copyDirectory(Directory source, Directory destination) async {
    await destination.create(recursive: true);
    await for (final entity in source.list(followLinks: false)) {
      final name = p.basename(entity.path);
      final target = p.join(destination.path, name);
      if (entity is Directory) {
        await _copyDirectory(entity, Directory(target));
      } else if (entity is File) {
        await entity.copy(target);
      }
    }
  }
}
