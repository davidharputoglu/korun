import 'dart:convert';
import 'dart:io';

class VolumeInfo {
  const VolumeInfo({
    required this.name,
    required this.path,
    this.device,
    this.removable = false,
    this.isMounted = true,
  });

  final String name;
  final String path;
  final String? device;
  final bool removable;
  final bool isMounted;
}

class SystemActions {
  static const _skipMountPrefixes = ['/boot', '/snap'];

  static List<VolumeInfo> parseLsblk(String jsonText) {
    try {
      final decoded = jsonDecode(jsonText);
      if (decoded is! Map<String, dynamic>) return const [];
      final devices = decoded['blockdevices'];
      if (devices is! List) return const [];
      final volumes = <VolumeInfo>[];
      void visit(dynamic node) {
        if (node is! Map) return;
        final children = node['children'];
        if (children is List) {
          for (final child in children) {
            visit(child);
          }
        }
        final type = '${node['type'] ?? ''}'.toLowerCase();
        if (!const {'part', 'disk', 'lvm', 'crypt'}.contains(type)) return;
        final mountpoints = <String>[];
        final list = node['mountpoints'];
        if (list is List) {
          for (final item in list) {
            final value = '${item ?? ''}'.trim();
            if (value.isNotEmpty) mountpoints.add(value);
          }
        }
        final single = '${node['mountpoint'] ?? ''}'.trim();
        if (single.isNotEmpty && !mountpoints.contains(single)) {
          mountpoints.add(single);
        }
        if (mountpoints.isEmpty) return;
        final path = mountpoints.first;
        if (path == '[SWAP]') return;
        if (_skipMountPrefixes.any(path.startsWith)) return;
        final rawName = '${node['name'] ?? ''}'.trim();
        if (rawName.isEmpty) return;
        final label = '${node['label'] ?? ''}'.trim();
        final rm = node['rm'];
        final transport = '${node['tran'] ?? ''}'.toLowerCase();
        final removable = rm == true ||
            rm == 1 ||
            '${rm ?? ''}'.toLowerCase() == 'true' ||
            transport == 'usb';
        volumes.add(
          VolumeInfo(
            name: label.isNotEmpty ? label : rawName,
            path: path,
            device: '/dev/$rawName',
            removable: removable,
          ),
        );
      }

      for (final device in devices) {
        visit(device);
      }
      volumes.sort((a, b) => a.path.compareTo(b.path));
      return volumes;
    } catch (_) {
      return const [];
    }
  }

  static List<VolumeInfo> _parseWindowsDrives(String text) {
    try {
      final decoded = jsonDecode(text);
      final items = decoded is List ? decoded : [decoded];
      final volumes = <VolumeInfo>[];
      for (final item in items) {
        if (item is! Map) continue;
        final id = '${item['DeviceID'] ?? item['Name'] ?? ''}'.trim();
        if (id.isEmpty) continue;
        final driveType = item['DriveType'];
        final typeNumber = driveType is int ? driveType : int.tryParse('$driveType');
        if (typeNumber != null && typeNumber != 2 && typeNumber != 3) {
          continue;
        }
        final volumeName = '${item['VolumeName'] ?? ''}'.trim();
        volumes.add(
          VolumeInfo(
            name: volumeName.isNotEmpty ? volumeName : id,
            path: '$id\\',
            device: id,
            removable: typeNumber == 2,
          ),
        );
      }
      volumes.sort((a, b) => a.path.compareTo(b.path));
      return volumes;
    } catch (_) {
      return const [];
    }
  }

  Future<List<VolumeInfo>> listVolumes() async {
    try {
      if (Platform.isWindows) {
        final result = await Process.run(
          'powershell',
          [
            '-NoProfile',
            '-Command',
            r'Get-CimInstance Win32_LogicalDisk | Select-Object DeviceID,VolumeName,DriveType | ConvertTo-Json',
          ],
        ).timeout(const Duration(seconds: 8));
        if (result.exitCode != 0) return const [];
        return _parseWindowsDrives('${result.stdout}');
      }
      if (!Platform.isLinux) return const [];
      final result = await Process.run(
        'lsblk',
        [
          '-J',
          '-b',
          '-o',
          'NAME,LABEL,MOUNTPOINT,MOUNTPOINTS,TYPE,RM,TRAN,SIZE',
        ],
      ).timeout(const Duration(seconds: 5));
      if (result.exitCode != 0) return const [];
      return parseLsblk('${result.stdout}');
    } catch (_) {
      return const [];
    }
  }

  Future<bool> ejectVolume(VolumeInfo volume) async {
    try {
      if (Platform.isWindows) {
        final id = volume.device ?? volume.path.replaceAll('\\', '');
        if (id.isEmpty) return false;
        final drive = id.length >= 2 ? id.substring(0, 2) : id;
        final script =
            "\$s = New-Object -comObject Shell.Application; "
            "\$i = \$s.Namespace(17).ParseName('$drive'); "
            "if (\$i -ne \$null) { \$i.InvokeVerb('Eject') }";
        final result = await Process.run(
          'powershell',
          ['-NoProfile', '-Command', script],
        ).timeout(const Duration(seconds: 10));
        return result.exitCode == 0;
      }
      if (!Platform.isLinux) return false;
      if (volume.path.isNotEmpty) {
        final gio = await Process.run('gio', ['mount', '-u', volume.path])
            .timeout(const Duration(seconds: 8));
        if (gio.exitCode == 0) return true;
      }
      final device = volume.device;
      if (device != null && device.isNotEmpty) {
        final udisks = await Process.run('udisksctl', ['unmount', '-b', device])
            .timeout(const Duration(seconds: 8));
        if (udisks.exitCode == 0) return true;
      }
      if (volume.path.isNotEmpty) {
        return !await Directory(volume.path).exists();
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> openTerminal(String path) async {
    try {
      if (Platform.isWindows) {
        await Process.start(
          'cmd',
          ['/c', 'start', 'cmd', '/K', 'cd /d "$path"'],
          mode: ProcessStartMode.detached,
        );
        return true;
      }
      if (!Platform.isLinux) return false;
      final candidates = <({String exe, List<String> args})>[
        (exe: 'gnome-terminal', args: ['--working-directory=$path']),
        (exe: 'konsole', args: ['--workdir', path]),
        (exe: 'xfce4-terminal', args: ['--working-directory=$path']),
        (exe: 'kitty', args: ['--directory', path]),
        (exe: 'alacritty', args: ['--working-directory', path]),
        (
          exe: 'x-terminal-emulator',
          args: ['-e', 'sh', '-c', 'cd "\$1" && exec "\${SHELL:-sh}"', 'sh', path],
        ),
        (
          exe: 'xterm',
          args: ['-e', 'sh', '-c', 'cd "\$1" && exec "\${SHELL:-sh}"', 'sh', path],
        ),
      ];
      for (final candidate in candidates) {
        try {
          await Process.start(
            candidate.exe,
            candidate.args,
            mode: ProcessStartMode.detached,
            workingDirectory: path,
          );
          return true;
        } catch (_) {
          // Try the next terminal.
        }
      }
      return false;
    } catch (_) {
      return false;
    }
  }
}
