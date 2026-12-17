import 'package:flutter_test/flutter_test.dart';
import 'package:korun/features/files/data/services/samba_service.dart';

void main() {
  test('parses Samba shares from config', () {
    const content = '''
# Managed by Körün
[Documents]
   path = /home/user/Documents
   browseable = yes
   read only = yes
   guest ok = yes

[Public]
   path = /srv/public share
   read only = no
''';
    final shares = SambaService.parseConfig(content);
    expect(shares.length, 2);
    expect(shares[0].name, 'Documents');
    expect(shares[0].path, '/home/user/Documents');
    expect(shares[0].readOnly, isTrue);
    expect(shares[1].name, 'Public');
    expect(shares[1].path, '/srv/public share');
    expect(shares[1].readOnly, isFalse);
  });

  test('sanitizes share names', () {
    expect(SambaService.sanitizeShareName(' Mes [docs]/2026 '), 'Mes docs2026');
    expect(SambaService.sanitizeShareName('   '), '');
  });
}
