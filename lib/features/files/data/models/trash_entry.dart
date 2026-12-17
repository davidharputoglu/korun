import 'package:path/path.dart' as p;

class TrashEntry {
  const TrashEntry({
    required this.id,
    required this.originalPath,
    required this.deletedAt,
    required this.isDir,
    required this.storedPath,
  });

  final String id;
  final String originalPath;
  final DateTime deletedAt;
  final bool isDir;
  final String storedPath;

  String get name => p.basename(originalPath);
}
