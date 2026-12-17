import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;

import '../../files/data/services/file_system_service.dart';

/// Image pages shown in the comic preview (CBZ/CBR).
const _comicImageExtensions = {
  '.png',
  '.jpg',
  '.jpeg',
  '.gif',
  '.webp',
  '.bmp',
};

class ArchiveImagePreview {
  const ArchiveImagePreview({required this.name, required this.path});

  final String name;
  final String path;
}

class ArchivePreviewData {
  const ArchivePreviewData({required this.entries, required this.images});

  final List<String> entries;
  final List<ArchiveImagePreview> images;
}

/// Vraies miniatures : ffmpeg système (vidéo/audio) + lecture d'archives.
class ThumbService {
  static final Map<String, Future<String?>> _videoCache =
      <String, Future<String?>>{};
  static final Map<String, Future<String?>> _audioCache =
      <String, Future<String?>>{};
  static final Map<String, Future<ArchivePreviewData>> _archiveCache =
      <String, Future<ArchivePreviewData>>{};
  static final Map<String, Future<List<String>>> _comicPagesCache =
      <String, Future<List<String>>>{};
  static final Map<String, Future<String?>> _comicPageCache =
      <String, Future<String?>>{};

  static String _tmpFor(String path, String kind) =>
      '${Directory.systemTemp.path}/korun_${kind}_${path.hashCode.toUnsigned(31)}.png';

  /// Vidéo : vraie miniature = frame extraite à 1 s.
  static Future<String?> videoThumb(String path) {
    final cached = _videoCache[path];
    if (cached != null) return cached;
    if (_videoCache.length >= 128) _videoCache.remove(_videoCache.keys.first);
    final future = _createVideoThumb(path);
    _videoCache[path] = future;
    return future;
  }

  static Future<String?> _createVideoThumb(String path) async {
    final out = _tmpFor(path, 'vid');
    String? result;
    if (File(out).existsSync()) {
      result = out;
    } else {
      try {
        final exitCode = await _runFfmpeg([
          '-y',
          '-nostdin',
          '-v',
          'error',
          '-ss',
          '1',
          '-i',
          path,
          '-frames:v',
          '1',
          '-vf',
          'scale=480:-1',
          out,
        ]);
        if (exitCode == 0 && File(out).existsSync()) result = out;
      } catch (_) {
        result = null; // ffmpeg absent -> le panneau affiche l'icône typée
      }
    }
    return result;
  }

  /// Audio : pochette intégrée extraite si elle existe.
  static Future<String?> audioCover(String path) {
    final cached = _audioCache[path];
    if (cached != null) return cached;
    if (_audioCache.length >= 128) _audioCache.remove(_audioCache.keys.first);
    final future = _createAudioCover(path);
    _audioCache[path] = future;
    return future;
  }

  static Future<String?> _createAudioCover(String path) async {
    final out = _tmpFor(path, 'aud');
    String? result;
    if (File(out).existsSync()) {
      result = out;
    } else {
      try {
        final exitCode = await _runFfmpeg([
          '-y',
          '-nostdin',
          '-v',
          'error',
          '-i',
          path,
          '-an',
          '-vframes',
          '1',
          out,
        ]);
        if (exitCode == 0 && File(out).existsSync()) result = out;
      } catch (_) {
        result = null;
      }
    }
    return result;
  }

  /// Liste une archive sans bloquer l'interface et extrait un nombre limité
  /// de petites images pour les aperçus ZIP/CBZ et TAR compressés.
  static Future<ArchivePreviewData> archivePreview(String path) async {
    final stat = await File(path).stat();
    final key = '$path:${stat.modified.millisecondsSinceEpoch}:${stat.size}';
    return _archiveCache.putIfAbsent(
      key,
      () async {
        if (_archiveCache.length >= 32) {
          _archiveCache.remove(_archiveCache.keys.first);
        }
        final result = await Isolate.run(() => _archivePreviewInBackground(path));
        return _archivePreviewFromMap(result);
      },
    );
  }

  /// Lists the image pages of a CBZ or CBR comic archive, sorted naturally.
  /// Returns an empty list when the archive cannot be read.
  static Future<List<String>> comicPages(String path) async {
    final stat = await File(path).stat();
    final key = '$path:${stat.modified.millisecondsSinceEpoch}:${stat.size}';
    final cached = _comicPagesCache[key];
    if (cached != null) return cached;
    if (_comicPagesCache.length >= 32) {
      _comicPagesCache.remove(_comicPagesCache.keys.first);
    }
    final future = _listComicPages(path);
    _comicPagesCache[key] = future;
    return future;
  }

  /// Extracts one comic page to a temporary image file and returns its path.
  static Future<String?> comicPage(String path, String pageName) async {
    final cacheKey = '$path::$pageName';
    final cached = _comicPageCache[cacheKey];
    if (cached != null) return cached;
    if (_comicPageCache.length >= 64) {
      _comicPageCache.remove(_comicPageCache.keys.first);
    }
    final future = _extractComicPage(path, pageName);
    _comicPageCache[cacheKey] = future;
    return future;
  }

  static Future<List<String>> _listComicPages(String path) async {
    final lower = path.toLowerCase();
    List<String> pages = const <String>[];
    try {
      if (lower.endsWith('.cbz')) {
        pages = await Isolate.run(() => _listZipComicPages(path));
      } else if (lower.endsWith('.cbr')) {
        pages = await _listRarComicPages(path);
        if (pages.isEmpty) {
          // Some .cbr files are really ZIP archives.
          pages = await Isolate.run(() => _listZipComicPages(path));
        }
      }
    } catch (_) {
      pages = const <String>[];
    }
    final sorted = List<String>.from(pages)..sort(_naturalCompare);
    return List<String>.unmodifiable(sorted);
  }

  static Future<String?> _extractComicPage(String path, String pageName) async {
    try {
      final stat = await File(path).stat();
      final fingerprint = '${path.hashCode.toUnsigned(31)}_'
          '${stat.modified.millisecondsSinceEpoch}_${stat.size}_'
          '${pageName.hashCode.toUnsigned(31)}';
      final extension = p.extension(pageName).toLowerCase();
      final output =
          p.join(Directory.systemTemp.path, 'korun_comic_$fingerprint$extension');
      if (await File(output).exists()) return output;
      final lower = path.toLowerCase();
      if (lower.endsWith('.cbz')) {
        final ok = await Isolate.run(() => _extractZipPage(path, pageName, output));
        return ok && await File(output).exists() ? output : null;
      }
      if (lower.endsWith('.cbr')) {
        if (await _extractRarPage(path, pageName, output)) return output;
        final ok = await Isolate.run(() => _extractZipPage(path, pageName, output));
        return ok && await File(output).exists() ? output : null;
      }
    } catch (_) {}
    return null;
  }

  static Future<int> _runFfmpeg(List<String> arguments) async {
    final process = await Process.start('ffmpeg', arguments);
    final stdoutDone = process.stdout.drain<void>();
    final stderrDone = process.stderr.drain<void>();
    var timedOut = false;
    final exitCode = await process.exitCode.timeout(
      const Duration(seconds: 20),
      onTimeout: () {
        timedOut = true;
        process.kill();
        return -1;
      },
    );
    await Future.wait([stdoutDone, stderrDone]);
    if (timedOut) return -1;
    return exitCode;
  }
}

bool _isComicImage(String name) => _comicImageExtensions
    .contains(p.posix.extension(name.replaceAll('\\', '/')).toLowerCase());

int _naturalCompare(String a, String b) {
  final lowerA = a.toLowerCase();
  final lowerB = b.toLowerCase();
  var i = 0;
  var j = 0;
  while (i < lowerA.length && j < lowerB.length) {
    final codeA = lowerA.codeUnitAt(i);
    final codeB = lowerB.codeUnitAt(j);
    final digitA = codeA >= 48 && codeA <= 57;
    final digitB = codeB >= 48 && codeB <= 57;
    if (digitA && digitB) {
      final startA = i;
      final startB = j;
      while (i < lowerA.length &&
          lowerA.codeUnitAt(i) >= 48 &&
          lowerA.codeUnitAt(i) <= 57) {
        i++;
      }
      while (j < lowerB.length &&
          lowerB.codeUnitAt(j) >= 48 &&
          lowerB.codeUnitAt(j) <= 57) {
        j++;
      }
      final numberA = int.parse(lowerA.substring(startA, i));
      final numberB = int.parse(lowerB.substring(startB, j));
      if (numberA != numberB) return numberA.compareTo(numberB);
    } else {
      if (codeA != codeB) return codeA.compareTo(codeB);
      i++;
      j++;
    }
  }
  if (i != lowerA.length || j != lowerB.length) {
    return lowerA.length.compareTo(lowerB.length);
  }
  return a.compareTo(b);
}

List<String> _listZipComicPages(String path) {
  InputFileStream? input;
  try {
    input = InputFileStream(path);
    final archive = ZipDecoder().decodeStream(input);
    return [
      for (final entry in archive.files)
        if (entry.isFile && _isComicImage(entry.name)) entry.name,
    ];
  } catch (_) {
    return const <String>[];
  } finally {
    input?.closeSync();
  }
}

bool _extractZipPage(String archivePath, String entryName, String outPath) {
  InputFileStream? input;
  try {
    input = InputFileStream(archivePath);
    final archive = ZipDecoder().decodeStream(input);
    for (final entry in archive.files) {
      if (!entry.isFile || entry.name != entryName) continue;
      final output = OutputFileStream(outPath);
      try {
        entry.writeContent(output);
      } finally {
        output.closeSync();
      }
      return true;
    }
  } catch (_) {
    final file = File(outPath);
    if (file.existsSync()) file.deleteSync();
  } finally {
    input?.closeSync();
  }
  return false;
}

Future<String?> _findUnrarExecutable() async {
  final names = Platform.isWindows
      ? const ['UnRAR.exe', 'unrar.exe']
      : const ['unrar'];
  final candidates = <String>[];
  if (Platform.isWindows) {
    for (final directory in [
      Platform.environment['ProgramFiles'],
      Platform.environment['ProgramFiles(x86)'],
    ].whereType<String>()) {
      for (final name in names) {
        candidates.add(p.join(directory, 'WinRAR', name));
      }
    }
  }
  final separator = Platform.isWindows ? ';' : ':';
  for (final directory
      in (Platform.environment['PATH'] ?? '').split(separator)) {
    if (directory.isEmpty) continue;
    for (final name in names) {
      candidates.add(p.join(directory, name));
    }
  }
  for (final candidate in candidates) {
    if (await File(candidate).exists()) return candidate;
  }
  return null;
}

Future<List<String>> _listRarComicPages(String path) async {
  final unrar = await _findUnrarExecutable();
  if (unrar != null) {
    final result = await Process.run(unrar, ['lb', '-p-', path]);
    if (result.exitCode == 0) {
      final names = '${result.stdout}'
          .split(RegExp(r'\r?\n'))
          .map((name) => name.trim())
          .where((name) => name.isNotEmpty && _isComicImage(name))
          .toList();
      if (names.isNotEmpty) return names;
    }
  }
  final sevenZip = await FileSystemService.findSevenZipExecutable();
  if (sevenZip != null) {
    final result = await Process.run(sevenZip, ['l', '-slt', path]);
    if (result.exitCode == 0) {
      final names = <String>[];
      for (final line in const LineSplitter().convert('${result.stdout}')) {
        if (!line.startsWith('Path = ')) continue;
        final name = line.substring('Path = '.length).trim();
        if (name.isNotEmpty && _isComicImage(name)) names.add(name);
      }
      return names;
    }
  }
  return const <String>[];
}

Future<bool> _extractRarPage(
  String archivePath,
  String entryName,
  String outPath,
) async {
  final unrar = await _findUnrarExecutable();
  if (unrar != null) {
    final result = await Process.run(
      unrar,
      ['p', '-p-', '-inul', archivePath, entryName],
      stdoutEncoding: null,
    );
    final bytes = result.stdout;
    if (result.exitCode == 0 && bytes is List<int> && bytes.isNotEmpty) {
      await File(outPath).writeAsBytes(bytes, flush: true);
      return true;
    }
  }
  final sevenZip = await FileSystemService.findSevenZipExecutable();
  if (sevenZip != null) {
    final result = await Process.run(
      sevenZip,
      ['e', '-so', '-y', archivePath, entryName],
      stdoutEncoding: null,
    );
    final bytes = result.stdout;
    if (result.exitCode == 0 && bytes is List<int> && bytes.isNotEmpty) {
      await File(outPath).writeAsBytes(bytes, flush: true);
      return true;
    }
  }
  return false;
}

Map<String, Object> _archivePreviewInBackground(String path) {
  InputFileStream? input;
  try {
    if (File(path).lengthSync() > 64 * 1024 * 1024) {
      return {'entries': const <String>[], 'images': const <List<String>>[]};
    }
    final lower = path.toLowerCase();
    Archive? archive;
    if (lower.endsWith('.zip') || lower.endsWith('.cbz')) {
      input = InputFileStream(path);
      archive = ZipDecoder().decodeStream(input);
    } else if (lower.endsWith('.tar')) {
      input = InputFileStream(path);
      archive = TarDecoder().decodeStream(input);
    } else if (lower.endsWith('.tar.gz') || lower.endsWith('.tgz')) {
      archive = TarDecoder().decodeBytes(
        GZipDecoder().decodeBytes(File(path).readAsBytesSync()),
      );
    } else if (lower.endsWith('.tar.bz2') ||
        lower.endsWith('.tbz') ||
        lower.endsWith('.tbz2')) {
      archive = TarDecoder().decodeBytes(
        BZip2Decoder().decodeBytes(File(path).readAsBytesSync()),
      );
    } else if (lower.endsWith('.tar.xz') || lower.endsWith('.txz')) {
      archive = TarDecoder().decodeBytes(
        XZDecoder().decodeBytes(File(path).readAsBytesSync()),
      );
    }
    if (archive == null) {
      return {'entries': const <String>[], 'images': const <List<String>>[]};
    }
    final entries = <String>[];
    final images = <List<String>>[];
    final previewDirectory = Directory(
      '${Directory.systemTemp.path}/korun_archive_${path.hashCode.toUnsigned(31)}',
    )..createSync(recursive: true);
    for (final entry in archive.files) {
      if (entry.isDirectory) continue;
      if (entries.length < 300) entries.add(entry.name);
      final ext = p.extension(entry.name).toLowerCase();
      if (images.length >= 12 ||
          entry.size <= 0 ||
          entry.size > 5 * 1024 * 1024 ||
          !const {'.png', '.jpg', '.jpeg', '.gif', '.webp', '.bmp'}
              .contains(ext)) {
        continue;
      }
      final previewPath = p.join(previewDirectory.path, '${images.length}$ext');
      final output = OutputFileStream(previewPath);
      try {
        entry.writeContent(output);
      } finally {
        output.closeSync();
      }
      images.add([entry.name, previewPath]);
    }
    return {'entries': entries, 'images': images};
  } catch (_) {
    return {'entries': const <String>[], 'images': const <List<String>>[]};
  } finally {
    input?.closeSync();
  }
}

ArchivePreviewData _archivePreviewFromMap(Map<String, Object?> value) =>
    ArchivePreviewData(
      entries: (value['entries']! as List<Object?>).cast<String>(),
      images: (value['images']! as List<Object?>)
          .cast<List<Object?>>()
          .map(
            (image) => ArchiveImagePreview(
              name: image[0]! as String,
              path: image[1]! as String,
            ),
          )
          .toList(),
    );
