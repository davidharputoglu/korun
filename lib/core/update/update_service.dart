import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../app_info.dart';
import '../platform/system_helper.dart';

enum UpdatePackageManager { apt, dnf, zypper, pacman }

class UpdateInfo {
  const UpdateInfo({
    required this.version,
    required this.tag,
    this.assetName,
    this.assetUrl,
    this.checksumsUrl,
    this.packageManager,
  });

  final String version;
  final String tag;
  final String? assetName;
  final String? assetUrl;
  final String? checksumsUrl;
  final UpdatePackageManager? packageManager;

  bool get canSelfInstall =>
      (assetName != null && assetUrl != null) || packageManager != null;
}

class UpdateService {
  UpdateService._();

  static final UpdateService instance = UpdateService._();

  static const Duration _checkInterval = Duration(hours: 24);

  static bool isNewer(String latest, String current) {
    List<int> parts(String value) => value
        .replaceFirst(RegExp(r'^v'), '')
        .split(RegExp(r'[.+-]'))
        .map((part) => int.tryParse(part) ?? 0)
        .toList();
    final a = parts(latest);
    final b = parts(current);
    final length = a.length > b.length ? a.length : b.length;
    for (var i = 0; i < length; i++) {
      final x = i < a.length ? a[i] : 0;
      final y = i < b.length ? b[i] : 0;
      if (x != y) return x > y;
    }
    return false;
  }

  static String? pickAsset(
    Iterable<String> names, {
    required bool windows,
    required bool linux,
    String? appImagePath,
  }) {
    final list = names.toList();
    if (windows) {
      for (final name in list) {
        if (name == 'korun-windows-x64-setup.exe') return name;
      }
      return null;
    }
    if (linux && appImagePath != null && appImagePath.isNotEmpty) {
      for (final name in list) {
        if (name.startsWith('korun-') && name.endsWith('-x86_64.AppImage')) {
          return name;
        }
      }
    }
    return null;
  }

  static UpdatePackageManager? selectPackageManager({
    required bool dpkgInstalled,
    required bool rpmInstalled,
    required bool pacmanInstalled,
    required bool hasDnf,
    required bool hasZypper,
  }) {
    if (dpkgInstalled) return UpdatePackageManager.apt;
    if (rpmInstalled) {
      if (hasDnf) return UpdatePackageManager.dnf;
      if (hasZypper) return UpdatePackageManager.zypper;
      return null;
    }
    if (pacmanInstalled) return UpdatePackageManager.pacman;
    return null;
  }

  static String packageUpdateScript(UpdatePackageManager manager) {
    switch (manager) {
      case UpdatePackageManager.apt:
        return 'export DEBIAN_FRONTEND=noninteractive; '
            'apt-get update && apt-get install -y --only-upgrade korun';
      case UpdatePackageManager.dnf:
        return 'dnf upgrade -y korun';
      case UpdatePackageManager.zypper:
        return 'zypper --non-interactive update korun';
      case UpdatePackageManager.pacman:
        return 'pacman -Syu --noconfirm korun';
    }
  }

  static String? checksumFor(String sums, String assetName) {
    for (final line in const LineSplitter().convert(sums)) {
      final parts = line.trim().split(RegExp(r'\s+'));
      if (parts.length < 2) continue;
      final name = parts[1].replaceFirst(RegExp(r'^\*'), '');
      if (name == assetName) return parts[0];
    }
    return null;
  }

  Future<bool> _packageInstalled(String command, List<String> args) async {
    if (!await SystemHelper.hasCommand(command)) return false;
    try {
      final result = await Process.run(command, args)
          .timeout(const Duration(seconds: 5));
      return result.exitCode == 0;
    } catch (_) {
      return false;
    }
  }

  Future<UpdatePackageManager?> detectPackageManager() async {
    if (!Platform.isLinux) return null;
    final appImage = Platform.environment['APPIMAGE'];
    if (appImage != null && appImage.isNotEmpty) return null;
    final dpkgInstalled = await _packageInstalled('dpkg', ['-s', 'korun']);
    if (dpkgInstalled) return UpdatePackageManager.apt;
    final rpmInstalled = await _packageInstalled('rpm', ['-q', 'korun']);
    final pacmanInstalled = rpmInstalled
        ? false
        : await _packageInstalled('pacman', ['-Q', 'korun']);
    return selectPackageManager(
      dpkgInstalled: dpkgInstalled,
      rpmInstalled: rpmInstalled,
      pacmanInstalled: pacmanInstalled,
      hasDnf: rpmInstalled && await SystemHelper.hasCommand('dnf'),
      hasZypper: rpmInstalled && await SystemHelper.hasCommand('zypper'),
    );
  }

  Future<UpdateInfo?> checkForUpdate() async {
    final client = HttpClient()
      ..userAgent = 'KorunApp/${AppInfo.version}'
      ..connectionTimeout = const Duration(seconds: 15);
    try {
      final req = await client.getUrl(
        Uri.parse('https://api.github.com/repos/${AppInfo.repo}/releases/latest'),
      );
      req.headers.set(HttpHeaders.acceptHeader, 'application/vnd.github+json');
      final res = await req.close();
      if (res.statusCode != 200) {
        await res.drain<void>();
        throw HttpException('GitHub API HTTP ${res.statusCode}');
      }
      final data = jsonDecode(await res.transform(utf8.decoder).join());
      if (data is! Map<String, dynamic>) return null;
      final tag = (data['tag_name'] ?? '').toString();
      final version = tag.replaceFirst(RegExp(r'^v'), '');
      if (version.isEmpty || !isNewer(version, AppInfo.version)) return null;
      final assets = <String, String>{};
      for (final item in (data['assets'] as List<dynamic>? ?? const [])) {
        if (item is! Map<String, dynamic>) continue;
        final name = item['name']?.toString();
        final url = item['browser_download_url']?.toString();
        if (name != null && url != null) assets[name] = url;
      }
      final assetName = pickAsset(
        assets.keys,
        windows: Platform.isWindows,
        linux: Platform.isLinux,
        appImagePath: Platform.environment['APPIMAGE'],
      );
      final packageManager =
          assetName == null ? await detectPackageManager() : null;
      return UpdateInfo(
        version: version,
        tag: tag,
        assetName: assetName,
        assetUrl: assetName == null ? null : assets[assetName],
        checksumsUrl: assets['SHA256SUMS'],
        packageManager: packageManager,
      );
    } finally {
      client.close(force: true);
    }
  }

  Future<String?> runAutoUpdateIfDue() async {
    final prefs = await SharedPreferences.getInstance();
    final now = DateTime.now().millisecondsSinceEpoch;
    final last = prefs.getInt('lastAutoUpdateCheck') ?? 0;
    if (now - last < _checkInterval.inMilliseconds) return null;
    try {
      final info = await checkForUpdate();
      await prefs.setInt('lastAutoUpdateCheck', now);
      if (info == null || !info.canSelfInstall) return null;
      await downloadAndInstall(info);
      return info.version;
    } catch (_) {
      return null;
    }
  }

  Future<void> downloadAndInstall(
    UpdateInfo info, {
    void Function(double progress)? onProgress,
  }) async {
    if (info.packageManager != null && Platform.isLinux) {
      onProgress?.call(0);
      final script = packageUpdateScript(info.packageManager!);
      final result = await SystemHelper.runElevated(
        script,
        timeout: const Duration(minutes: 5),
      );
      if (result == null) {
        throw StateError('pkexec is not available');
      }
      if (result.exitCode != 0) {
        final message = '${result.stderr}\n${result.stdout}'.trim();
        throw ProcessException(
          info.packageManager!.name,
          const [],
          message.isEmpty ? 'Package update failed' : message,
        );
      }
      onProgress?.call(1);
      return;
    }
    final assetName = info.assetName;
    final assetUrl = info.assetUrl;
    if (assetName == null || assetUrl == null) {
      throw StateError('This installation cannot update itself');
    }
    final tempDir = await Directory.systemTemp.createTemp('korun-update-');
    final file = await _download(Uri.parse(assetUrl), assetName, tempDir, onProgress);
    if (info.checksumsUrl != null) {
      final sums = await _fetchText(Uri.parse(info.checksumsUrl!));
      final expected = checksumFor(sums, assetName);
      if (expected == null) {
        throw StateError('Checksum missing for $assetName');
      }
      final actual = await _sha256(file);
      if (actual.toLowerCase() != expected.toLowerCase()) {
        throw StateError('Checksum mismatch for $assetName');
      }
    }
    if (Platform.isWindows) {
      final result = await Process.run(file.path, [
        '/VERYSILENT',
        '/SUPPRESSMSGBOXES',
        '/NORESTART',
        '/CLOSEAPPLICATIONS',
      ]);
      if (result.exitCode != 0) {
        throw ProcessException(file.path, const [], 'Installer exit ${result.exitCode}');
      }
      return;
    }
    if (Platform.isLinux) {
      final target = Platform.environment['APPIMAGE'];
      if (target == null || target.isEmpty) {
        throw UnsupportedError('Only AppImage installations can update themselves');
      }
      final staged = File('$target.update');
      await file.copy(staged.path);
      final chmod = await Process.run('chmod', ['755', staged.path]);
      if (chmod.exitCode != 0) {
        throw ProcessException('chmod', ['755', staged.path], 'chmod exit ${chmod.exitCode}');
      }
      await staged.rename(target);
      return;
    }
    throw UnsupportedError('Unsupported platform');
  }

  Future<File> _download(
    Uri uri,
    String assetName,
    Directory dir,
    void Function(double progress)? onProgress,
  ) async {
    final client = HttpClient()
      ..userAgent = 'KorunApp/${AppInfo.version}'
      ..connectionTimeout = const Duration(seconds: 20);
    try {
      final req = await client.getUrl(uri);
      final res = await req.close();
      if (res.statusCode != 200) {
        await res.drain<void>();
        throw HttpException('Download HTTP ${res.statusCode}');
      }
      final file = File('${dir.path}/$assetName');
      final sink = file.openWrite();
      final total = res.contentLength;
      var received = 0;
      try {
        await for (final chunk in res) {
          sink.add(chunk);
          received += chunk.length;
          if (total > 0) onProgress?.call(received / total);
        }
      } finally {
        await sink.close();
      }
      return file;
    } finally {
      client.close(force: true);
    }
  }

  Future<String> _fetchText(Uri uri) async {
    final client = HttpClient()
      ..userAgent = 'KorunApp/${AppInfo.version}'
      ..connectionTimeout = const Duration(seconds: 15);
    try {
      final req = await client.getUrl(uri);
      final res = await req.close();
      if (res.statusCode != 200) {
        await res.drain<void>();
        throw HttpException('HTTP ${res.statusCode}');
      }
      return await res.transform(utf8.decoder).join();
    } finally {
      client.close(force: true);
    }
  }

  Future<String> _sha256(File file) async {
    final digest = await sha256.bind(file.openRead()).first;
    return digest.toString();
  }
}
