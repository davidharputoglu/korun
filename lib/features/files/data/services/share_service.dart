import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:mime/mime.dart';
import 'package:path/path.dart' as p;

class ShareService {
  HttpServer? _server;
  List<String> _sharedPaths = const [];
  String _token = '';

  bool get isRunning => _server != null;

  Future<List<String>> start(List<String> paths) async {
    await stop();
    final existing = <String>[];
    for (final path in paths) {
      if (await FileSystemEntity.type(path, followLinks: false) !=
          FileSystemEntityType.notFound) {
        existing.add(p.normalize(path));
      }
    }
    if (existing.isEmpty) {
      throw StateError('No file or folder to share');
    }
    _sharedPaths = existing;
    final random = Random.secure();
    _token = List.generate(16, (_) => random.nextInt(16).toRadixString(16)).join();
    final server = await HttpServer.bind(InternetAddress.anyIPv4, 0);
    _server = server;
    server.listen(_handleRequest);
    final urls = <String>[];
    try {
      final interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLoopback: false,
      );
      for (final interface in interfaces) {
        for (final address in interface.addresses) {
          final url = 'http://${address.address}:${server.port}/$_token/';
          if (!urls.contains(url)) urls.add(url);
        }
      }
    } catch (_) {
      // Network interfaces can be unavailable in restricted environments.
    }
    urls.add('http://127.0.0.1:${server.port}/$_token/');
    return urls;
  }

  Future<void> stop() async {
    final server = _server;
    _server = null;
    _sharedPaths = const [];
    _token = '';
    if (server != null) {
      await server.close(force: true);
    }
  }

  Future<void> _handleRequest(HttpRequest request) async {
    final response = request.response;
    try {
      if (request.method != 'GET' && request.method != 'HEAD') {
        response.statusCode = HttpStatus.methodNotAllowed;
        response.write('Method Not Allowed');
        await response.close();
        return;
      }
      final segments = request.uri.pathSegments;
      if (segments.isEmpty || segments.first != _token) {
        await _error(response, HttpStatus.notFound, 'Not found');
        return;
      }
      final rest = segments.sublist(1).where((s) => s.isNotEmpty).toList();
      final headOnly = request.method == 'HEAD';
      if (rest.isEmpty) {
        await _sendHtml(response, _indexPage(), headOnly: headOnly);
        return;
      }
      final index = int.tryParse(rest.first);
      if (index == null || index < 0 || index >= _sharedPaths.length) {
        await _error(response, HttpStatus.notFound, 'Not found');
        return;
      }
      final base = _sharedPaths[index];
      final sub = rest.sublist(1);
      final baseType = await FileSystemEntity.type(base, followLinks: false);
      if (baseType == FileSystemEntityType.file) {
        if (sub.isNotEmpty) {
          await _error(response, HttpStatus.notFound, 'Not found');
          return;
        }
        await _sendFile(File(base), response, headOnly: headOnly);
        return;
      }
      if (baseType != FileSystemEntityType.directory) {
        await _error(response, HttpStatus.notFound, 'Not found');
        return;
      }
      final target = p.normalize(p.joinAll([base, ...sub]));
      if (target != p.normalize(base) && !p.isWithin(base, target)) {
        await _error(response, HttpStatus.forbidden, 'Forbidden');
        return;
      }
      final type = await FileSystemEntity.type(target, followLinks: false);
      if (type == FileSystemEntityType.notFound) {
        await _error(response, HttpStatus.notFound, 'Not found');
        return;
      }
      if (type == FileSystemEntityType.file) {
        await _sendFile(File(target), response, headOnly: headOnly);
        return;
      }
      if (type == FileSystemEntityType.directory) {
        await _sendHtml(
          response,
          await _directoryPage(index, base, sub, target),
          headOnly: headOnly,
        );
        return;
      }
      await _error(response, HttpStatus.notFound, 'Not found');
    } catch (_) {
      try {
        await _error(response, HttpStatus.internalServerError, 'Server error');
      } catch (_) {}
    }
  }

  Future<void> _sendFile(
    File file,
    HttpResponse response, {
    required bool headOnly,
  }) async {
    final stat = await file.stat();
    final mimeType = lookupMimeType(file.path) ?? 'application/octet-stream';
    response.headers.contentType = ContentType.parse(mimeType);
    response.headers.contentLength = stat.size;
    final fileName = p.basename(file.path).replaceAll('"', '_');
    response.headers.set(
      'content-disposition',
      'attachment; filename="$fileName"',
    );
    if (headOnly) {
      await response.close();
      return;
    }
    await response.addStream(file.openRead());
    await response.close();
  }

  Future<void> _sendHtml(
    HttpResponse response,
    String html, {
    required bool headOnly,
  }) async {
    response.headers.contentType = ContentType('text', 'html', charset: 'utf-8');
    final bytes = utf8.encode(html);
    response.headers.contentLength = bytes.length;
    if (!headOnly) response.add(bytes);
    await response.close();
  }

  Future<void> _error(HttpResponse response, int status, String message) async {
    response.statusCode = status;
    response.headers.contentType = ContentType('text', 'plain', charset: 'utf-8');
    response.write(message);
    await response.close();
  }

  String _href(List<String> segments) =>
      Uri(pathSegments: segments).toString();

  String _indexPage() {
    final items = StringBuffer();
    for (var i = 0; i < _sharedPaths.length; i++) {
      final path = _sharedPaths[i];
      final name = p.basename(path);
      final isDir = FileSystemEntity.isDirectorySync(path);
      final href = _href([_token, '$i']);
      items.writeln(
        '<li><a href="${_escapeHtml(href)}">${_escapeHtml(name)}${isDir ? '/' : ''}</a></li>',
      );
    }
    return _page('Körün — Partage', '''
<h1>Fichiers partagés</h1>
<ul class="list">
$items
</ul>
''');
  }

  Future<String> _directoryPage(
    int index,
    String base,
    List<String> sub,
    String dirPath,
  ) async {
    final entries = <MapEntry<String, bool>>[];
    try {
      await for (final entity in Directory(dirPath).list(followLinks: false)) {
        entries.add(
          MapEntry(
            p.basename(entity.path),
            entity is Directory,
          ),
        );
      }
    } catch (_) {
      // Return an empty listing when the folder cannot be read.
    }
    entries.sort((a, b) {
      if (a.value != b.value) return a.value ? -1 : 1;
      return a.key.toLowerCase().compareTo(b.key.toLowerCase());
    });
    final list = StringBuffer();
    if (sub.isNotEmpty) {
      final parentHref = _href([
        _token,
        '$index',
        ...sub.sublist(0, sub.length - 1),
      ]);
      list.writeln(
        '<li><a href="${_escapeHtml(parentHref)}">↑ ${_escapeHtml('..')}</a></li>',
      );
    }
    for (final entry in entries) {
      final isDir = entry.value;
      final href = _href([_token, '$index', ...sub, entry.key]);
      list.writeln(
        '<li><a href="${_escapeHtml(href)}">${isDir ? '📁 ' : '📄 '}${_escapeHtml(entry.key)}${isDir ? '/' : ''}</a></li>',
      );
    }
    final title = sub.isEmpty ? p.basename(base) : sub.last;
    return _page('Körün — $title', '''
<nav><a href="${_escapeHtml(_href([_token]))}">← Fichiers partagés</a></nav>
<h1>${_escapeHtml(p.basename(base))}${sub.isEmpty ? '' : ' / ${_escapeHtml(sub.join(' / '))}'}</h1>
<ul class="list">
$list
</ul>
''');
  }

  String _page(String title, String body) => '''<!doctype html>
<html lang="fr">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>${_escapeHtml(title)}</title>
<style>
  :root { color-scheme: light dark; }
  body { font-family: system-ui, sans-serif; margin: 0; background: #f5f6f8; color: #1d232b; }
  main { max-width: 760px; margin: 24px auto; background: #fff; border: 1px solid #d9dee5; border-radius: 12px; padding: 20px 24px; }
  h1 { font-size: 20px; margin: 0 0 14px; }
  nav { margin-bottom: 10px; font-size: 14px; }
  a { color: #0b6bcb; text-decoration: none; }
  a:hover { text-decoration: underline; }
  .list { list-style: none; padding: 0; margin: 0; }
  .list li { padding: 9px 4px; border-bottom: 1px solid #e6e9ee; word-break: break-word; }
  .list li:last-child { border-bottom: 0; }
  @media (prefers-color-scheme: dark) {
    body { background: #101214; color: #e6e8eb; }
    main { background: #181b1f; border-color: #2c323a; }
    a { color: #7cc0ff; }
    .list li { border-color: #2a2f36; }
  }
</style>
</head>
<body><main>$body</main></body>
</html>''';

  String _escapeHtml(String value) => value
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll("'", '&#39;');
}
