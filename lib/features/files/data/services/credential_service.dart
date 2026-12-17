import 'dart:convert';
import 'dart:io';

import 'package:shared_preferences/shared_preferences.dart';

/// Stores connection passwords outside of SharedPreferences.
///
/// Linux uses the Secret Service (secret-tool). Windows uses DPAPI through
/// PowerShell and a per-user file under %APPDATA%.
class CredentialService {
  static bool _usableAsFileName(String value) =>
      RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(value);

  static String _fileNameForKey(String key) {
    final encoded = base64Url.encode(utf8.encode(key)).replaceAll('=', '');
    return _usableAsFileName(encoded) ? encoded : 'credential';
  }

  static Future<bool> save(String key, String secret) async {
    if (Platform.isLinux) return _saveLinux(key, secret);
    if (Platform.isWindows) return _saveWindows(key, secret);
    return false;
  }

  static Future<String?> read(String key) async {
    if (Platform.isLinux) return _readLinux(key);
    if (Platform.isWindows) return _readWindows(key);
    return null;
  }

  static Future<void> delete(String key) async {
    if (Platform.isLinux) {
      await _runQuiet('secret-tool', ['clear', 'service', 'korun', 'key', key]);
    } else if (Platform.isWindows) {
      try {
        final file = _windowsCredentialFile(key);
        if (await file.exists()) await file.delete();
      } catch (_) {
        // A missing or locked credential file is treated as absent.
      }
    }
  }

  static Future<bool> _saveLinux(String key, String secret) async {
    try {
      final process = await Process.start(
        'secret-tool',
        ['store', '--label=Körün', 'service', 'korun', 'key', key],
      );
      process.stdin.write(secret);
      await process.stdin.close();
      final outDone = process.stdout.drain<void>();
      final errDone = process.stderr.drain<void>();
      final code = await process.exitCode;
      await Future.wait<void>([outDone, errDone]);
      return code == 0;
    } catch (_) {
      return false;
    }
  }

  static Future<String?> _readLinux(String key) async {
    try {
      final result = await Process.run(
        'secret-tool',
        ['lookup', 'service', 'korun', 'key', key],
      ).timeout(const Duration(seconds: 8));
      if (result.exitCode != 0) return null;
      var value = '${result.stdout}';
      if (value.endsWith('\r\n')) {
        value = value.substring(0, value.length - 2);
      } else if (value.endsWith('\n')) {
        value = value.substring(0, value.length - 1);
      }
      return value;
    } catch (_) {
      return null;
    }
  }

  static Future<void> _runQuiet(String exe, List<String> args) async {
    try {
      await Process.run(exe, args).timeout(const Duration(seconds: 8));
    } catch (_) {
      // Best effort cleanup.
    }
  }

  static File _windowsCredentialFile(String key) {
    final appData = Platform.environment['APPDATA'] ??
        Platform.environment['USERPROFILE'] ??
        Directory.systemTemp.path;
    final dir = Directory('$appData${Platform.pathSeparator}Korun${Platform.pathSeparator}credentials');
    return File('${dir.path}${Platform.pathSeparator}${_fileNameForKey(key)}.txt');
  }

  static Future<bool> _saveWindows(String key, String secret) async {
    try {
      final file = _windowsCredentialFile(key);
      await file.parent.create(recursive: true);
      final encoded = base64.encode(utf8.encode(secret));
      final script = '''
\$ErrorActionPreference = 'Stop'
\$plain = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String(\$env:KORUN_SECRET_B64))
\$enc = ConvertTo-SecureString -String \$plain -AsPlainText -Force | ConvertFrom-SecureString
[IO.File]::WriteAllText(\$env:KORUN_SECRET_FILE, \$enc)
''';
      final process = await Process.start(
        'powershell',
        ['-NoProfile', '-NonInteractive', '-Command', script],
        environment: {
          'KORUN_SECRET_B64': encoded,
          'KORUN_SECRET_FILE': file.path,
        },
      );
      final outDone = process.stdout.drain<void>();
      final errDone = process.stderr.drain<void>();
      final code = await process.exitCode;
      await Future.wait<void>([outDone, errDone]);
      return code == 0;
    } catch (_) {
      return false;
    }
  }

  static Future<String?> _readWindows(String key) async {
    try {
      final file = _windowsCredentialFile(key);
      if (!await file.exists()) return null;
      final script = '''
\$ErrorActionPreference = 'Stop'
\$enc = [IO.File]::ReadAllText(\$env:KORUN_SECRET_FILE)
\$sec = ConvertTo-SecureString -String \$enc
\$bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR(\$sec)
try {
  \$plain = [Runtime.InteropServices.Marshal]::PtrToStringAuto(\$bstr)
  [Console]::OutputEncoding = [Text.Encoding]::UTF8
  [Console]::Out.Write(\$plain)
} finally {
  [Runtime.InteropServices.Marshal]::ZeroFreeBSTR(\$bstr)
}
''';
      final process = await Process.start(
        'powershell',
        ['-NoProfile', '-NonInteractive', '-Command', script],
        environment: {'KORUN_SECRET_FILE': file.path},
      );
      final out = await process.stdout.transform(utf8.decoder).join();
      await process.stderr.drain<void>();
      final code = await process.exitCode;
      return code == 0 ? out : null;
    } catch (_) {
      return null;
    }
  }
}

class SavedConnection {
  const SavedConnection({
    required this.name,
    required this.address,
    this.username = '',
    this.savePassword = true,
  });

  final String name;
  final String address;
  final String username;
  final bool savePassword;

  Map<String, dynamic> toJson() => {
        'name': name,
        'address': address,
        'username': username,
        'savePassword': savePassword,
      };

  static SavedConnection? fromJson(Object? value) {
    if (value is! Map) return null;
    final name = value['name'];
    final address = value['address'];
    if (name is! String || address is! String) return null;
    if (name.trim().isEmpty || address.trim().isEmpty) return null;
    return SavedConnection(
      name: name,
      address: address,
      username: value['username'] is String ? value['username'] as String : '',
      savePassword: value['savePassword'] is bool
          ? value['savePassword'] as bool
          : true,
    );
  }
}

class SavedConnectionService {
  static const _prefsKey = 'savedConnections';

  static String _credentialKey(SavedConnection connection) =>
      '${connection.name}|${connection.address}|${connection.username}';

  Future<List<SavedConnection>> list() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(_prefsKey) ?? const [];
    final result = <SavedConnection>[];
    for (final entry in raw) {
      try {
        final parsed = SavedConnection.fromJson(jsonDecode(entry));
        if (parsed != null) result.add(parsed);
      } catch (_) {
        // Ignore a corrupt entry and keep the valid ones.
      }
    }
    return result;
  }

  Future<void> save(SavedConnection connection, String password) async {
    final prefs = await SharedPreferences.getInstance();
    final connections = await list();
    connections.removeWhere((item) => item.name == connection.name);
    connections.add(connection);
    await prefs.setStringList(
      _prefsKey,
      connections.map((item) => jsonEncode(item.toJson())).toList(),
    );
    if (connection.savePassword && password.isNotEmpty) {
      await CredentialService.save(_credentialKey(connection), password);
    } else {
      await CredentialService.delete(_credentialKey(connection));
    }
  }

  Future<String?> passwordFor(SavedConnection connection) async {
    if (!connection.savePassword) return null;
    return CredentialService.read(_credentialKey(connection));
  }

  Future<void> remove(String name) async {
    final prefs = await SharedPreferences.getInstance();
    final connections = await list();
    final removed = connections.where((item) => item.name == name).toList();
    connections.removeWhere((item) => item.name == name);
    for (final item in removed) {
      await CredentialService.delete(_credentialKey(item));
    }
    await prefs.setStringList(
      _prefsKey,
      connections.map((item) => jsonEncode(item.toJson())).toList(),
    );
  }
}
