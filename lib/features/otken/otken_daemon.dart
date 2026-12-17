import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../../core/platform/platform_service.dart';

class OtkenConfig {
  /// Folder where the daemon writes its snapshot index and log.
  final String dataDir;

  /// Delay between two scans of the snapshot locations.
  final Duration pollInterval;

  const OtkenConfig({
    required this.dataDir,
    this.pollInterval = const Duration(seconds: 60),
  });

  String get indexFile => p.join(dataDir, 'snapshots.json');
  String get logFile => p.join(dataDir, 'otken.log');
}

Future<OtkenConfig> loadOtkenConfig() async {
  final environment = Platform.environment;
  final configuredDataDir = environment['OTKEN_DATA_DIR']?.trim();
  final intervalSeconds =
      int.tryParse(environment['OTKEN_POLL_SECONDS']?.trim() ?? '');
  return OtkenConfig(
    dataDir: configuredDataDir != null && configuredDataDir.isNotEmpty
        ? configuredDataDir
        : p.join(Directory.systemTemp.path, 'korun-otken'),
    pollInterval: Duration(
      seconds:
          intervalSeconds != null && intervalSeconds > 0 ? intervalSeconds : 60,
    ),
  );
}

class OtkenSnapshot {
  final String path;
  final DateTime? modified;
  final DateTime? firstSeen;
  final DateTime? lastSeen;

  const OtkenSnapshot({
    required this.path,
    this.modified,
    this.firstSeen,
    this.lastSeen,
  });

  String get name => p.basename(path);

  Map<String, Object?> toJson() => {
        'path': path,
        'name': name,
        'modified': modified?.toUtc().toIso8601String(),
        'firstSeen': firstSeen?.toUtc().toIso8601String(),
        'lastSeen': lastSeen?.toUtc().toIso8601String(),
      };

  static OtkenSnapshot? fromJson(Object? value) {
    if (value is! Map) return null;
    final path = value['path'];
    if (path is! String || path.isEmpty) return null;
    DateTime? parseDate(Object? raw) =>
        raw is String ? DateTime.tryParse(raw)?.toLocal() : null;
    return OtkenSnapshot(
      path: path,
      modified: parseDate(value['modified']),
      firstSeen: parseDate(value['firstSeen']),
      lastSeen: parseDate(value['lastSeen']),
    );
  }
}

/// Long-running background worker: scans the snapshot locations at each
/// interval and writes an atomic index (`snapshots.json`) in [OtkenConfig.dataDir].
/// Starts with `korun --otken-daemon`. Stops cleanly on SIGINT/SIGTERM.
Future<void> runOtkenDaemon(OtkenConfig cfg) async {
  final dataDirectory = Directory(cfg.dataDir);
  await dataDirectory.create(recursive: true);

  final stop = Completer<void>();
  final subscriptions = <StreamSubscription<ProcessSignal>>[];
  void requestStop(ProcessSignal signal) {
    if (!stop.isCompleted) stop.complete();
  }

  subscriptions.add(ProcessSignal.sigint.watch().listen(requestStop));
  if (!Platform.isWindows) {
    try {
      subscriptions.add(ProcessSignal.sigterm.watch().listen(requestStop));
    } catch (_) {}
  }

  _log(cfg, 'daemon started (dataDir=${cfg.dataDir}, '
      'interval=${cfg.pollInterval.inSeconds}s)');

  Future<void> scanAndWrite() async {
    try {
      final snapshots = await _scanSnapshots();
      final previous = await _readIndex(cfg.indexFile);
      final now = DateTime.now().toUtc();

      final current = <String, OtkenSnapshot>{
        for (final snapshot in snapshots)
          snapshot.path: OtkenSnapshot(
            path: snapshot.path,
            modified: snapshot.modified,
            firstSeen: previous[snapshot.path]?.firstSeen ?? now,
            lastSeen: now,
          ),
      };

      final ordered = current.values.toList()
        ..sort((a, b) => a.path.compareTo(b.path));
      final index = {
        'updatedAt': now.toIso8601String(),
        'snapshots': ordered.map((snapshot) => snapshot.toJson()).toList(),
      };

      final temporaryFile = File('${cfg.indexFile}.tmp');
      await temporaryFile.writeAsString(
        const JsonEncoder.withIndent('  ').convert(index),
        flush: true,
      );
      await temporaryFile.rename(cfg.indexFile);

      final added = current.keys
          .where((path) => !previous.containsKey(path))
          .toList()
        ..sort();
      final removed = previous.keys
          .where((path) => !current.containsKey(path))
          .toList()
        ..sort();
      for (final path in added) {
        _log(cfg, 'snapshot added: $path');
      }
      for (final path in removed) {
        _log(cfg, 'snapshot removed: $path');
      }
    } catch (error) {
      _log(cfg, 'scan failed: $error');
    }
  }

  await scanAndWrite();
  while (!stop.isCompleted) {
    await Future.any<void>([
      Future<void>.delayed(cfg.pollInterval),
      stop.future,
    ]);
    if (stop.isCompleted) break;
    await scanAndWrite();
  }

  for (final subscription in subscriptions) {
    await subscription.cancel();
  }
  _log(cfg, 'daemon stopped');
}

Future<List<OtkenSnapshot>> _scanSnapshots() async {
  final platform = createPlatformService();
  final paths = await platform.listSnapshots();
  final snapshots = <OtkenSnapshot>[];
  for (final path in paths) {
    DateTime? modified;
    try {
      modified = (await Directory(path).stat()).modified;
    } catch (_) {}
    snapshots.add(OtkenSnapshot(path: path, modified: modified));
  }
  return snapshots;
}

Future<Map<String, OtkenSnapshot>> _readIndex(String indexFile) async {
  try {
    final file = File(indexFile);
    if (!await file.exists()) return {};
    final decoded = jsonDecode(await file.readAsString());
    if (decoded is! Map) return {};
    final rawSnapshots = decoded['snapshots'];
    if (rawSnapshots is! List) return {};
    final result = <String, OtkenSnapshot>{};
    for (final raw in rawSnapshots) {
      final snapshot = OtkenSnapshot.fromJson(raw);
      if (snapshot != null) result[snapshot.path] = snapshot;
    }
    return result;
  } catch (_) {
    return {};
  }
}

void _log(OtkenConfig cfg, String message) {
  final line = '[${DateTime.now().toUtc().toIso8601String()}] $message';
  stdout.writeln('Ötken: $message');
  try {
    final file = File(cfg.logFile);
    if (file.existsSync() && file.lengthSync() > 512 * 1024) {
      final lines = file.readAsLinesSync();
      file.writeAsStringSync(
        '${lines.skip(lines.length > 500 ? lines.length - 500 : 0).join('\n')}\n',
        flush: true,
      );
    }
    file.writeAsStringSync('$line\n', mode: FileMode.append, flush: true);
  } catch (_) {}
}
