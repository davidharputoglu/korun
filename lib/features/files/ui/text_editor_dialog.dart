import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/i18n/l10n.dart';

class TextEditorDialog extends StatefulWidget {
  const TextEditorDialog({super.key, required this.path});

  final String path;

  @override
  State<TextEditorDialog> createState() => _TextEditorDialogState();
}

class _TextEditorDialogState extends State<TextEditorDialog> {
  final TextEditingController _controller = TextEditingController();
  bool _loading = true;
  bool _saving = false;
  bool _dirty = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final file = File(widget.path);
      final length = await file.length();
      if (length > 4 * 1024 * 1024) {
        if (!mounted) return;
        setState(() {
          _loading = false;
          _error = tr(context, 'tools_editor_too_large');
        });
        return;
      }
      final bytes = await file.readAsBytes();
      final text = utf8.decode(bytes, allowMalformed: false);
      if (!mounted) return;
      _controller.text = text;
      _controller.addListener(() {
        if (!_dirty && mounted) setState(() => _dirty = true);
      });
      setState(() => _loading = false);
    } on FormatException {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = tr(context, 'tools_editor_binary');
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '$error';
      });
    }
  }

  Future<void> _save() async {
    if (_saving || _loading || _error != null) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await File(widget.path).writeAsString(_controller.text, flush: true);
      if (!mounted) return;
      setState(() {
        _saving = false;
        _dirty = false;
      });
      Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = '$error';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AlertDialog(
      title: Row(
        children: [
          Icon(Icons.edit_document, color: scheme.primary),
          const SizedBox(width: 10),
          Expanded(child: Text(tr(context, 'tools_editor_title'))),
        ],
      ),
      content: SizedBox(
        width: 760,
        height: 500,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SelectableText(
              widget.path,
              style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 8),
            if (_loading)
              const Expanded(child: Center(child: CircularProgressIndicator()))
            else if (_error != null && _controller.text.isEmpty)
              Expanded(
                child: Center(
                  child: Text(
                    _error!,
                    style: TextStyle(color: scheme.error, fontSize: 12.5),
                    textAlign: TextAlign.center,
                  ),
                ),
              )
            else
              Expanded(
                child: CallbackShortcuts(
                  bindings: {
                    const SingleActivator(LogicalKeyboardKey.keyS, control: true): _save,
                  },
                  child: Focus(
                    autofocus: true,
                    child: TextField(
                      controller: _controller,
                      maxLines: null,
                      expands: true,
                      textAlignVertical: TextAlignVertical.top,
                      style: const TextStyle(fontFamily: 'monospace', fontSize: 12.5),
                      decoration: const InputDecoration(
                        border: OutlineInputBorder(),
                        contentPadding: EdgeInsets.all(10),
                      ),
                    ),
                  ),
                ),
              ),
            if (_error != null && _controller.text.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(_error!, style: TextStyle(color: scheme.error, fontSize: 11.5)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(tr(context, 'cancel')),
        ),
        FilledButton(
          onPressed: _loading || _saving || _error != null ? null : _save,
          child: Text(tr(context, 'save')),
        ),
      ],
    );
  }
}
