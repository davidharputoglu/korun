import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;

import 'package:korun/features/files/data/services/image_tools_service.dart';

void main() {
  test('resizes and converts image files', () async {
    final dir = await Directory.systemTemp.createTemp('korun_images_test_');
    try {
      final sourceImage = img.Image(width: 100, height: 50);
      img.fill(sourceImage, color: img.ColorRgb8(120, 40, 200));
      final sourcePath = p.join(dir.path, 'sample.png');
      await File(sourcePath).writeAsBytes(img.encodePng(sourceImage));

      final outputPng = await ImageToolsService.processFile(
        sourcePath,
        outputDir: dir.path,
        options: const ImageConversionOptions(
          width: 40,
          keepAspectRatio: true,
          format: ImageOutputFormat.keep,
        ),
      );
      expect(p.basename(outputPng), 'sample_resized.png');
      final resized = img.decodeImage(await File(outputPng).readAsBytes())!;
      expect(resized.width, 40);
      expect(resized.height, 20);

      final outputJpg = await ImageToolsService.processFile(
        sourcePath,
        outputDir: dir.path,
        options: const ImageConversionOptions(
          format: ImageOutputFormat.jpg,
          quality: 80,
        ),
      );
      expect(p.basename(outputJpg), 'sample.jpg');
      final converted = img.decodeImage(await File(outputJpg).readAsBytes())!;
      expect(converted.width, 100);
      expect(converted.height, 50);

      final small = img.Image(width: 2, height: 1);
      small.setPixelRgb(0, 0, 255, 0, 0);
      small.setPixelRgb(1, 0, 0, 0, 255);
      final rotatePath = p.join(dir.path, 'rotate.png');
      await File(rotatePath).writeAsBytes(img.encodePng(small));
      final outputRotated = await ImageToolsService.processFile(
        rotatePath,
        outputDir: dir.path,
        options: const ImageConversionOptions(
          rotationQuarterTurns: 1,
          format: ImageOutputFormat.keep,
        ),
      );
      expect(p.basename(outputRotated), 'rotate_rotated.png');
      final rotated = img.decodeImage(await File(outputRotated).readAsBytes())!;
      expect(rotated.width, 1);
      expect(rotated.height, 2);
      expect(rotated.getPixel(0, 0).r, greaterThan(200));
      expect(rotated.getPixel(0, 1).b, greaterThan(200));

      final listed = await ImageToolsService.listImages(dir.path);
      expect(listed, contains(sourcePath));
      expect(ImageToolsService.isImagePath('/tmp/photo.JPEG'), isTrue);
      expect(ImageToolsService.isImagePath('/tmp/readme.txt'), isFalse);
    } finally {
      await dir.delete(recursive: true);
    }
  });
}
