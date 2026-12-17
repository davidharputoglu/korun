import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:korun/features/files/data/services/file_system_service.dart';

void main() {
  test('reads and writes POSIX permission bits', () async {
    if (Platform.isWindows) return;
    final temp = await Directory.systemTemp.createTemp('korun_perm_test');
    try {
      final file = File('${temp.path}/file.txt')..writeAsStringSync('x');
      final fs = FileSystemService();
      await fs.setPermissionBits(file.path, 0x1A4); // 0644
      expect(await fs.permissionBits(file.path), 0x1A4);
      await fs.setPermissionBits(file.path, 0x1ED); // 0755
      expect(await fs.permissionBits(file.path), 0x1ED);
      expect(await fs.isReadOnly(file.path), false);
      await fs.setReadOnly(file.path, true);
      expect(await fs.isReadOnly(file.path), true);
    } finally {
      await temp.delete(recursive: true);
    }
  });
}
