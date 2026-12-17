import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import '../../../core/i18n/l10n.dart';
import '../data/services/image_tools_service.dart';

class ImageToolsDialog extends StatefulWidget {
  const ImageToolsDialog({
    super.key,
    required this.folderPath,
    required this.selectedPaths,
  });

  final String folderPath;
  final List<String> selectedPaths;

  @override
  State<ImageToolsDialog> createState() => _ImageToolsDialogState();
}

class _ImageToolsDialogState extends State<ImageToolsDialog> {
  final _widthController = TextEditingController();
  final _heightController = TextEditingController();
  late final List<String> _selectedImages;
  List<String> _folderImages = const [];
  bool _useSelection = false;
  bool _recursive = false;
  bool _keepAspect = true;
  int _rotationQuarterTurns = 0;
  bool _scanning = true;
  bool _busy = false;
  bool _cancelRequested = false;
  bool _changed = false;
  ImageOutputFormat _format = ImageOutputFormat.keep;
  double _quality = 90;
  int _completed = 0;
  int _total = 0;
  String? _currentName;
  String? _error;
  String? _result;
  List<String> _failures = const [];

  @override
  void initState() {
    super.initState();
    _selectedImages = ImageToolsService.filterImages(widget.selectedPaths);
    _useSelection = _selectedImages.isNotEmpty;
    _scanFolder();
  }

  @override
  void dispose() {
    _widthController.dispose();
    _heightController.dispose();
    super.dispose();
  }

  Future<void> _scanFolder() async {
    if (!mounted) return;
    setState(() {
      _scanning = true;
      _error = null;
    });
    final images = await ImageToolsService.listImages(
      widget.folderPath,
      recursive: _recursive,
      isCancelled: () => !mounted,
    );
    if (!mounted) return;
    setState(() {
      _folderImages = images;
      _scanning = false;
    });
  }

  List<String> get _targets =>
      _useSelection ? _selectedImages : _folderImages;

  int? _parseDimension(TextEditingController controller) {
    final text = controller.text.trim();
    if (text.isEmpty) return null;
    return int.tryParse(text);
  }

  Future<void> _run() async {
    if (_busy) return;
    final width = _parseDimension(_widthController);
    final height = _parseDimension(_heightController);
    final widthInvalid =
        _widthController.text.trim().isNotEmpty && (width == null || width <= 0);
    final heightInvalid = _heightController.text.trim().isNotEmpty &&
        (height == null || height <= 0);
    if (widthInvalid || heightInvalid) {
      setState(() {
        _error = tr(context, 'image_tools_invalid_size');
        _result = null;
      });
      return;
    }
    final format = _format;
    final resizes = width != null || height != null;
    final converts = format != ImageOutputFormat.keep;
    final rotates = _rotationQuarterTurns % 4 != 0;
    if (!resizes && !converts && !rotates) {
      setState(() {
        _error = tr(context, 'image_tools_need_action');
        _result = null;
      });
      return;
    }
    final targets = _targets;
    if (targets.isEmpty) return;
    final options = ImageConversionOptions(
      width: width,
      height: height,
      keepAspectRatio: _keepAspect,
      rotationQuarterTurns: _rotationQuarterTurns,
      format: format,
      quality: _quality.round(),
    );
    setState(() {
      _busy = true;
      _cancelRequested = false;
      _completed = 0;
      _total = targets.length;
      _currentName = null;
      _error = null;
      _result = null;
      _failures = const [];
    });
    var completed = 0;
    var failed = 0;
    final failures = <String>[];
    for (final path in targets) {
      if (_cancelRequested || !mounted) break;
      setState(() => _currentName = p.basename(path));
      try {
        final sameFolder = p.normalize(p.dirname(path)) ==
            p.normalize(widget.folderPath);
        final outputDir = sameFolder ? widget.folderPath : p.dirname(path);
        await ImageToolsService.processFile(
          path,
          outputDir: outputDir,
          options: options,
        );
        completed++;
      } catch (error) {
        failed++;
        failures.add('${p.basename(path)}: $error');
      }
      if (!mounted) break;
      setState(() {
        _completed = completed;
        _failures = List<String>.from(failures);
      });
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _currentName = null;
      if (completed > 0) _changed = true;
      if (_cancelRequested) {
        _result = tr(context, 'image_tools_cancelled');
      } else {
        _result =
            '${tr(context, 'image_tools_done')}: $completed ${tr(context, 'image_tools_processed')}, $failed ${tr(context, 'image_tools_failed')}';
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final targets = _targets;
    final busy = _busy;
    return AlertDialog(
      title: Row(
        children: [
          Icon(Icons.image_outlined, color: scheme.primary),
          const SizedBox(width: 10),
          Expanded(child: Text(tr(context, 'image_tools_title'))),
        ],
      ),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.folderPath,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: 12),
              Text(
                tr(context, 'image_tools_scope'),
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  ChoiceChip(
                    label: Text(
                      '${tr(context, 'image_tools_selection')} (${_selectedImages.length})',
                    ),
                    selected: _useSelection,
                    onSelected: busy || _selectedImages.isEmpty
                        ? null
                        : (_) => setState(() => _useSelection = true),
                  ),
                  ChoiceChip(
                    label: Text(
                      '${tr(context, 'image_tools_folder')} (${_folderImages.length})',
                    ),
                    selected: !_useSelection,
                    onSelected: busy
                        ? null
                        : (_) => setState(() => _useSelection = false),
                  ),
                ],
              ),
              if (!_useSelection)
                CheckboxListTile(
                  value: _recursive,
                  onChanged: busy
                      ? null
                      : (value) {
                          setState(() => _recursive = value ?? false);
                          _scanFolder();
                        },
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  dense: true,
                  title: Text(tr(context, 'image_tools_recursive')),
                ),
              const SizedBox(height: 4),
              if (_scanning || _busy)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _busy
                              ? '${_currentName ?? ''}  ($_completed / $_total)'
                              : tr(context, 'image_tools_scanning'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                ),
              if (_busy)
                LinearProgressIndicator(
                  value: _total > 0 ? _completed / _total : null,
                ),
              if (targets.isEmpty && !_scanning && !_busy)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Text(
                    tr(context, 'image_tools_none'),
                    style: TextStyle(color: scheme.error, fontSize: 12.5),
                  ),
                )
              else
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Text(
                    '${tr(context, 'image_tools_found')}: ${targets.length}',
                    style: TextStyle(
                      fontSize: 12,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              const Divider(height: 18),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _widthController,
                      enabled: !busy,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: InputDecoration(
                        isDense: true,
                        labelText: tr(context, 'image_tools_width'),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _heightController,
                      enabled: !busy,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: InputDecoration(
                        isDense: true,
                        labelText: tr(context, 'image_tools_height'),
                      ),
                    ),
                  ),
                ],
              ),
              CheckboxListTile(
                value: _keepAspect,
                onChanged: busy
                    ? null
                    : (value) => setState(() => _keepAspect = value ?? true),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                dense: true,
                title: Text(tr(context, 'image_tools_keep_aspect')),
              ),
              Text(
                tr(context, 'image_tools_size_hint'),
                style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: 12),
              Text(
                tr(context, 'image_tools_rotation'),
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 6),
              SegmentedButton<int>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: 0, label: Text('0°')),
                  ButtonSegment(value: 1, label: Text('90°')),
                  ButtonSegment(value: 2, label: Text('180°')),
                  ButtonSegment(value: 3, label: Text('270°')),
                ],
                selected: {_rotationQuarterTurns},
                onSelectionChanged: busy
                    ? null
                    : (selection) => setState(
                          () => _rotationQuarterTurns = selection.first,
                        ),
              ),
              const SizedBox(height: 4),
              Text(
                tr(context, 'image_tools_rotation_hint'),
                style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<ImageOutputFormat>(
                value: _format,
                decoration: InputDecoration(
                  isDense: true,
                  labelText: tr(context, 'image_tools_format'),
                ),
                items: [
                  for (final format in ImageOutputFormat.values)
                    DropdownMenuItem(
                      value: format,
                      child: Text(tr(context, format.labelKey)),
                    ),
                ],
                onChanged: busy
                    ? null
                    : (value) {
                        if (value != null) setState(() => _format = value);
                      },
              ),
              if (_format == ImageOutputFormat.jpg ||
                  _format == ImageOutputFormat.webp ||
                  _format == ImageOutputFormat.keep) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${tr(context, 'image_tools_quality')}: ${_quality.round()}',
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                    Expanded(
                      child: Slider(
                        value: _quality,
                        min: 10,
                        max: 100,
                        divisions: 18,
                        onChanged: busy
                            ? null
                            : (value) => setState(() => _quality = value),
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 4),
              Text(
                tr(context, 'image_tools_output_note'),
                style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(
                  _error!,
                  style: TextStyle(color: scheme.error, fontSize: 12.5),
                ),
              ],
              if (_result != null) ...[
                const SizedBox(height: 8),
                Text(
                  _result!,
                  style: TextStyle(
                    color: scheme.primary,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
              if (_failures.isNotEmpty) ...[
                const SizedBox(height: 6),
                SelectableText(
                  _failures.take(4).join('\n'),
                  style: TextStyle(color: scheme.error, fontSize: 11),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        if (busy)
          TextButton(
            onPressed: () => setState(() => _cancelRequested = true),
            child: Text(tr(context, 'op_cancel')),
          )
        else ...[
          TextButton(
            onPressed: () => Navigator.pop(context, _changed),
            child: Text(tr(context, 'close')),
          ),
          FilledButton.icon(
            onPressed: targets.isEmpty || _scanning ? null : _run,
            icon: const Icon(Icons.play_arrow, size: 18),
            label: Text(tr(context, 'image_tools_run')),
          ),
        ],
      ],
    );
  }
}
