import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:korun/features/files/data/services/share_service.dart';

void main() {
  test('shares a file and a folder over HTTP', () async {
    final temp = await Directory.systemTemp.createTemp('korun_share_test');
    final file = File('${temp.path}/hello.txt')..writeAsStringSync('bonjour');
    final folder = Directory('${temp.path}/dossier')..createSync();
    File('${folder.path}/inner.txt').writeAsStringSync('interieur');
    final service = ShareService();
    try {
      final urls = await service.start([file.path, folder.path]);
      final url = urls.last;
      final client = HttpClient();
      try {
        final index = await _get(client, url);
        expect(index.status, 200);
        expect(index.body, contains('hello.txt'));
        expect(index.body, contains('dossier'));
        final token = Uri.parse(url).pathSegments.first;
        final port = Uri.parse(url).port;

        final fileResponse = await _get(
          client,
          'http://127.0.0.1:$port/$token/0',
        );
        expect(fileResponse.status, 200);
        expect(fileResponse.body, 'bonjour');

        final dirResponse = await _get(
          client,
          'http://127.0.0.1:$port/$token/1',
        );
        expect(dirResponse.status, 200);
        expect(dirResponse.body, contains('inner.txt'));

        final inner = await _get(
          client,
          'http://127.0.0.1:$port/$token/1/inner.txt',
        );
        expect(inner.status, 200);
        expect(inner.body, 'interieur');

        final traversal = await _get(
          client,
          'http://127.0.0.1:$port/$token/1/%2e%2e%2fhello.txt',
        );
        expect(traversal.status, anyOf(403, 404));

        final wrongToken = await _get(
          client,
          'http://127.0.0.1:$port/mauvais/0',
        );
        expect(wrongToken.status, 404);
      } finally {
        client.close(force: true);
      }
      await service.stop();
      expect(service.isRunning, isFalse);
    } finally {
      await service.stop();
      await temp.delete(recursive: true);
    }
  });
}

Future<({int status, String body})> _get(HttpClient client, String url) async {
  final request = await client.getUrl(Uri.parse(url));
  final response = await request.close();
  final body = await utf8.decoder.bind(response).join();
  return (status: response.statusCode, body: body);
}
