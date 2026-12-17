import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../../../../core/platform/system_helper.dart';

class SambaShare {
  const SambaShare({
    required this.name,
    required this.path,
    required this.readOnly,
  });

  final String name;
  final String path;
  final bool readOnly;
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
    void flush() {
      final name = currentName;
      final path = currentPath;
      if (name != null && path != null && path.isNotEmpty) {
        shares.add(
          SambaShare(name: name, path: path, readOnly: readOnly),
        );
      }
      currentName = null;
      currentPath = null;
      readOnly = true;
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
      }
    }
    flush();
    return shares;
  }

  Future<bool> isInstalled() async {
    if (await SystemHelper.hasCommand('smbd')) return true;
    return File('/usr/sbin/smbd').existsSync() ||
        File('/usr/bin/smbd').existsSync();
  }

  Future<List<SambaShare>> listShares() async {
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
  }) async {
    if (!Platform.isLinux) {
      throw const SambaException('Samba sharing is only supported on Linux.');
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
    if (!await isInstalled()) {
      throw const SambaException('Samba is not installed', notInstalled: true);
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
      ),
    );
    await _apply(shares, writeAccess: !readOnly);
  }

  Future<void> removeShare(String name) async {
    if (!Platform.isLinux) {
      throw const SambaException('Samba sharing is only supported on Linux.');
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

  String _renderConfig(List<SambaShare> shares, String user) {
    final buffer = StringBuffer('# Managed by Körün\n');
    for (final share in shares) {
      buffer.writeln('[${share.name}]');
      buffer.writeln('   path = ${share.path}');
      buffer.writeln('   browseable = yes');
      buffer.writeln('   read only = ${share.readOnly ? 'yes' : 'no'}');
      buffer.writeln('   guest ok = yes');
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
  }) async {
    final user = await _currentUser();
    final content = _renderConfig(shares, user);
    final payload = base64.encode(utf8.encode(content));
    final selinuxBoolean = writeAccess ? 'samba_export_all_rw' : 'samba_export_all_ro';
    final script = '''
set -e
SHARE_CONF=/etc/samba/korun-shares.conf
SMB_CONF=/etc/samba/smb.conf
mkdir -p /etc/samba
printf '%s' '$payload' | base64 -d > "\$SHARE_CONF"
if [ ! -f "\$SMB_CONF" ]; then
  printf '[global]\\n   workgroup = WORKGROUP\\n   server string = Korun\\n   map to guest = Bad User\\n   usershare allow guests = yes\\n   include = /etc/samba/korun-shares.conf\\n' > "\$SMB_CONF"
else
  if ! grep -Eq '^[[:space:]]*include[[:space:]]*=[[:space:]]*/etc/samba/korun-shares.conf' "\$SMB_CONF"; then
    if grep -Eq '^[[:space:]]*\\[global\\]' "\$SMB_CONF"; then
      sed -i '/^[[:space:]]*\\[global\\]/a\\   include = /etc/samba/korun-shares.conf' "\$SMB_CONF"
    else
      printf '\\n[global]\\n   include = /etc/samba/korun-shares.conf\\n' >> "\$SMB_CONF"
    fi
  fi
  if ! grep -Eiq '^[[:space:]]*map to guest[[:space:]]*=' "\$SMB_CONF"; then
    if grep -Eq '^[[:space:]]*\\[global\\]' "\$SMB_CONF"; then
      sed -i '/^[[:space:]]*\\[global\\]/a\\   map to guest = Bad User' "\$SMB_CONF"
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
if command -v getenforce >/dev/null 2>&1 && [ "\$(getenforce)" = "Enforcing" ] && command -v setsebool >/dev/null 2>&1; then
  setsebool -P $selinuxBoolean on >/dev/null 2>&1 || true
fi
''';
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

  String _resultMessage(ElevatedRunResult result) {
    final message = '${result.stderr}\n${result.stdout}'.trim();
    return message.isEmpty ? 'Samba command failed' : message;
  }
}
