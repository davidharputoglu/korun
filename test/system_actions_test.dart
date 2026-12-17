import 'package:flutter_test/flutter_test.dart';
import 'package:korun/core/platform/system_actions.dart';

void main() {
  test('parses mounted disks, partitions, and removable USB drives', () {
    const json = '''
    {
      "blockdevices": [
        {"name":"sda","label":null,"mountpoint":null,"mountpoints":[null],"type":"disk","rm":false,"tran":"sata","children":[
          {"name":"sda1","label":"root","mountpoint":"/","mountpoints":["/"],"type":"part","rm":false,"tran":"sata"},
          {"name":"sda2","label":"EFI","mountpoint":null,"mountpoints":["/boot/efi"],"type":"part","rm":false,"tran":"sata"},
          {"name":"sda3","label":"swap","mountpoint":"[SWAP]","mountpoints":["[SWAP]"],"type":"part","rm":false}
        ]},
        {"name":"sdb1","label":"USB","mountpoint":"/media/usb","mountpoints":["/media/usb"],"type":"part","rm":true,"tran":"usb"},
        {"name":"nvme0n1","mountpoint":null,"mountpoints":[],"type":"disk","rm":false,"children":[
          {"name":"nvme0n1p1","label":"Data","mountpoint":"/home","mountpoints":[],"type":"part","rm":false}
        ]}
      ]
    }
    ''';
    final volumes = SystemActions.parseLsblk(json);
    expect(volumes.map((v) => v.path), ['/', '/home', '/media/usb']);
    final usb = volumes.firstWhere((v) => v.path == '/media/usb');
    expect(usb.removable, isTrue);
    expect(usb.name, 'USB');
    expect(usb.device, '/dev/sdb1');
    final home = volumes.firstWhere((v) => v.path == '/home');
    expect(home.name, 'Data');
    expect(home.device, '/dev/nvme0n1p1');
  });

  test('ignores swap and boot mounts and handles malformed input', () {
    const json = '''
    {"blockdevices":[
      {"name":"sda1","label":null,"mountpoint":"/boot","mountpoints":["/boot"],"type":"part","rm":false},
      {"name":"sda2","label":null,"mountpoint":"[SWAP]","mountpoints":["[SWAP]"],"type":"part","rm":false},
      {"name":"loop0","label":null,"mountpoint":"/snap/core","mountpoints":["/snap/core"],"type":"loop","rm":false}
    ]}
    ''';
    expect(SystemActions.parseLsblk(json), isEmpty);
    expect(SystemActions.parseLsblk('not json'), isEmpty);
    expect(SystemActions.parseLsblk('{}'), isEmpty);
  });
}
