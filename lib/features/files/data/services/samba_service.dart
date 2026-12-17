import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../../../../core/platform/system_helper.dart';

class SambaShare {
  const SambaShare({
    required this.name,
    required this.path,
    required this.readOnly,
    this.guest = true,
    this.user,
  });

  final String name;
  final String path;
  final bool readOnly;
  final bool guest;
  final String? user;
}

class SambaException implements Exception {
  const SambaException(
    this.message, {
    this.notInstalled = false,
    this.pkexecMissing = false,
  });

  final String message;
  final bool notInstalled;
  final bool pkexecMissing;

  @override
  String toString() => message;
}

class SambaService {
  static const shareConfigPath = '/etc/samba/korun-shares.conf';
  static const smbConfPath = '/etc/samba/smb.conf';

  static String sanitizeShareName(String raw) {
    var name = raw.trim().replaceAll(RegExp(r'[\[\]/\\\r\n]'), '');
    name = name.replaceAll(RegExp(r'\s+'), ' ');
    if (name.length > 40) name = name.substring(0, 40).trim();
    return name;
  }

  static List<SambaShare> parseConfig(String content) {
    final shares = <SambaShare>[];
    String? currentName;
    String? currentPath;
    var readOnly = true;
    var guest = true;
    String? user;
    void flush() {
      final name = currentName;
      final path = currentPath;
      if (name != null && path != null && path.isNotEmpty) {
        shares.add(
          SambaShare(
            name: name,
            path: path,
            readOnly: readOnly,
            guest: guest,
            user: user,
          ),
        );
      }
      currentName = null;
      currentPath = null;
      readOnly = true;
      guest = true;
      user = null;
    }

    for (final line in content.split(RegExp(r'\r?\n'))) {
      final trimmed = line.trim();
      if (trimmed.isEmpty || trimmed.startsWith('#') || trimmed.startsWith(';')) {
        continue;
      }
      if (trimmed.startsWith('[') && trimmed.endsWith(']')) {
        flush();
        currentName = trimmed.substring(1, trimmed.length - 1).trim();
        continue;
      }
      if (currentName == null) continue;
      final separator = trimmed.indexOf('=');
      if (separator < 0) continue;
      final key = trimmed.substring(0, separator).trim().toLowerCase();
      final value = trimmed.substring(separator + 1).trim();
      if (key == 'path') {
        currentPath = value;
      } else if (key == 'read only') {
        final lower = value.toLowerCase();
        readOnly = !(lower == 'no' || lower == 'false' || lower == '0');
      } else if (key == 'guest ok' || key == 'public' || key == 'guest only') {
        final lower = value.toLowerCase();
        guest = lower == 'yes' || lower == 'true' || lower == '1';
      } else if (key == 'valid users') {
        final first = value.split(RegExp(r'[\s,]+')).firstWhere(
              (part) => part.isNotEmpty,
              orElse: () => '',
            );
        user = first.isEmpty ? null : first.replaceAll('"', '');
      }
    }
    flush();
    return shares;
  }

  Future<bool> isInstalled() async {
    if (Platform.isWindows) return true;
    if (await SystemHelper.hasCommand('smbd')) return true;
    return File('/usr/sbin/smbd').existsSync() ||
        File('/usr/bin/smbd').existsSync();
  }

  Future<List<SambaShare>> listShares() async {
    if (Platform.isWindows) return _listSharesWindows();
    try {
      final file = File(shareConfigPath);
      if (!await file.exists()) return const [];
      return parseConfig(await file.readAsString());
    } on FileSystemException {
      return const [];
    }
  }

  Future<void> installSamba() async {
    if (!Platform.isLinux) {
      throw const SambaException('Samba sharing is only supported on Linux.');
    }
    const script = r'''
set -e
if command -v apt-get >/dev/null 2>&1; then
  DEBIAN_FRONTEND=noninteractive apt-get update -qq
  DEBIAN_FRONTEND=noninteractive apt-get install -y samba
elif command -v dnf >/dev/null 2>&1; then
  dnf install -y samba
elif command -v yum >/dev/null 2>&1; then
  yum install -y samba
elif command -v pacman >/dev/null 2>&1; then
  pacman -Sy --noconfirm samba
elif command -v zypper >/dev/null 2>&1; then
  zypper --non-interactive install samba
elif command -v apk >/dev/null 2>&1; then
  apk add samba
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
      throw const SambaException('pkexec not found', pkexecMissing: true);
    }
    if (result.exitCode != 0) {
      throw SambaException(_resultMessage(result));
    }
  }

  Future<void> addShare(
    String folderPath, {
    required String name,
    required bool readOnly,
    bool guest = true,
    String? username,
    String? password,
  }) async {
    if (!Platform.isLinux && !Platform.isWindows) {
      throw const SambaException('Samba sharing is only supported on Linux and Windows.');
    }
    final cleanName = sanitizeShareName(name);
    if (cleanName.isEmpty || cleanName.toLowerCase() == 'global') {
      throw const SambaException('Invalid share name');
    }
    if (folderPath.contains('\n') || folderPath.contains('\r')) {
      throw const SambaException('Invalid folder path');
    }
    if (!await Directory(folderPath).exists()) {
      throw const SambaException('Folder not found');
    }
    final cleanUser = username?.trim() ?? '';
    final secret = password ?? '';
    if (!guest) {
      if (cleanUser.isEmpty ||
          !RegExp(r'^[A-Za-z0-9._-]+$').hasMatch(cleanUser)) {
        throw const SambaException('Invalid Samba username');
      }
      if (Platform.isLinux && secret.isEmpty) {
        throw const SambaException('A password is required');
      }
    }
    if (!await isInstalled()) {
      throw const SambaException('Samba is not installed', notInstalled: true);
    }
    if (Platform.isWindows) {
      await _addShareWindows(
        folderPath,
        name: cleanName,
        readOnly: readOnly,
        username: cleanUser,
      );
      return;
    }
    final shares = [...await listShares()];
    shares.removeWhere(
      (share) => share.name.toLowerCase() == cleanName.toLowerCase(),
    );
    shares.add(
      SambaShare(
        name: cleanName,
        path: p.normalize(folderPath),
        readOnly: readOnly,
        guest: guest,
        user: guest ? null : cleanUser,
      ),
    );
    await _apply(
      shares,
      writeAccess: !readOnly,
      authUser: guest ? null : cleanUser,
      authPassword: guest ? null : secret,
    );
  }

  Future<void> removeShare(String name) async {
    if (!Platform.isLinux && !Platform.isWindows) {
      throw const SambaException('Samba sharing is only supported on Linux and Windows.');
    }
    if (Platform.isWindows) {
      await _removeShareWindows(name);
      return;
    }
    final shares = [...await listShares()];
    shares.removeWhere(
      (share) => share.name.toLowerCase() == name.toLowerCase(),
    );
    await _apply(shares, writeAccess: false);
  }

  Future<String> _currentUser() async {
    final envUser = Platform.environment['USER'];
    if (envUser != null &&
        envUser.isNotEmpty &&
        RegExp(r'^[A-Za-z0-9._-]+$').hasMatch(envUser)) {
      return envUser;
    }
    try {
      final result = await Process.run('id', ['-un'])
          .timeout(const Duration(seconds: 2));
      final name = '${result.stdout}'.trim();
      if (name.isNotEmpty && RegExp(r'^[A-Za-z0-9._-]+$').hasMatch(name)) {
        return name;
      }
    } catch (_) {
      // Fall back to nobody if the user cannot be determined.
    }
    return 'nobody';
  }

  static String _shellQuote(String value) =>
      "'${value.replaceAll("'", "'\\''")}'";

  String _renderConfig(List<SambaShare> shares, String user) {
    final buffer = StringBuffer('# Managed by Körün\n');
    for (final share in shares) {
      buffer.writeln('[${share.name}]');
      buffer.writeln('   path = ${share.path}');
      buffer.writeln('   browseable = yes');
      buffer.writeln('   read only = ${share.readOnly ? 'yes' : 'no'}');
      if (share.guest) {
        buffer.writeln('   guest ok = yes');
      } else {
        final validUser = share.user ?? user;
        buffer.writeln('   guest ok = no');
        buffer.writeln('   valid users = $validUser');
      }
      buffer.writeln('   force user = $user');
      buffer.writeln('   create mask = 0664');
      buffer.writeln('   directory mask = 0775');
      buffer.writeln();
    }
    return buffer.toString();
  }

  Future<void> _apply(
    List<SambaShare> shares, {
    required bool writeAccess,
    String? authUser,
    String? authPassword,
  }) async {
    final user = await _currentUser();
    final content = _renderConfig(shares, user);
    final payload = base64.encode(utf8.encode(content));
    final selinuxBoolean = writeAccess ? 'samba_export_all_rw' : 'samba_export_all_ro';
    var authSetup = '';
    if (authUser != null) {
      authSetup = r"""
SMB_USER=__USER__
SMB_PASS=__PASS__
if command -v smbpasswd >/dev/null 2>&1; then
  printf '%s\n%s\n' "$SMB_PASS" "$SMB_PASS" | smbpasswd -s -a "$SMB_USER" >/dev/null
  smbpasswd -e "$SMB_USER" >/dev/null
else
  echo "smbpasswd not found" >&2
  exit 1
fi
"""
          .replaceAll('__USER__', _shellQuote(authUser))
          .replaceAll('__PASS__', _shellQuote(authPassword ?? ''));
    }
    var script = r"""
set -e
SHARE_CONF=/etc/samba/korun-shares.conf
SMB_CONF=/etc/samba/smb.conf
mkdir -p /etc/samba
printf '%s' '__PAYLOAD__' | base64 -d > "$SHARE_CONF"
__AUTH_SETUP__
if [ ! -f "$SMB_CONF" ]; then
  printf '[global]\n   workgroup = WORKGROUP\n   server string = Korun\n   map to guest = Bad User\n   usershare allow guests = yes\n   include = /etc/samba/korun-shares.conf\n' > "$SMB_CONF"
else
  if ! grep -Eq '^[[:space:]]*include[[:space:]]*=[[:space:]]*/etc/samba/korun-shares.conf' "$SMB_CONF"; then
    if grep -Eq '^[[:space:]]*\[global\]' "$SMB_CONF"; then
      sed -i '/^[[:space:]]*\[global\]/a\   include = /etc/samba/korun-shares.conf' "$SMB_CONF"
    else
      printf '\n[global]\n   include = /etc/samba/korun-shares.conf\n' >> "$SMB_CONF"
    fi
  fi
  if ! grep -Eiq '^[[:space:]]*map to guest[[:space:]]*=' "$SMB_CONF"; then
    if grep -Eq '^[[:space:]]*\[global\]' "$SMB_CONF"; then
      sed -i '/^[[:space:]]*\[global\]/a\   map to guest = Bad User' "$SMB_CONF"
    fi
  fi
fi
if command -v testparm >/dev/null 2>&1; then
  if ! testparm -s >/dev/null 2>&1; then
    echo "Invalid Samba configuration" >&2
    exit 1
  fi
fi
if [ -d /run/systemd/system ] && command -v systemctl >/dev/null 2>&1; then
  systemctl enable --now smbd >/dev/null 2>&1 || systemctl enable --now smb >/dev/null 2>&1 || true
  systemctl reload-or-restart smbd >/dev/null 2>&1 || systemctl reload-or-restart smb >/dev/null 2>&1 || true
  if ! systemctl is-active --quiet smbd && ! systemctl is-active --quiet smb; then
    echo "Samba service is not running. Check: systemctl status smbd" >&2
    exit 1
  fi
elif command -v service >/dev/null 2>&1; then
  service smbd restart >/dev/null 2>&1 || service smb restart >/dev/null 2>&1 || true
  if ! pgrep -x smbd >/dev/null 2>&1; then
    echo "Samba service is not running. Check: service smbd status" >&2
    exit 1
  fi
else
  if ! pgrep -x smbd >/dev/null 2>&1; then
    echo "Samba service is not running" >&2
    exit 1
  fi
fi
if command -v ufw >/dev/null 2>&1; then
  if ! ufw allow samba >/dev/null 2>&1; then
    ufw allow 445/tcp >/dev/null 2>&1 || true
    ufw allow 139/tcp >/dev/null 2>&1 || true
  fi
fi
if command -v firewall-cmd >/dev/null 2>&1; then
  firewall-cmd --permanent --add-service=samba >/dev/null 2>&1 || true
  firewall-cmd --reload >/dev/null 2>&1 || true
fi
if command -v getenforce >/dev/null 2>&1 && [ "$(getenforce)" = "Enforcing" ] && command -v setsebool >/dev/null 2>&1; then
  setsebool -P __SELINUX__ on >/dev/null 2>&1 || true
fi
"""
        .replaceAll('__PAYLOAD__', payload)
        .replaceAll('__AUTH_SETUP__', authSetup)
        .replaceAll('__SELINUX__', selinuxBoolean);
    final result = await SystemHelper.runElevated(
      script,
      timeout: const Duration(seconds: 90),
    );
    if (result == null) {
      throw const SambaException('pkexec not found', pkexecMissing: true);
    }
    if (result.exitCode != 0) {
      throw SambaException(_resultMessage(result));
    }
  }

  // ---------- Windows SMB sharing ----------

  static String _psQuote(String value) => "'${value.replaceAll("'", "''")}'";

  Future<void> _addShareWindows(
    String folderPath, {
    required String name,
    required bool readOnly,
    required String username,
  }) async {
    final principal = username.isEmpty ? 'Everyone' : username;
    var body = r"""
if (Get-SmbShare -Name __NAME__ -ErrorAction SilentlyContinue) {
  Remove-SmbShare -Name __NAME__ -Force -Confirm:$false
}
$params = @{
  Name = __NAME__
  Path = __PATH__
  Description = 'Korun'
}
if (__READONLY__) {
  $params.ReadAccess = @(__PRINCIPAL__)
} else {
  $params.FullAccess = @(__PRINCIPAL__)
}
New-SmbShare @params | Out-Null
""";
    body = body
        .replaceAll('__NAME__', _psQuote(name))
        .replaceAll('__PATH__', _psQuote(p.normalize(folderPath)))
        .replaceAll('__PRINCIPAL__', _psQuote(principal))
        .replaceAll('__READONLY__', readOnly ? r'$true' : r'$false');
    final result = await _runWindowsElevated(body, const Duration(seconds: 90));
    if (result.exitCode != 0) {
      throw SambaException(result.message.isEmpty
          ? 'Samba command failed'
          : result.message);
    }
  }

  Future<void> _removeShareWindows(String name) async {
    var body = r"""
if (Get-SmbShare -Name __NAME__ -ErrorAction SilentlyContinue) {
  Remove-SmbShare -Name __NAME__ -Force -Confirm:$false
}
""";
    body = body.replaceAll('__NAME__', _psQuote(name));
    final result = await _runWindowsElevated(body, const Duration(seconds: 60));
    if (result.exitCode != 0) {
      throw SambaException(result.message.isEmpty
          ? 'Samba command failed'
          : result.message);
    }
  }

  Future<List<SambaShare>> _listSharesWindows() async {
    const script = r"""
$shares = Get-SmbShare -ErrorAction SilentlyContinue | Where-Object { $_.Description -eq 'Korun' } | ForEach-Object {
  $readOnly = $true
  try {
    $access = Get-SmbShareAccess -Name $_.Name -ErrorAction Stop
    $hasWrite = $access | Where-Object { $_.AccessControlType -eq 'Allow' -and ($_.AccessRight -eq 'Full' -or $_.AccessRight -eq 'Change') }
    if ($hasWrite) { $readOnly = $false }
  } catch {}
  [pscustomobject]@{ name = $_.Name; path = $_.Path; readOnly = $readOnly }
}
if ($null -eq $shares) { '' } else { $shares | ConvertTo-Json -Compress }
""";
    try {
      final result = await Process.run(
        'powershell',
        ['-NoProfile', '-NonInteractive', '-Command', script],
      ).timeout(const Duration(seconds: 15));
      if (result.exitCode != 0) return const [];
      final raw = '${result.stdout}'.trim();
      if (raw.isEmpty) return const [];
      final decoded = jsonDecode(raw);
      final items = decoded is List ? decoded : [decoded];
      final shares = <SambaShare>[];
      for (final item in items) {
        if (item is! Map) continue;
        final name = '${item['name'] ?? item['Name'] ?? ''}'.trim();
        final path = '${item['path'] ?? item['Path'] ?? ''}'.trim();
        if (name.isEmpty || path.isEmpty) continue;
        final readOnlyValue = item['readOnly'] ?? item['ReadOnly'];
        shares.add(
          SambaShare(
            name: name,
            path: path,
            readOnly: readOnlyValue is bool ? readOnlyValue : true,
          ),
        );
      }
      return shares;
    } catch (_) {
      return const [];
    }
  }

  Future<({int exitCode, String message})> _runWindowsElevated(
    String body,
    Duration timeout,
  ) async {
    Directory? tmp;
    try {
      tmp = await Directory.systemTemp.createTemp('korun-samba-');
      final scriptFile = File(p.join(tmp.path, 'share.ps1'));
      final wrapperFile = File(p.join(tmp.path, 'run.ps1'));
      final errFile = File(p.join(tmp.path, 'error.txt'));
      final errPath = errFile.path.replaceAll("'", "''");
      var scriptContent = r"""
$ErrorActionPreference = 'Stop'
try {
__BODY__
} catch {
  $_ | Out-String | Set-Content -Path '__ERR__' -Encoding utf8
  exit 1
}
""";
      scriptContent = scriptContent
          .replaceAll('__BODY__', body)
          .replaceAll('__ERR__', errPath);
      await scriptFile.writeAsString(scriptContent);
      final argLine =
          '-NoProfile -ExecutionPolicy Bypass -File "${scriptFile.path.replaceAll('"', '\\"')}"';
      var wrapperContent = r"""
$ErrorActionPreference = 'Stop'
try {
  $p = Start-Process -FilePath 'powershell.exe' -Verb RunAs -Wait -PassThru -ArgumentList __ARGS__
  if ($p.ExitCode -ne 0) {
    if (Test-Path '__ERR__') {
      [Console]::Error.WriteLine((Get-Content -Raw -Path '__ERR__'))
    }
    exit 1
  }
} catch {
  [Console]::Error.WriteLine($_)
  exit 1
}
""";
      wrapperContent = wrapperContent
          .replaceAll('__ARGS__', _psQuote(argLine))
          .replaceAll('__ERR__', errPath);
      await wrapperFile.writeAsString(wrapperContent);
      final result = await Process.run(
        'powershell',
        ['-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', wrapperFile.path],
      ).timeout(timeout);
      final message = '${result.stderr}\n${result.stdout}'.trim();
      if (result.exitCode != 0 && message.isEmpty && await errFile.exists()) {
        return (
          exitCode: result.exitCode,
          message: (await errFile.readAsString()).trim(),
        );
      }
      return (exitCode: result.exitCode, message: message);
    } catch (error) {
      return (exitCode: 1, message: '$error');
    } finally {
      try {
        if (tmp != null && await tmp.exists()) await tmp.delete(recursive: true);
      } catch (_) {
        // Temporary file cleanup is best effort.
      }
    }
  }

  String _resultMessage(ElevatedRunResult result) {
    final message = '${result.stderr}\n${result.stdout}'.trim();
    return message.isEmpty ? 'Samba command failed' : message;
  }
}
