import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../../../core/i18n/l10n.dart';
import '../../../core/utils/file_utils.dart';
import '../data/services/file_tools_service.dart';

class DuplicatesDialog extends StatefulWidget {
  const DuplicatesDialog({super.key, required this.folderPath});

  final String folderPath;

  @override
  State<DuplicatesDialog> createState() => _DuplicatesDialogState();
}

class _DuplicatesDialogState extends State<DuplicatesDialog> {
  List<DuplicateGroup> _groups = const [];
  final Set<String> _selected = {};
  bool _scanning = true;
  bool _cancelled = false;
  bool _busy = false;
  int _scanned = 0;
  String? _error;
  String? _message;

  @override
  void initState() {
    super.initState();
    _scan();
  }

  Future<void> _scan() async {
    setState(() {
      _scanning = true;
      _cancelled = false;
      _error = null;
      _message = null;
      _selected.clear();
      _scanned = 0;
    });
    try {
      final groups = await FileToolsService.findDuplicates(
        widget.folderPath,
        onProgress: (count) {
          if (mounted) setState(() => _scanned = count);
        },
        isCancelled: () => _cancelled,
      );
      if (!mounted) return;
      setState(() {
        _groups = groups;
        _scanning = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _scanning = false;
        _error = '$error';
      });
    }
  }

  int get _wastedBytes {
    var total = 0;
    for (final group in _groups) {
      total += group.size * (group.files.length - 1);
    }
    return total;
  }

  Future<void> _deleteSelected() async {
    if (_selected.isEmpty || _busy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(tr(dialogContext, 'tools_duplicates_delete_confirm')),
        content: Text('${_selected.length} · ${tr(dialogContext, 'delete')}'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(tr(dialogContext, 'cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(tr(dialogContext, 'delete')),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    setState(() {
      _busy = true;
      _error = null;
      _message = null;
    });
    var deleted = 0;
    final failures = <String>[];
    for (final path in _selected.toList()) {
      try {
        await File(path).delete();
        deleted++;
      } catch (error) {
        failures.add('${p.basename(path)}: $error');
      }
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _message = failures.isEmpty ? '$deleted' : failures.join('\n');
      if (failures.isNotEmpty) _error = failures.join('\n');
    });
    await _scan();
    if (!mounted) return;
    if (failures.isEmpty) {
      setState(() => _message = '${tr(context, 'delete')} ($deleted)');
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final locale = Localizations.localeOf(context);
    return AlertDialog(
      title: Row(
        children: [
          Icon(Icons.content_copy_outlined, color: scheme.primary),
          const SizedBox(width: 10),
          Expanded(child: Text(tr(context, 'tools_duplicates_title'))),
        ],
      ),
      content: SizedBox(
        width: 620,
        height: 460,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.folderPath,
              style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 8),
            if (_scanning) ...[
              LinearProgressIndicator(minHeight: 4),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${tr(context, 'tools_duplicates_scanning')} ($_scanned)',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                  TextButton(
                    onPressed: () {
                      _cancelled = true;
                      setState(() {});
                    },
                    child: Text(tr(context, 'cancel')),
                  ),
                ],
              ),
            ] else ...[
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _groups.isEmpty
                          ? tr(context, 'tools_duplicates_none')
                          : '${tr(context, 'tools_duplicates_found')}: ${_groups.length} · '
                              '${tr(context, 'tools_duplicates_wasted')} ${formatSize(_wastedBytes, locale)}',
                      style: TextStyle(
                        fontSize: 12,
                        color: _groups.isEmpty ? scheme.onSurfaceVariant : scheme.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: _busy ? null : _scan,
                    icon: const Icon(Icons.refresh, size: 16),
                    label: Text(tr(context, 'refresh')),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Expanded(
                child: _groups.isEmpty
                    ? const SizedBox.shrink()
                    : ListView.builder(
                        itemCount: _groups.length,
                        itemBuilder: (context, groupIndex) {
                          final group = _groups[groupIndex];
                          return Card(
                            margin: const EdgeInsets.only(bottom: 8),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Column(
                                children: [
                                  for (var i = 0; i < group.files.length; i++)
                                    CheckboxListTile(
                                      dense: true,
                                      contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                                      controlAffinity: ListTileControlAffinity.leading,
                                      value: i == 0 ? false : _selected.contains(group.files[i]),
                                      onChanged: _busy || i == 0
                                          ? null
                                          : (checked) {
                                              setState(() {
                                                if (checked ?? false) {
                                                  _selected.add(group.files[i]);
                                                } else {
                                                  _selected.remove(group.files[i]);
                                                }
                                              });
                                            },
                                      title: Text(
                                        p.basename(group.files[i]),
                                        style: const TextStyle(fontSize: 12.5),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      subtitle: Text(
                                        i == 0
                                            ? '${tr(context, 'tools_duplicates_kept')} · ${formatSize(group.size, locale)}'
                                            : '${group.files[i]} · ${formatSize(group.size, locale)}',
                                        style: const TextStyle(fontSize: 10.5),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${_selected.length} · ${tr(context, 'tools_duplicates_delete_selected')}',
                      style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant),
                    ),
                  ),
                  FilledButton.icon(
                    onPressed: _busy || _selected.isEmpty ? null : _deleteSelected,
                    icon: const Icon(Icons.delete_outline, size: 17),
                    label: Text(tr(context, 'tools_duplicates_delete_selected')),
                  ),
                ],
              ),
            ],
            if (_message != null) ...[
              const SizedBox(height: 6),
              Text(_message!, style: TextStyle(fontSize: 11.5, color: scheme.primary)),
            ],
            if (_error != null) ...[
              const SizedBox(height: 6),
              Text(_error!, style: TextStyle(fontSize: 11.5, color: scheme.error)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(tr(context, 'close')),
        ),
      ],
    );
  }
}
