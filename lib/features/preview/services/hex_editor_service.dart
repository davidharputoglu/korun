import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:path/path.dart' as p;

/// Reads and writes files by fixed-size blocks so large files are never loaded
/// entirely in memory.
class HexEditorService {
  static const int blockSize = 4096;

  static Future<int> length(String path) => File(path).length();

  /// Returns false when the file cannot be opened for writing (read-only file
  /// or missing write permission).
  static Future<bool> isWritable(String path) async {
    try {
      final file = await File(path).open(mode: FileMode.append);
      await file.close();
      return true;
    } on FileSystemException {
      return false;
    }
  }

  static Future<Uint8List> readBlock(
    String path,
    int offset,
    int length,
  ) async {
    if (length <= 0) return Uint8List(0);
    final file = await File(path).open(mode: FileMode.read);
    try {
      await file.setPosition(offset);
      final bytes = await file.read(length);
      return Uint8List.fromList(bytes);
    } finally {
      await file.close();
    }
  }

  /// Writes [modifiedBlocks] (block index -> block bytes) into [path].
  /// The original file is copied by chunks to a temporary file, the modified
  /// blocks are overlaid, then the temporary file replaces the original.
  /// The file size never changes.
  static Future<void> saveBlocks(
    String path,
    Map<int, Uint8List> modifiedBlocks,
  ) async {
    if (modifiedBlocks.isEmpty) return;
    final target = File(path);
    final stat = await target.stat();
    final tempDirectory = await target.parent.createTemp('.korun-hex-');
    final temporaryFile = File(p.join(tempDirectory.path, 'data.tmp'));
    RandomAccessFile? reader;
    RandomAccessFile? writer;
    try {
      reader = await target.open(mode: FileMode.read);
      writer = await temporaryFile.open(mode: FileMode.write);
      final total = await target.length();
      const copyChunkSize = 64 * 1024;
      var position = 0;
      while (position < total) {
        await reader.setPosition(position);
        final chunk =
            await reader.read(math.min(copyChunkSize, total - position));
        if (chunk.isEmpty) break;
        await writer.setPosition(position);
        await writer.writeFrom(chunk);
        position += chunk.length;
      }
      final indices = modifiedBlocks.keys.toList()..sort();
      for (final index in indices) {
        final bytes = modifiedBlocks[index]!;
        final offset = index * blockSize;
        final writableLength = math.min(bytes.length, total - offset);
        if (writableLength <= 0) continue;
        await writer.setPosition(offset);
        await writer.writeFrom(bytes, 0, writableLength);
      }
      await writer.flush();
      await writer.close();
      writer = null;
      await reader.close();
      reader = null;
      if (!Platform.isWindows) {
        try {
          final permissions = (stat.mode & 0x1FF).toRadixString(8);
          await Process.run('chmod', [permissions, temporaryFile.path]);
        } catch (_) {}
      }
      await temporaryFile.rename(path);
    } catch (_) {
      await writer?.close();
      await reader?.close();
      if (await temporaryFile.exists()) {
        try {
          await temporaryFile.delete();
        } catch (_) {}
      }
      rethrow;
    } finally {
      if (await tempDirectory.exists()) {
        try {
          await tempDirectory.delete(recursive: true);
        } catch (_) {}
      }
    }
  }
}
