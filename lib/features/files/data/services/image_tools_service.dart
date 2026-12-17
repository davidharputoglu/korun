import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;

enum ImageOutputFormat { keep, png, jpg, webp, gif, bmp, tiff }

extension ImageOutputFormatInfo on ImageOutputFormat {
  String get key => switch (this) {
        ImageOutputFormat.keep => 'keep',
        ImageOutputFormat.png => 'png',
        ImageOutputFormat.jpg => 'jpg',
        ImageOutputFormat.webp => 'webp',
        ImageOutputFormat.gif => 'gif',
        ImageOutputFormat.bmp => 'bmp',
        ImageOutputFormat.tiff => 'tiff',
      };

  String get extension => switch (this) {
        ImageOutputFormat.keep => '',
        ImageOutputFormat.png => '.png',
        ImageOutputFormat.jpg => '.jpg',
        ImageOutputFormat.webp => '.webp',
        ImageOutputFormat.gif => '.gif',
        ImageOutputFormat.bmp => '.bmp',
        ImageOutputFormat.tiff => '.tiff',
      };

  String get labelKey => switch (this) {
        ImageOutputFormat.keep => 'image_tools_format_keep',
        ImageOutputFormat.png => 'image_tools_format_png',
        ImageOutputFormat.jpg => 'image_tools_format_jpg',
        ImageOutputFormat.webp => 'image_tools_format_webp',
        ImageOutputFormat.gif => 'image_tools_format_gif',
        ImageOutputFormat.bmp => 'image_tools_format_bmp',
        ImageOutputFormat.tiff => 'image_tools_format_tiff',
      };
}

class ImageConversionOptions {
  const ImageConversionOptions({
    this.width,
    this.height,
    this.keepAspectRatio = true,
    this.rotationQuarterTurns = 0,
    this.format = ImageOutputFormat.keep,
    this.quality = 90,
  });

  final int? width;
  final int? height;
  final bool keepAspectRatio;
  final int rotationQuarterTurns;
  final ImageOutputFormat format;
  final int quality;

  bool get resizes => width != null || height != null;
  bool get rotates => rotationQuarterTurns % 4 != 0;
}

class ImageToolsService {
  static const Set<String> supportedExtensions = {
    '.jpg',
    '.jpeg',
    '.png',
    '.webp',
    '.gif',
    '.bmp',
    '.tif',
    '.tiff',
  };

  static bool isImagePath(String path) =>
      supportedExtensions.contains(p.extension(path).toLowerCase());

  static Future<List<String>> listImages(
    String folderPath, {
    bool recursive = false,
    bool Function()? isCancelled,
  }) async {
    final directory = Directory(folderPath);
    if (!await directory.exists()) return const [];
    final result = <String>[];
    try {
      await for (final entity
          in directory.list(recursive: recursive, followLinks: false)) {
        if (isCancelled?.call() ?? false) break;
        if (entity is File && isImagePath(entity.path)) {
          result.add(entity.path);
        }
      }
    } catch (_) {
      // Ignore unreadable folders.
    }
    result.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return result;
  }

  static List<String> filterImages(Iterable<String> paths) =>
      paths.where(isImagePath).toList();

  static String _formatKeyForExtension(String extension) {
    switch (extension.toLowerCase()) {
      case '.png':
        return 'png';
      case '.webp':
        return 'webp';
      case '.gif':
        return 'gif';
      case '.bmp':
        return 'bmp';
      case '.tif':
      case '.tiff':
        return 'tiff';
      case '.jpg':
      case '.jpeg':
      default:
        return 'jpg';
    }
  }

  static String resolvedFormatKey(
    String sourcePath,
    ImageOutputFormat format,
  ) {
    if (format != ImageOutputFormat.keep) return format.key;
    return _formatKeyForExtension(p.extension(sourcePath));
  }

  static String resolvedExtension(
    String sourcePath,
    ImageOutputFormat format,
  ) {
    if (format != ImageOutputFormat.keep) return format.extension;
    return p.extension(sourcePath).toLowerCase();
  }

  static Future<Uint8List> processBytes(
    Uint8List bytes, {
    int? width,
    int? height,
    bool keepAspectRatio = true,
    int rotationQuarterTurns = 0,
    required String format,
    int quality = 90,
  }) {
    return Isolate.run(
      () => _processSync(
        bytes,
        width,
        height,
        keepAspectRatio,
        rotationQuarterTurns,
        format,
        quality,
      ),
    );
  }

  static Uint8List _processSync(
    Uint8List bytes,
    int? width,
    int? height,
    bool keepAspectRatio,
    int rotationQuarterTurns,
    String format,
    int quality,
  ) {
    final decoded = img.decodeImage(bytes);
    if (decoded == null) {
      throw const FormatException('Unsupported or invalid image');
    }
    var image = img.bakeOrientation(decoded);
    final turns = rotationQuarterTurns % 4;
    if (turns != 0) {
      image = img.copyRotate(
        image,
        angle: turns * 90,
        interpolation: img.Interpolation.nearest,
      );
    }
    var targetWidth = width;
    var targetHeight = height;
    if (targetWidth != null && targetWidth <= 0) targetWidth = null;
    if (targetHeight != null && targetHeight <= 0) targetHeight = null;
    if (keepAspectRatio) {
      if (targetWidth != null && targetHeight != null) {
        final scaleW = targetWidth / image.width;
        final scaleH = targetHeight / image.height;
        final scale = scaleW < scaleH ? scaleW : scaleH;
        targetWidth = (image.width * scale).round().clamp(1, 100000);
        targetHeight = (image.height * scale).round().clamp(1, 100000);
      } else if (targetWidth != null) {
        targetHeight =
            (image.height * targetWidth / image.width).round().clamp(1, 100000);
      } else if (targetHeight != null) {
        targetWidth =
            (image.width * targetHeight / image.height).round().clamp(1, 100000);
      }
    } else if (targetWidth != null || targetHeight != null) {
      targetWidth ??= image.width;
      targetHeight ??= image.height;
    }
    if (targetWidth != null && targetHeight != null) {
      image = img.copyResize(
        image,
        width: targetWidth,
        height: targetHeight,
        interpolation: img.Interpolation.cubic,
      );
    }
    final safeQuality = quality.clamp(1, 100);
    switch (format) {
      case 'png':
        return img.encodePng(image);
      case 'webp':
        return img.encodeWebP(image, lossless: false, quality: safeQuality);
      case 'gif':
        return img.encodeGif(image);
      case 'bmp':
        return img.encodeBmp(image);
      case 'tiff':
        return img.encodeTiff(image);
      case 'jpg':
      default:
        return img.encodeJpg(image, quality: safeQuality);
    }
  }

  static Future<String> _uniqueOutputPath(
    String directory,
    String baseName,
    String extension,
  ) async {
    var candidate = p.join(directory, '$baseName$extension');
    var counter = 1;
    while (await File(candidate).exists() ||
        await Directory(candidate).exists()) {
      candidate = p.join(directory, '$baseName ($counter)$extension');
      counter++;
    }
    return candidate;
  }

  static Future<String> processFile(
    String sourcePath, {
    required String outputDir,
    required ImageConversionOptions options,
  }) async {
    final source = File(sourcePath);
    final bytes = await source.readAsBytes();
    final originalExtension = p.extension(sourcePath).toLowerCase();
    final outputExtension = resolvedExtension(sourcePath, options.format);
    final formatKey = resolvedFormatKey(sourcePath, options.format);
    final formatChanged = outputExtension != originalExtension;
    final suffix = formatChanged
        ? ''
        : options.resizes
            ? '_resized'
            : options.rotates
                ? '_rotated'
                : '_converted';
    final originalBase = p.basenameWithoutExtension(sourcePath);
    final outputPath = await _uniqueOutputPath(
      outputDir,
      '$originalBase$suffix',
      outputExtension,
    );
    final processed = await processBytes(
      bytes,
      width: options.width,
      height: options.height,
      keepAspectRatio: options.keepAspectRatio,
      rotationQuarterTurns: options.rotationQuarterTurns,
      format: formatKey,
      quality: options.quality,
    );
    await File(outputPath).writeAsBytes(processed, flush: true);
    return outputPath;
  }
}
