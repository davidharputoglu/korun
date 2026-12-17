import 'package:flutter_test/flutter_test.dart';
import 'package:korun/features/files/data/services/network_service.dart';

void main() {
  test('recognizes network paths typed in the location bar', () {
    expect(NetworkService.looksLikeNetworkPath(r'\\192.168.1.17\Bureau'), isTrue);
    expect(NetworkService.looksLikeNetworkPath('//192.168.1.17/Bureau'), isTrue);
    expect(NetworkService.looksLikeNetworkPath('smb://192.168.1.17/Bureau'), isTrue);
    expect(NetworkService.looksLikeNetworkPath('  SMB://serveur/partage  '), isTrue);
    expect(NetworkService.looksLikeNetworkPath('ftp://ftp.example.org/pub'), isTrue);
    expect(NetworkService.looksLikeNetworkPath('sftp://user@host/home'), isTrue);
    expect(NetworkService.looksLikeNetworkPath('ftps://host/folder'), isTrue);
    expect(NetworkService.looksLikeNetworkPath('webdav://host/dav'), isTrue);
    expect(NetworkService.looksLikeNetworkPath('webdavs://host/dav'), isTrue);
    expect(NetworkService.looksLikeNetworkPath('dav://host/dav'), isTrue);
    expect(NetworkService.looksLikeNetworkPath('https://example.org'), isFalse);
    expect(NetworkService.looksLikeNetworkPath('/home/david/Bureau'), isFalse);
    expect(NetworkService.looksLikeNetworkPath(r'C:\Windows'), isFalse);
    expect(NetworkService.looksLikeNetworkPath(''), isFalse);
  });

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
