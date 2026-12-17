import 'package:flutter_test/flutter_test.dart';
import 'package:korun/core/update/update_service.dart';

void main() {
  test('compares application versions', () {
    expect(UpdateService.isNewer('0.7.0', '0.6.10'), isTrue);
    expect(UpdateService.isNewer('v0.6.11', '0.6.10'), isTrue);
    expect(UpdateService.isNewer('0.6.10', '0.6.10'), isFalse);
    expect(UpdateService.isNewer('0.6.9', '0.6.10'), isFalse);
  });

  test('picks the correct update asset', () {
    final names = [
      'korun-0.7.0-x86_64.AppImage',
      'korun-windows-x64-setup.exe',
      'korun_0.7.0_amd64.deb',
    ];
    expect(
      UpdateService.pickAsset(names, windows: true, linux: false),
      'korun-windows-x64-setup.exe',
    );
    expect(
      UpdateService.pickAsset(
        names,
        windows: false,
        linux: true,
        appImagePath: '/home/user/Korun.AppImage',
      ),
      'korun-0.7.0-x86_64.AppImage',
    );
    expect(
      UpdateService.pickAsset(names, windows: false, linux: true),
      isNull,
    );
  });

  test('selects the installed Linux package manager', () {
    expect(
      UpdateService.selectPackageManager(
        dpkgInstalled: true,
        rpmInstalled: false,
        pacmanInstalled: false,
        hasDnf: false,
        hasZypper: false,
      ),
      UpdatePackageManager.apt,
    );
    expect(
      UpdateService.selectPackageManager(
        dpkgInstalled: false,
        rpmInstalled: true,
        pacmanInstalled: false,
        hasDnf: true,
        hasZypper: true,
      ),
      UpdatePackageManager.dnf,
    );
    expect(
      UpdateService.selectPackageManager(
        dpkgInstalled: false,
        rpmInstalled: true,
        pacmanInstalled: false,
        hasDnf: false,
        hasZypper: true,
      ),
      UpdatePackageManager.zypper,
    );
    expect(
      UpdateService.selectPackageManager(
        dpkgInstalled: false,
        rpmInstalled: true,
        pacmanInstalled: false,
        hasDnf: false,
        hasZypper: false,
      ),
      isNull,
    );
    expect(
      UpdateService.selectPackageManager(
        dpkgInstalled: false,
        rpmInstalled: false,
        pacmanInstalled: true,
        hasDnf: false,
        hasZypper: false,
      ),
      UpdatePackageManager.pacman,
    );
  });

  test('builds package manager update commands', () {
    expect(
      UpdateService.packageUpdateScript(UpdatePackageManager.apt),
      contains('apt-get install -y --only-upgrade korun'),
    );
    expect(
      UpdateService.packageUpdateScript(UpdatePackageManager.dnf),
      'dnf upgrade -y korun',
    );
    expect(
      UpdateService.packageUpdateScript(UpdatePackageManager.zypper),
      'zypper --non-interactive update korun',
    );
    expect(
      UpdateService.packageUpdateScript(UpdatePackageManager.pacman),
      'pacman -Syu --noconfirm korun',
    );
  });

  test('reads checksums from SHA256SUMS', () {
    const sums = '''
aaa111  korun-0.7.0-x86_64.AppImage
bbb222 *korun_0.7.0_amd64.deb
''';
    expect(
      UpdateService.checksumFor(sums, 'korun_0.7.0_amd64.deb'),
      'bbb222',
    );
    expect(UpdateService.checksumFor(sums, 'missing'), isNull);
  });
}
