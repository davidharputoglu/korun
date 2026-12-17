import 'dart:async';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../../../../core/platform/system_helper.dart';

enum NetworkLocationKind { server, share }

class NetworkLocation {
  const NetworkLocation({
    required this.name,
    required this.address,
    required this.kind,
    this.localPath,
  });

  final String name;
  final String address;
  final NetworkLocationKind kind;
  final String? localPath;
}

class NetworkOpenResult {
  const NetworkOpenResult.path(this.path) : server = null;
  const NetworkOpenResult.server(this.server) : path = null;

  final String? path;
  final String? server;
}

class NetworkException implements Exception {
  const NetworkException(
    this.message, {
    this.gvfsMissing = false,
    this.pkexecMissing = false,
  });

  final String message;
  final bool gvfsMissing;
  final bool pkexecMissing;

  @override
  String toString() => message;
}

class _ParsedAddress {
  const _ParsedAddress({
    required this.server,
    this.scheme = 'smb',
    this.userInfo,
    this.share,
    this.subPath = const [],
  });

  final String scheme;
  final String server;
  final String? userInfo;
  final String? share;
  final List<String> subPath;

  bool get isSmb => scheme == 'smb';
}

class NetworkService {
  static const Set<String> _networkSchemes = {
    'smb',
    'ftp',
    'ftps',
    'sftp',
    'dav',
    'davs',
    'webdav',
    'webdavs',
  };

  static bool looksLikeNetworkPath(String raw) {
    final text = raw.trim();
    if (text.isEmpty) return false;
    final lower = text.toLowerCase();
    if (text.startsWith(r'\\') || text.startsWith('//')) return true;
    final colon = lower.indexOf('://');
    if (colon <= 0) return false;
    return _networkSchemes.contains(lower.substring(0, colon));
  }

  Future<List<NetworkLocation>> discover() =>
      Platform.isWindows ? _discoverWindows() : _discoverLinux();

  Future<List<NetworkLocation>> listShares(String server) =>
      Platform.isWindows ? _listSharesWindows(server) : _listSharesLinux(server);

  Future<NetworkOpenResult> open(String input) async {
    final parsed = _parseInput(input);
    if (parsed == null) {
      throw const NetworkException('Invalid network address');
    }
    if (!parsed.isSmb) {
      if (Platform.isWindows) {
        throw const NetworkException(
          'FTP, SFTP and WebDAV are only supported on Linux.',
        );
      }
      return _openSchemeLinux(parsed);
    }
    if (parsed.share == null) {
      return NetworkOpenResult.server(parsed.server);
    }
    return Platform.isWindows ? _openWindows(parsed) : _openLinux(parsed);
  }

  Future<void> installGvfsSmb() async {
    if (!Platform.isLinux) return;
    const script = r'''
set -e
if command -v apt-get >/dev/null 2>&1; then
  DEBIAN_FRONTEND=noninteractive apt-get update -qq
  DEBIAN_FRONTEND=noninteractive apt-get install -y gvfs-backends smbclient
elif command -v dnf >/dev/null 2>&1; then
  dnf install -y gvfs-smb samba-client
elif command -v yum >/dev/null 2>&1; then
  yum install -y gvfs-smb samba-client
elif command -v pacman >/dev/null 2>&1; then
  pacman -Sy --noconfirm gvfs-smb smbclient || pacman -Sy --noconfirm gvfs smbclient
elif command -v zypper >/dev/null 2>&1; then
  zypper --non-interactive install gvfs gvfs-backends smbclient || zypper --non-interactive install gvfs smbclient
elif command -v apk >/dev/null 2>&1; then
  apk add gvfs-smb samba-client
else
  echo "No supported package manager found" >&2
  exit 1
fi
''';
    final result = await SystemHelper.runElevated(
      script,
      timeout: const Duration(seconds: 240),
    );
    if (result == null) {
      throw const NetworkException('pkexec not found', pkexecMissing: true);
    }
    if (result.exitCode != 0) {
      final message = '${result.stderr}\n${result.stdout}'.trim();
      throw NetworkException(
        message.isEmpty ? 'Installation failed' : message,
      );
    }
  }

  Future<String> connect(
    String input, {
    String? username,
    String? password,
  }) async {
    final parsed = _parseInput(input);
    if (parsed == null) {
      throw const NetworkException('Invalid network address');
    }
    final user = username?.trim() ?? '';
    final secret = password ?? '';
    if (!parsed.isSmb) {
      if (Platform.isWindows) {
        throw const NetworkException(
          'FTP, SFTP and WebDAV are only supported on Linux.',
        );
      }
      final openResult =
          await _openSchemeLinux(_withCredentials(parsed, user, secret));
      return openResult.path!;
    }
    if (parsed.share == null) {
      throw const NetworkException('Invalid network address');
    }
    if (Platform.isWindows) {
      if (user.isNotEmpty || secret.isNotEmpty) {
        final sharePath = '\\\\${parsed.server}\\${parsed.share}';
        final arguments = <String>[
          'use',
          sharePath,
          secret,
          if (user.isNotEmpty) '/user:$user',
        ];
        final result = await _run(
          'net',
          arguments,
          timeout: const Duration(seconds: 15),
        );
        if (result != null && result.exitCode != 0) {
          final message = '${result.stdout}${result.stderr}'.trim();
          throw NetworkException(
            message.isEmpty ? 'Connection failed' : message,
          );
        }
      }
      final openResult = await _openWindows(parsed);
      return openResult.path!;
    }
    final openResult = await _openLinux(_withCredentials(parsed, user, secret));
    return openResult.path!;
  }

  _ParsedAddress _withCredentials(
    _ParsedAddress parsed,
    String user,
    String secret,
  ) {
    if (user.isEmpty && secret.isEmpty) return parsed;
    final info = user.isEmpty
        ? parsed.userInfo
        : (secret.isEmpty ? user : '$user:$secret');
    return _ParsedAddress(
      scheme: parsed.scheme,
      server: parsed.server,
      userInfo: info,
      share: parsed.share,
      subPath: parsed.subPath,
    );
  }

  _ParsedAddress? _parseInput(String raw) {
    var text = raw.trim();
    if (text.isEmpty) return null;
    String? userInfo;
    String? server;
    String? share;
    var scheme = 'smb';
    var rest = <String>[];

    final uri = Uri.tryParse(text);
    if (uri != null && uri.hasScheme) {
      final rawScheme = uri.scheme.toLowerCase();
      if (!_networkSchemes.contains(rawScheme)) return null;
      scheme = rawScheme == 'webdav'
          ? 'dav'
          : (rawScheme == 'webdavs' ? 'davs' : rawScheme);
      if (uri.host.isEmpty) return null;
      server = uri.host;
      userInfo = uri.userInfo.isEmpty ? null : uri.userInfo;
      final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
      if (scheme == 'smb') {
        if (segments.isNotEmpty) {
          share = segments.first;
          rest = segments.sublist(1);
        }
      } else {
        rest = segments;
      }
    } else if (text.startsWith(r'\\') || text.startsWith('//')) {
      final parts = text
          .split(RegExp(r'[\\/]+'))
          .where((s) => s.isNotEmpty)
          .toList();
      if (parts.isEmpty) return null;
      server = parts.first;
      if (parts.length > 1) {
        share = parts[1];
        rest = parts.sublist(2);
      }
    } else {
      final normalized = text.replaceAll('\\', '/');
      if (normalized.startsWith('/') ||
          RegExp(r'^[A-Za-z]:').hasMatch(normalized)) {
        return null;
      }
      final parts = normalized.split('/').where((s) => s.isNotEmpty).toList();
      if (parts.isEmpty) return null;
      server = parts.first;
      if (parts.length > 1) {
        share = parts[1];
        rest = parts.sublist(2);
      }
    }
    if (server == null) return null;
    final at = server.indexOf('@');
    if (at >= 0) {
      if (userInfo == null) userInfo = server.substring(0, at);
      server = server.substring(at + 1);
    }
    if (server.isEmpty) return null;
    return _ParsedAddress(
      scheme: scheme,
      server: server,
      userInfo: userInfo,
      share: share,
      subPath: rest,
    );
  }

  String _smbAddress(String server, String share) =>
      Uri(scheme: 'smb', host: server, pathSegments: [share]).toString();

  String _hostOf(String server) {
    final parsed = _parseInput(server);
    if (parsed != null) return parsed.server;
    var text = server.trim().replaceFirst(RegExp(r'^[\\/]+'), '');
    final slash = text.indexOf(RegExp(r'[\\/]'));
    if (slash >= 0) text = text.substring(0, slash);
    final at = text.indexOf('@');
    if (at >= 0) text = text.substring(at + 1);
    return text;
  }

  Future<ProcessResult?> _run(
    String executable,
    List<String> arguments, {
    Duration timeout = const Duration(seconds: 8),
  }) async {
    try {
      final process = await Process.start(executable, arguments);
      final stdoutBuffer = StringBuffer();
      final stderrBuffer = StringBuffer();
      final stdoutDone = process.stdout
          .transform(systemEncoding.decoder)
          .listen(stdoutBuffer.write)
          .asFuture<void>();
      final stderrDone = process.stderr
          .transform(systemEncoding.decoder)
          .listen(stderrBuffer.write)
          .asFuture<void>();
      int code;
      try {
        code = await process.exitCode.timeout(timeout);
      } on TimeoutException {
        process.kill(ProcessSignal.sigkill);
        return null;
      }
      await Future.wait<void>([stdoutDone, stderrDone]).timeout(
        const Duration(seconds: 2),
        onTimeout: () => const [],
      );
      return ProcessResult(
        process.pid,
        code,
        stdoutBuffer.toString(),
        stderrBuffer.toString(),
      );
    } catch (_) {
      return null;
    }
  }

  Future<String?> _findSchemeMount(
    _ParsedAddress parsed,
    Set<String> previous,
  ) async {
    final hostLower = parsed.server.toLowerCase();
    final prefix = '${parsed.scheme}:';
    final candidates = <String>[];
    final fresh = <String>[];
    for (final root in await _gvfsRoots()) {
      try {
        await for (final entity in Directory(root).list(followLinks: false)) {
          if (entity is! Directory) continue;
          final name = p.basename(entity.path);
          if (!name.startsWith(prefix)) continue;
          final host = RegExp(r'(?:^|,)host=([^,]+)')
              .firstMatch(name)
              ?.group(1)
              ?.toLowerCase();
          if (host == hostLower) {
            candidates.add(entity.path);
          } else if (!previous.contains(entity.path)) {
            fresh.add(entity.path);
          }
        }
      } catch (_) {
        // Ignore unreadable GVFS roots.
      }
    }
    if (candidates.isNotEmpty) return candidates.first;
    if (fresh.isNotEmpty) return fresh.first;
    return null;
  }

  Future<Set<String>> _gvfsDirectoryPaths() async {
    final paths = <String>{};
    for (final root in await _gvfsRoots()) {
      try {
        await for (final entity in Directory(root).list(followLinks: false)) {
          if (entity is Directory) paths.add(entity.path);
        }
      } catch (_) {
        // Ignore unreadable GVFS roots.
      }
    }
    return paths;
  }

  Future<NetworkOpenResult> _openSchemeLinux(_ParsedAddress parsed) async {
    final previous = await _gvfsDirectoryPaths();
    var mountPath = await _findSchemeMount(parsed, const <String>{});
    if (mountPath == null) {
      final uri = Uri(
        scheme: parsed.scheme,
        host: parsed.server,
        userInfo: parsed.userInfo ?? '',
        pathSegments: parsed.subPath,
      ).toString();
      final result =
          await _run('gio', ['mount', uri], timeout: const Duration(seconds: 20));
      if (result == null) {
        throw const NetworkException('gio not found', gvfsMissing: true);
      }
      mountPath = await _findSchemeMount(parsed, previous);
      if (mountPath == null) {
        final message = '${result.stderr}'.trim().isNotEmpty
            ? '${result.stderr}'.trim()
            : '${result.stdout}'.trim();
        throw NetworkException(
          message.isEmpty
              ? 'Mount failed: ${parsed.scheme}://${parsed.server}'
              : message,
        );
      }
    }
    final fullPath =
        parsed.subPath.isEmpty ? mountPath : p.joinAll([mountPath, ...parsed.subPath]);
    if (!await Directory(fullPath).exists()) {
      throw NetworkException('Folder not found: $fullPath');
    }
    return NetworkOpenResult.path(fullPath);
  }

  // ---------- Linux (GVFS / SMB) ----------

  Future<List<String>> _gvfsRoots() async {
    final roots = <String>[];
    final runtime = Platform.environment['XDG_RUNTIME_DIR'];
    if (runtime != null && runtime.isNotEmpty) {
      roots.add(p.join(runtime, 'gvfs'));
    }
    try {
      final result = await Process.run('id', ['-u'])
          .timeout(const Duration(seconds: 2));
      final uid = '${result.stdout}'.trim();
      if (result.exitCode == 0 && uid.isNotEmpty) {
        roots.add('/run/user/$uid/gvfs');
      }
    } catch (_) {
      // The uid lookup is best effort.
    }
    final home = Platform.environment['HOME'];
    if (home != null && home.isNotEmpty) roots.add(p.join(home, '.gvfs'));
    final seen = <String>{};
    return roots
        .map(p.normalize)
        .where((root) => seen.add(root) && Directory(root).existsSync())
        .toList();
  }

  Future<List<NetworkLocation>> _mountedShares() async {
    final result = <NetworkLocation>[];
    for (final root in await _gvfsRoots()) {
      try {
        await for (final entity in Directory(root).list(followLinks: false)) {
          if (entity is! Directory) continue;
          final dirName = p.basename(entity.path);
          if (!dirName.startsWith('smb-share')) continue;
          final server =
              RegExp(r'server=([^,]+)').firstMatch(dirName)?.group(1) ?? '';
          final share =
              RegExp(r'share=([^,]+)').firstMatch(dirName)?.group(1) ?? dirName;
          result.add(
            NetworkLocation(
              name: share,
              address: server.isEmpty ? 'smb://' : _smbAddress(server, share),
              kind: NetworkLocationKind.share,
              localPath: entity.path,
            ),
          );
        }
      } catch (_) {
        // Ignore a GVFS folder that cannot be read.
      }
    }
    result.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return result;
  }

  Future<List<NetworkLocation>> _discoverLinux() async {
    final locations = <NetworkLocation>[...await _mountedShares()];
    final servers = <String, String>{};
    final avahi = await _run('avahi-browse', ['-r', '-t', '_smb._tcp']);
    if (avahi != null && avahi.exitCode == 0) {
      for (final line in '${avahi.stdout}'.split('\n')) {
        if (!line.startsWith('=')) continue;
        final parts = line.split(';');
        if (parts.length < 8) continue;
        final device = parts[3].replaceAll(r'\032', ' ');
        final host = parts[6];
        final address = parts[7];
        final ip = InternetAddress.tryParse(address);
        final usable =
            ip != null && ip.type == InternetAddressType.IPv4 ? address : host;
        if (usable.isNotEmpty) {
          servers.putIfAbsent(
            usable,
            () => device.isNotEmpty ? device : usable,
          );
        }
      }
    }
    final sorted = servers.entries.toList()
      ..sort((a, b) => a.value.toLowerCase().compareTo(b.value.toLowerCase()));
    for (final entry in sorted) {
      locations.add(
        NetworkLocation(
          name: entry.value,
          address: entry.key,
          kind: NetworkLocationKind.server,
        ),
      );
    }
    return locations;
  }

  Future<List<NetworkLocation>> _listSharesLinux(String server) async {
    final host = _hostOf(server);
    final shares = <String>{};
    final smbclient = await _run('smbclient', ['-L', host, '-N', '-g']);
    if (smbclient != null && smbclient.exitCode == 0) {
      for (final line in '${smbclient.stdout}'.split('\n')) {
        final parts = line.trim().split('|');
        if (parts.length >= 2 && parts.first == 'Disk') {
          final name = parts[1];
          if (name.isNotEmpty && !name.endsWith(r'$')) shares.add(name);
        }
      }
    }
    if (shares.isEmpty) {
      final gio = await _run('gio', ['list', 'smb://$host']);
      if (gio != null && gio.exitCode == 0) {
        for (final line in '${gio.stdout}'.split('\n')) {
          final trimmed = line.trim();
          if (trimmed.isEmpty) continue;
          if (trimmed.startsWith('smb://')) {
            final uri = Uri.tryParse(trimmed);
            if (uri == null) continue;
            final segments =
                uri.pathSegments.where((s) => s.isNotEmpty).toList();
            if (segments.isNotEmpty && !segments.first.endsWith(r'$')) {
              shares.add(segments.first);
            }
          } else if (!trimmed.contains(' ')) {
            shares.add(trimmed);
          }
        }
      }
    }
    final sorted = shares.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return [
      for (final share in sorted)
        NetworkLocation(
          name: share,
          address: _smbAddress(host, share),
          kind: NetworkLocationKind.share,
        ),
    ];
  }

  Future<NetworkOpenResult> _openLinux(_ParsedAddress parsed) async {
    final host = parsed.server;
    final share = parsed.share!;
    String? mountPath;
    Future<String?> findMount() async {
      for (final location in await _mountedShares()) {
        final address = _parseInput(location.address);
        if (address == null) continue;
        if (address.server.toLowerCase() == host.toLowerCase() &&
            (address.share ?? '').toLowerCase() == share.toLowerCase()) {
          return location.localPath;
        }
      }
      return null;
    }

    mountPath = await findMount();
    if (mountPath == null) {
      final uri = Uri(
        scheme: 'smb',
        host: host,
        userInfo: parsed.userInfo ?? '',
        pathSegments: [share],
      ).toString();
      final result =
          await _run('gio', ['mount', uri], timeout: const Duration(seconds: 20));
      if (result == null) {
        throw const NetworkException('gio not found', gvfsMissing: true);
      }
      mountPath = await findMount();
      if (mountPath == null && parsed.userInfo == null) {
        final guestUri = Uri(
          scheme: 'smb',
          host: host,
          userInfo: 'guest',
          pathSegments: [share],
        ).toString();
        final guestResult =
            await _run('gio', ['mount', guestUri], timeout: const Duration(seconds: 20));
        if (guestResult == null) {
          throw const NetworkException('gio not found', gvfsMissing: true);
        }
        mountPath = await findMount();
        if (mountPath == null) {
          final message = '${guestResult.stderr}'.trim().isNotEmpty
              ? '${guestResult.stderr}'.trim()
              : '${result.stderr}'.trim();
          throw NetworkException(message.isEmpty ? 'Mount failed' : message);
        }
      } else if (mountPath == null) {
        final message = '${result.stderr}'.trim();
        throw NetworkException(message.isEmpty ? 'Mount failed' : message);
      }
    }
    final fullPath = p.joinAll([mountPath, ...parsed.subPath]);
    if (!await Directory(fullPath).exists()) {
      throw NetworkException('Folder not found: $fullPath');
    }
    return NetworkOpenResult.path(fullPath);
  }

  // ---------- Windows (UNC / net view) ----------

  Future<List<NetworkLocation>> _discoverWindows() async {
    final locations = <NetworkLocation>[];
    final use = await _run('net', ['use'], timeout: const Duration(seconds: 5));
    if (use != null && use.exitCode == 0) {
      final regex = RegExp(r'^([A-Za-z]:)\s+(\\\\[^\s]+)', multiLine: true);
      for (final match in regex.allMatches('${use.stdout}')) {
        final drive = match.group(1)!;
        final unc = match.group(2)!;
        if (!locations.any((l) => l.address.toLowerCase() == unc.toLowerCase())) {
          locations.add(
            NetworkLocation(
              name: drive,
              address: unc,
              kind: NetworkLocationKind.share,
              localPath: '$drive\\',
            ),
          );
        }
      }
    }
    final view =
        await _run('net', ['view'], timeout: const Duration(seconds: 8));
    if (view != null && view.exitCode == 0) {
      for (final line in '${view.stdout}'.split('\n')) {
        final trimmed = line.trim();
        if (!trimmed.startsWith(r'\\')) continue;
        final host = trimmed.split(RegExp(r'\s+')).first;
        final name = host.replaceFirst(RegExp(r'^\\\\'), '');
        if (name.isEmpty) continue;
        if (locations.any(
          (l) =>
              l.kind == NetworkLocationKind.server &&
              l.address.toLowerCase() == host.toLowerCase(),
        )) {
          continue;
        }
        locations.add(
          NetworkLocation(
            name: name,
            address: host,
            kind: NetworkLocationKind.server,
          ),
        );
      }
    }
    return locations;
  }

  Future<List<NetworkLocation>> _listSharesWindows(String server) async {
    final host = _hostOf(server);
    final result =
        await _run('net', ['view', '\\\\$host'], timeout: const Duration(seconds: 8));
    final shares = <String>[];
    if (result != null && result.exitCode == 0) {
      var afterSeparator = false;
      for (final rawLine in '${result.stdout}'.split(RegExp(r'\r?\n'))) {
        final trimmed = rawLine.trim();
        if (!afterSeparator) {
          if (RegExp(r'^-{3,}').hasMatch(trimmed)) afterSeparator = true;
          continue;
        }
        if (trimmed.isEmpty) {
          if (shares.isNotEmpty) break;
          continue;
        }
        final lower = trimmed.toLowerCase();
        if (lower.startsWith('the command') ||
            lower.startsWith('la commande') ||
            lower.contains('command completed')) {
          break;
        }
        final name = trimmed.split(RegExp(r'\s+')).first;
        if (name.isEmpty || name.endsWith(r'$')) continue;
        if (!shares.contains(name)) shares.add(name);
      }
    }
    return [
      for (final share in shares)
        NetworkLocation(
          name: share,
          address: '\\\\$host\\$share',
          kind: NetworkLocationKind.share,
        ),
    ];
  }

  Future<NetworkOpenResult> _openWindows(_ParsedAddress parsed) async {
    final host = parsed.server;
    final share = parsed.share!;
    final tail = parsed.subPath.isEmpty ? '' : '\\${parsed.subPath.join('\\')}';
    final path = '\\\\$host\\$share$tail';
    try {
      final exists = await Directory(path)
          .exists()
          .timeout(const Duration(seconds: 6));
      if (!exists) throw NetworkException('Folder not found: $path');
    } on TimeoutException {
      throw NetworkException('Network timeout: $path');
    }
    return NetworkOpenResult.path(path);
  }
}
