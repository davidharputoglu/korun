import 'package:flutter_test/flutter_test.dart';
import 'package:korun/features/files/data/services/network_service.dart';

void main() {
  test('detects a server address without a share', () async {
    final service = NetworkService();
    final unc = await service.open(r'\\serveur');
    expect(unc.server, 'serveur');
    expect(unc.path, isNull);

    final smb = await service.open('smb://serveur');
    expect(smb.server, 'serveur');

    final plain = await service.open('serveur');
    expect(plain.server, 'serveur');
  });

  test('rejects invalid or local addresses', () async {
    final service = NetworkService();
    expect(() => service.open(''), throwsA(isA<NetworkException>()));
    expect(() => service.open('/etc'), throwsA(isA<NetworkException>()));
    expect(() => service.open(r'C:\Windows'), throwsA(isA<NetworkException>()));
    expect(() => service.connect(''), throwsA(isA<NetworkException>()));
    expect(() => service.connect(r'\\serveur'), throwsA(isA<NetworkException>()));
  });
}
