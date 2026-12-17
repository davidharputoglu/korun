import 'dart:io';

import 'package:archive/archive.dart' hide ArchiveFormat;
import 'package:flutter_test/flutter_test.dart';
import 'package:korun/features/preview/services/thumb_service.dart';
import 'package:path/path.dart' as p;

const _pngBytes = <int>[
  137, 80, 78, 71, 13, 10, 26, 10, 0, 0, 0, 13, 73, 72, 68, 82, 0, 0, 0, 1,
  0, 0, 0, 1, 8, 6, 0, 0, 0, 31, 21, 196, 137, 0, 0, 0, 13, 73, 68, 65, 84,
  120, 156, 99, 248, 255, 255, 63, 0, 5, 254, 2, 254, 167, 53, 129, 132, 0,
  0, 0, 0, 73, 69, 78, 68, 174, 66, 96, 130,
];

void main() {
  late Directory tempDirectory;

  setUp(() async {
    tempDirectory = await Directory.systemTemp.createTemp('korun_comic_test_');
  });

  tearDown(() async {
    await tempDirectory.delete(recursive: true);
  });

  test('lists CBZ pages in natural order and extracts a page', () async {
    final archive = Archive();
    for (final name in ['page10.png', 'page2.png', 'page1.png', 'notes.txt']) {
      archive.addFile(ArchiveFile(name, _pngBytes.length, _pngBytes));
    }
    final path = p.join(tempDirectory.path, 'comic.CBZ');
    await File(path).writeAsBytes(ZipEncoder().encode(archive));

    final pages = await ThumbService.comicPages(path);
    expect(pages, ['page1.png', 'page2.png', 'page10.png']);

    final pagePath = await ThumbService.comicPage(path, 'page2.png');
    expect(pagePath, isNotNull);
    expect(await File(pagePath!).readAsBytes(), _pngBytes);
  });

  test('returns no pages for a file that is not a readable comic', () async {
    final path = p.join(tempDirectory.path, 'broken.cbz');
    await File(path).writeAsString('not an archive');

    expect(await ThumbService.comicPages(path), isEmpty);
  });
}
