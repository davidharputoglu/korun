import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:mime/mime.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../../core/i18n/l10n.dart';
import '../../../core/utils/file_utils.dart';
import '../../files/data/models/file_entry.dart';
import '../../files/state/pane_controller.dart';
import '../services/hex_editor_service.dart';
import '../services/office_service.dart';
import '../services/thumb_service.dart';

const _imageExts = ['.png', '.jpg', '.jpeg', '.gif', '.webp', '.bmp', '.ico'];
const _textExts = [
  '.txt', '.md', '.log', '.json', '.yaml', '.yml', '.dart', '.py', '.js',
  '.ts', '.html', '.css', '.xml', '.csv', '.sh', '.bat', '.c', '.cpp',
  '.h', '.rs', '.ini', '.conf',
];
const _videoExts = [
  '.mp4', '.m4v', '.mkv', '.avi', '.mov', '.webm', '.flv', '.wmv',
  '.mpeg', '.mpg', '.m2v', '.3gp', '.3g2', '.mts', '.m2ts',
  '.ogv', '.vob', '.asf', '.mxf', '.rm', '.rmvb', '.divx',
];
const _audioExts = [
  '.mp3', '.wav', '.ogg', '.oga', '.opus', '.flac', '.m4a', '.aac',
  '.wma', '.aiff', '.aif',
];
const _archiveExts = [
  '.zip', '.tar', '.gz', '.bz2', '.xz', '.rar', '.7z',
];

class PreviewPanel extends StatelessWidget {
  const PreviewPanel({
    super.key,
    required this.controller,
    this.width = 240,
  });

  final PaneController controller;
  final double width;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final e = controller.selected;
        final scheme = Theme.of(context).colorScheme;
        return SizedBox(
          width: width,
          child: Container(
            margin: const EdgeInsets.all(6),
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: scheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: scheme.outlineVariant.withOpacity(0.7)),
            ),
            child: e == null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.preview_outlined,
                            size: 32,
                            color: scheme.outline,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            tr(context, 'select_file'),
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.all(10),
                    children: [
                      SizedBox(
                        height: 240,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: scheme.surfaceContainerHighest
                                .withOpacity(0.35),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: _preview(context, e),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      _metaCard(context, e),
                    ],
                  ),
          ),
        );
      },
    );
  }

  // ---------- VRAIS APERÇUS ----------
  Widget _preview(BuildContext context, FileEntry e) {
    final ext = e.extension;
    if (e.isDir) {
      return _centerIcon(context, Icons.folder, const Color(0xFFFFB74D), e.name);
    }
    if (_imageExts.contains(ext)) {
      return Image.file(
        File(e.path),
        fit: BoxFit.contain,
        cacheWidth: 1024,
        errorBuilder: (_, __, ___) =>
            _centerIcon(context, Icons.broken_image, Colors.grey, e.name),
      );
    }
    if (ext == '.svg') {
      return SvgPicture.file(
        File(e.path),
        fit: BoxFit.contain,
        errorBuilder: (_, __, ___) =>
            _centerIcon(context, Icons.broken_image, Colors.grey, e.name),
      );
    }
    if (ext == '.pdf') {
      return ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: PdfViewer.file(e.path),
      );
    }
    final mimeType = lookupMimeType(e.name);
    if (mimeType?.startsWith('video/') == true ||
        (_videoExts.contains(ext) && ext != '.ts')) {
      return FutureBuilder<String?>(
        future: ThumbService.videoThumb(e.path),
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.data != null) {
            return Image.file(
              File(snap.data!),
              fit: BoxFit.contain,
              cacheWidth: 640,
              errorBuilder: (_, __, ___) => _mediaPlaceholder(
                context,
                e,
                Icons.movie,
                const Color(0xFFEF5350),
                'video_preview_unavailable',
              ),
            );
          }
          return _mediaPlaceholder(
            context,
            e,
            Icons.movie,
            const Color(0xFFEF5350),
            'video_preview_unavailable',
          );
        },
      );
    }
    if (_textExts.contains(ext)) return _TextPreview(path: e.path);
    // Office : conversion LibreOffice headless -> PDF -> rendu réel
    if (OfficeService.exts.contains(ext)) {
      return FutureBuilder<String?>(
        future: OfficeService.toPdf(e.path, e.modified),
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const CircularProgressIndicator(),
                const SizedBox(height: 8),
                Text(tr(context, 'office_wait'),
                    style: const TextStyle(fontSize: 11)),
              ],
            );
          }
          if (snap.data != null) {
            return ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: PdfViewer.file(snap.data!),
            );
          }
          return Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _centerIcon(context, Icons.article, const Color(0xFF42A5F5), e.name),
              Padding(
                padding: const EdgeInsets.all(8),
                child: Text(tr(context, 'office_missing'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 11)),
              ),
            ],
          );
        },
      );
    }
    if (_audioExts.contains(ext) || mimeType?.startsWith('audio/') == true) {
      return FutureBuilder<String?>(
        future: ThumbService.audioCover(e.path),
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.data != null) {
            return Image.file(
              File(snap.data!),
              fit: BoxFit.contain,
              cacheWidth: 640,
            );
          }
          return _mediaPlaceholder(
            context,
            e,
            Icons.audiotrack,
            const Color(0xFFAB47BC),
            'audio_preview_unavailable',
          );
        },
      );
    }
    if (ext == '.cbz' || ext == '.cbr') {
      return _ComicPreview(
        key: ValueKey('comic:${e.path}'),
        path: e.path,
        name: e.name,
      );
    }
    if (_archiveExts.contains(ext)) {
      return FutureBuilder<ArchivePreviewData>(
        future: ThumbService.archivePreview(e.path),
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final data = snap.data;
          if (data == null || data.entries.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.folder_zip,
                      size: 36,
                      color: Color(0xFFFFA726),
                    ),
                    const SizedBox(height: 8),
                    Text(e.name, textAlign: TextAlign.center),
                    const SizedBox(height: 8),
                    Text(
                      tr(context, 'archive_preview_unsupported'),
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            );
          }
          final imagesByName = {
            for (final image in data.images) image.name: image.path,
          };
          return ListView.builder(
            itemCount: data.entries.length,
            itemBuilder: (_, i) {
              final name = data.entries[i];
              final imagePath = imagesByName[name];
              return ListTile(
                dense: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                leading: imagePath == null
                    ? const Icon(Icons.insert_drive_file, size: 20)
                    : Image.file(
                        File(imagePath),
                        width: 42,
                        height: 42,
                        cacheWidth: 96,
                        cacheHeight: 96,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) =>
                            const Icon(Icons.broken_image, size: 20),
                      ),
                title: Text(
                  name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 10),
                ),
              );
            },
          );
        },
      );
    }
    // Repli « réel » : éditeur hexadécimal (binaires, .exe, .dll, .dat...)
    return _HexPreview(key: ValueKey('hex:${e.path}'), path: e.path);
  }

  Widget _centerIcon(BuildContext context, IconData icon, Color color, String name) =>
      Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 56, color: color),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text(
                name,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12),
              ),
            ),
          ],
        ),
      );

  Widget _mediaPlaceholder(
    BuildContext context,
    FileEntry entry,
    IconData icon,
    Color color,
    String messageKey,
  ) =>
      Center(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 48, color: color),
              const SizedBox(height: 8),
              Text(
                entry.name,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12),
              ),
              const SizedBox(height: 8),
              Text(
                tr(context, messageKey),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 11,
                  color: Theme.of(context).colorScheme.outline,
                ),
              ),
            ],
          ),
        ),
      );

  // ---------- Métadonnées (UN seul deux-points) ----------
  Widget _metaCard(BuildContext context, FileEntry e) {
    final locale = Localizations.localeOf(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(tr(context, 'details'),
                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
            const Divider(height: 16),
            _row(context, 'name', e.name),
            _row(context, 'path', e.path),
            if (!e.isDir) _row(context, 'size', formatSize(e.size, locale)),
            _row(context, 'modified', formatDate(e.modified)),
            _row(context, 'accessed', formatDate(e.accessed)),
          ],
        ),
      ),
    );
  }

  Widget _row(BuildContext context, String key, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: SelectableText(
          '${tr(context, key)} $value',
          style: TextStyle(
            fontSize: 11.5,
            height: 1.35,
            fontFamily: 'monospace',
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      );
}

// ---------- Texte avec numéros de lignes ----------
class _TextPreview extends StatelessWidget {
  const _TextPreview({required this.path});
  final String path;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<int>>(
      future: File(path).openRead(0, 512 * 1024).first.catchError((_) => <int>[]),
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        final text = utf8.decode(snap.data ?? const [], allowMalformed: true);
        final lines = text.split('\n');
        return ListView.builder(
          itemCount: lines.length,
          itemBuilder: (_, i) => Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 34,
                child: Text(
                  '${i + 1}',
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    fontSize: 10,
                    fontFamily: 'monospace',
                    color: Theme.of(context).colorScheme.outline,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: SelectableText(
                  lines[i],
                  style: const TextStyle(fontSize: 11, fontFamily: 'monospace'),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

// ---------- Éditeur hexadécimal (octets modifiables) ----------
class _HexPreview extends StatefulWidget {
  const _HexPreview({super.key, required this.path});
  final String path;

  @override
  State<_HexPreview> createState() => _HexPreviewState();
}

class _HexPreviewState extends State<_HexPreview> {
  static const int _bytesPerRow = 8;

  bool _loading = true;
  bool _writable = false;
  bool _saving = false;
  String? _error;
  int _length = 0;
  int _blockIndex = 0;
  int _blockCount = 1;
  int _generation = 0;
  Uint8List _block = Uint8List(0);
  final Map<int, Uint8List> _modifiedBlocks = {};

  bool get _dirty => _modifiedBlocks.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _initialize();
  }

  Future<void> _initialize() async {
    try {
      final writable = await HexEditorService.isWritable(widget.path);
      final length = await HexEditorService.length(widget.path);
      if (!mounted) return;
      final blockCount = length == 0
          ? 1
          : (length + HexEditorService.blockSize - 1) ~/
              HexEditorService.blockSize;
      setState(() {
        _writable = writable;
        _length = length;
        _blockCount = blockCount;
      });
      await _loadBlock(0);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '$error';
      });
    }
  }

  Future<void> _loadBlock(int index) async {
    if (index < 0 || index >= _blockCount) return;
    setState(() => _loading = true);
    try {
      final Uint8List bytes;
      final cached = _modifiedBlocks[index];
      if (cached != null) {
        bytes = cached;
      } else {
        final offset = index * HexEditorService.blockSize;
        final remaining = _length - offset;
        final size = remaining < HexEditorService.blockSize
            ? remaining
            : HexEditorService.blockSize;
        bytes = await HexEditorService.readBlock(widget.path, offset, size);
      }
      if (!mounted) return;
      setState(() {
        _blockIndex = index;
        _block = bytes;
        _generation++;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '$error';
      });
    }
  }

  void _onByteChanged(int absoluteOffset, int value) {
    if (!_writable) return;
    final localIndex =
        absoluteOffset - _blockIndex * HexEditorService.blockSize;
    if (localIndex < 0 || localIndex >= _block.length) return;
    final wasDirty = _dirty;
    _block[localIndex] = value;
    _modifiedBlocks[_blockIndex] = _block;
    if (!wasDirty && mounted) setState(() {});
  }

  Future<void> _save() async {
    if (!_writable || !_dirty || _saving) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(tr(dialogContext, 'hex_confirm_title')),
        content: Text(tr(dialogContext, 'hex_confirm_body')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(tr(dialogContext, 'cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(tr(dialogContext, 'save')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _saving = true);
    try {
      await HexEditorService.saveBlocks(widget.path, _modifiedBlocks);
      if (!mounted) return;
      setState(() {
        _modifiedBlocks.clear();
        _saving = false;
      });
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(content: Text(tr(context, 'hex_saved'))),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(content: Text('${tr(context, 'hex_save_failed')} $error')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Text(
            _error!,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 10),
          ),
        ),
      );
    }
    final rows = (_block.length + _bytesPerRow - 1) ~/ _bytesPerRow;
    final startOffset = _blockIndex * HexEditorService.blockSize;
    final endOffset =
        _block.isEmpty ? startOffset : startOffset + _block.length - 1;
    String hexOffset(int value) => value.toRadixString(16).padLeft(8, '0');
    final compactButtonStyle = IconButton.styleFrom(
      padding: EdgeInsets.zero,
      minimumSize: const Size(24, 24),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      visualDensity: VisualDensity.compact,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!_writable)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
            color: theme.colorScheme.errorContainer,
            child: Row(
              children: [
                Icon(
                  Icons.lock_outline,
                  size: 13,
                  color: theme.colorScheme.onErrorContainer,
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    tr(context, 'hex_readonly'),
                    style: TextStyle(
                      fontSize: 9,
                      color: theme.colorScheme.onErrorContainer,
                    ),
                  ),
                ),
              ],
            ),
          ),
        Row(
          children: [
            TextButton.icon(
              onPressed: _writable && _dirty && !_saving ? _save : null,
              icon: _saving
                  ? const SizedBox(
                      width: 12,
                      height: 12,
                      child: CircularProgressIndicator(strokeWidth: 1.5),
                    )
                  : const Icon(Icons.save, size: 15),
              label: Text(
                tr(context, 'save'),
                style: const TextStyle(fontSize: 10),
              ),
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                minimumSize: const Size(0, 26),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                visualDensity: VisualDensity.compact,
              ),
            ),
            const Spacer(),
            IconButton(
              icon: const Icon(Icons.chevron_left, size: 18),
              style: compactButtonStyle,
              onPressed: _blockCount > 1 && _blockIndex > 0 && !_loading
                  ? () => _loadBlock(_blockIndex - 1)
                  : null,
            ),
            Text(
              '${_blockIndex + 1} / $_blockCount',
              style: const TextStyle(fontSize: 9),
            ),
            IconButton(
              icon: const Icon(Icons.chevron_right, size: 18),
              style: compactButtonStyle,
              onPressed: _blockCount > 1 &&
                      _blockIndex < _blockCount - 1 &&
                      !_loading
                  ? () => _loadBlock(_blockIndex + 1)
                  : null,
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 1),
          child: Text(
            '0x${hexOffset(startOffset)} - 0x${hexOffset(endOffset)}',
            style: TextStyle(
              fontSize: 8,
              fontFamily: 'monospace',
              color: theme.colorScheme.outline,
            ),
          ),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : rows == 0
                  ? const SizedBox.shrink()
                  : LayoutBuilder(
                      builder: (context, constraints) {
                        const rowWidth = 44.0 +
                            _bytesPerRow * 17.0 +
                            6.0 +
                            _bytesPerRow * 9.0;
                        final width = constraints.maxWidth > rowWidth
                            ? constraints.maxWidth
                            : rowWidth;
                        return SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: SizedBox(
                            width: width,
                            height: constraints.maxHeight,
                            child: ListView.builder(
                              itemCount: rows,
                              itemExtent: 16,
                              itemBuilder: (context, row) => _HexRow(
                                key: ValueKey(
                                  '$_blockIndex:$_generation:$row',
                                ),
                                rowOffset: row * _bytesPerRow,
                                blockStart: startOffset,
                                bytes: _block,
                                writable: _writable,
                                onChanged: _onByteChanged,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
        ),
      ],
    );
  }
}

class _HexRow extends StatefulWidget {
  const _HexRow({
    super.key,
    required this.rowOffset,
    required this.blockStart,
    required this.bytes,
    required this.writable,
    required this.onChanged,
  });

  final int rowOffset;
  final int blockStart;
  final Uint8List bytes;
  final bool writable;
  final void Function(int absoluteOffset, int value) onChanged;

  @override
  State<_HexRow> createState() => _HexRowState();
}

class _HexRowState extends State<_HexRow> {
  final List<TextEditingController> _hexControllers = [];
  final List<TextEditingController> _asciiControllers = [];
  final List<int> _localIndices = [];

  String _asciiDisplay(int byte) =>
      byte >= 32 && byte <= 126 ? String.fromCharCode(byte) : '.';

  @override
  void initState() {
    super.initState();
    for (var i = 0; i < _HexPreviewState._bytesPerRow; i++) {
      final localIndex = widget.rowOffset + i;
      if (localIndex >= widget.bytes.length) break;
      _localIndices.add(localIndex);
      final byte = widget.bytes[localIndex];
      _hexControllers.add(
        TextEditingController(text: byte.toRadixString(16).padLeft(2, '0')),
      );
      _asciiControllers.add(TextEditingController(text: _asciiDisplay(byte)));
    }
  }

  @override
  void dispose() {
    for (final controller in _hexControllers) {
      controller.dispose();
    }
    for (final controller in _asciiControllers) {
      controller.dispose();
    }
    super.dispose();
  }

  void _handleHexChanged(int cell, String text) {
    if (text.isEmpty) return;
    final value = int.tryParse(text, radix: 16);
    if (value == null) return;
    final byte = value & 0xFF;
    final localIndex = _localIndices[cell];
    widget.bytes[localIndex] = byte;
    widget.onChanged(widget.blockStart + localIndex, byte);
    _asciiControllers[cell].text = _asciiDisplay(byte);
  }

  void _normalizeHex(int cell) {
    final byte = widget.bytes[_localIndices[cell]];
    _hexControllers[cell].text = byte.toRadixString(16).padLeft(2, '0');
  }

  void _handleAsciiChanged(int cell, String text) {
    if (text.isEmpty) return;
    final code = text.codeUnitAt(0);
    if (code > 0xFF) {
      final current = widget.bytes[_localIndices[cell]];
      _asciiControllers[cell].text = _asciiDisplay(current);
      return;
    }
    final localIndex = _localIndices[cell];
    widget.bytes[localIndex] = code;
    widget.onChanged(widget.blockStart + localIndex, code);
    _hexControllers[cell].text = code.toRadixString(16).padLeft(2, '0');
    final display = _asciiDisplay(code);
    if (display != text) _asciiControllers[cell].text = display;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = TextStyle(
      fontFamily: 'monospace',
      fontSize: 8.5,
      height: 1.2,
      color: theme.colorScheme.onSurface,
    );
    const decoration = InputDecoration(
      isCollapsed: true,
      contentPadding: EdgeInsets.zero,
      border: InputBorder.none,
      counterText: '',
    );
    void selectAll(TextEditingController controller) {
      controller.selection = TextSelection(
        baseOffset: 0,
        extentOffset: controller.text.length,
      );
    }

    return SizedBox(
      height: 16,
      child: Row(
        children: [
          SizedBox(
            width: 44,
            child: Padding(
              padding: const EdgeInsets.only(left: 2),
              child: Text(
                (widget.blockStart + widget.rowOffset)
                    .toRadixString(16)
                    .padLeft(8, '0'),
                style: style.copyWith(
                  fontSize: 8,
                  color: theme.colorScheme.outline,
                ),
              ),
            ),
          ),
          for (var cell = 0; cell < _hexControllers.length; cell++)
            SizedBox(
              width: 17,
              child: TextField(
                controller: _hexControllers[cell],
                readOnly: !widget.writable,
                maxLength: 2,
                inputFormatters: widget.writable
                    ? [
                        FilteringTextInputFormatter.allow(
                          RegExp(r'[0-9a-fA-F]'),
                        ),
                        LengthLimitingTextInputFormatter(2),
                      ]
                    : const [],
                style: style,
                cursorHeight: 9,
                textAlign: TextAlign.center,
                decoration: decoration,
                onChanged: (text) => _handleHexChanged(cell, text),
                onSubmitted: (_) => _normalizeHex(cell),
                onTap: () => selectAll(_hexControllers[cell]),
              ),
            ),
          const SizedBox(width: 6),
          for (var cell = 0; cell < _asciiControllers.length; cell++)
            SizedBox(
              width: 9,
              child: TextField(
                controller: _asciiControllers[cell],
                readOnly: !widget.writable,
                maxLength: 1,
                inputFormatters: widget.writable
                    ? [LengthLimitingTextInputFormatter(1)]
                    : const [],
                style: style,
                cursorHeight: 9,
                textAlign: TextAlign.center,
                decoration: decoration,
                onChanged: (text) => _handleAsciiChanged(cell, text),
                onSubmitted: (_) {
                  final byte = widget.bytes[_localIndices[cell]];
                  _asciiControllers[cell].text = _asciiDisplay(byte);
                },
                onTap: () => selectAll(_asciiControllers[cell]),
              ),
            ),
        ],
      ),
    );
  }
}

// ---------- Aperçu BD : pages d'une archive CBZ/CBR ----------
class _ComicPreview extends StatefulWidget {
  const _ComicPreview({super.key, required this.path, required this.name});
  final String path;
  final String name;

  @override
  State<_ComicPreview> createState() => _ComicPreviewState();
}

class _ComicPreviewState extends State<_ComicPreview> {
  List<String>? _pages;
  int _index = 0;
  String? _pagePath;
  bool _loadingPage = false;
  int _requestId = 0;

  @override
  void initState() {
    super.initState();
    _loadPages();
  }

  Future<void> _loadPages() async {
    final pages = await ThumbService.comicPages(widget.path);
    if (!mounted) return;
    setState(() => _pages = pages);
    if (pages.isNotEmpty) await _showPage(0);
  }

  Future<void> _showPage(int index) async {
    final pages = _pages;
    if (pages == null || index < 0 || index >= pages.length) return;
    final requestId = ++_requestId;
    setState(() {
      _index = index;
      _loadingPage = true;
    });
    final pagePath = await ThumbService.comicPage(widget.path, pages[index]);
    if (!mounted || requestId != _requestId) return;
    setState(() {
      _pagePath = pagePath;
      _loadingPage = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final pages = _pages;
    if (pages == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (pages.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.folder_zip, size: 36, color: Color(0xFFFFA726)),
              const SizedBox(height: 8),
              Text(widget.name, textAlign: TextAlign.center),
              const SizedBox(height: 8),
              Text(
                tr(context, 'archive_preview_unsupported'),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      );
    }
    final page = _pagePath;
    return Column(
      children: [
        Expanded(
          child: _loadingPage
              ? const Center(child: CircularProgressIndicator())
              : page == null
                  ? const Center(
                      child: Icon(Icons.broken_image, size: 40, color: Colors.grey),
                    )
                  : Image.file(
                      File(page),
                      fit: BoxFit.contain,
                      cacheWidth: 1400,
                      errorBuilder: (_, __, ___) => const Center(
                        child:
                            Icon(Icons.broken_image, size: 40, color: Colors.grey),
                      ),
                    ),
        ),
        if (pages.length > 1)
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                icon: const Icon(Icons.chevron_left, size: 20),
                visualDensity: VisualDensity.compact,
                onPressed: _index > 0 ? () => _showPage(_index - 1) : null,
              ),
              Text(
                '${_index + 1} / ${pages.length}',
                style: const TextStyle(fontSize: 11),
              ),
              IconButton(
                icon: const Icon(Icons.chevron_right, size: 20),
                visualDensity: VisualDensity.compact,
                onPressed:
                    _index < pages.length - 1 ? () => _showPage(_index + 1) : null,
              ),
            ],
          ),
      ],
    );
  }
}
