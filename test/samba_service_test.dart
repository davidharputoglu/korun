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

[Protected]
   path = /srv/protected
   read only = no
   guest ok = no
   valid users = alice
''';
    final shares = SambaService.parseConfig(content);
    expect(shares.length, 3);
    expect(shares[0].name, 'Documents');
    expect(shares[0].path, '/home/user/Documents');
    expect(shares[0].readOnly, isTrue);
    expect(shares[0].guest, isTrue);
    expect(shares[1].name, 'Public');
    expect(shares[1].path, '/srv/public share');
    expect(shares[1].readOnly, isFalse);
    expect(shares[2].name, 'Protected');
    expect(shares[2].readOnly, isFalse);
    expect(shares[2].guest, isFalse);
    expect(shares[2].user, 'alice');
  });

  test('sanitizes share names', () {
    expect(SambaService.sanitizeShareName(' Mes [docs]/2026 '), 'Mes docs2026');
    expect(SambaService.sanitizeShareName('   '), '');
  });
}
