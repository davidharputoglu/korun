import 'dart:io';

import 'package:flutter/material.dart';

import '../../../core/i18n/l10n.dart';
import '../../../core/utils/file_utils.dart';
import '../data/models/file_entry.dart';
import '../data/services/file_system_service.dart';
import '../data/services/file_tools_service.dart';

class PropertiesDialog extends StatefulWidget {
  const PropertiesDialog({
    super.key,
    required this.entry,
    required this.fs,
    required this.languageCode,
  });

  final FileEntry entry;
  final FileSystemService fs;
  final String languageCode;

  @override
  State<PropertiesDialog> createState() => _PropertiesDialogState();
}

class _PropertiesDialogState extends State<PropertiesDialog> {
  int _bits = 0;
  bool _recursive = false;
  String _savedOwnerGroup = '';
  int? _folderSize;
  bool _sizeLoading = false;
  late final TextEditingController _ownerController;
  bool _readOnly = false;
  bool _savedReadOnly = false;
  bool _loading = true;
  bool _busy = false;
  bool _changed = false;
  String? _error;
  String? _message;

  bool get _isPosix => Platform.isLinux || Platform.isMacOS;

  @override
  void initState() {
    super.initState();
    _ownerController = TextEditingController();
    _loadPermissions();
    if (widget.entry.isDir) _loadFolderSize();
  }

  @override
  void dispose() {
    _ownerController.dispose();
    super.dispose();
  }

  Future<void> _loadFolderSize() async {
    if (!mounted) return;
    setState(() => _sizeLoading = true);
    try {
      final size = await FileToolsService.folderSize(widget.entry.path);
      if (!mounted) return;
      setState(() {
        _folderSize = size;
        _sizeLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _sizeLoading = false);
    }
  }

  Future<void> _loadPermissions() async {
    try {
      if (_isPosix) {
        final bits = await widget.fs.permissionBits(widget.entry.path);
        if (!mounted) return;
        setState(() {
          _bits = bits;
          _loading = false;
        });
        final ownerGroup = await widget.fs.ownerGroup(widget.entry.path);
        if (mounted && ownerGroup.isNotEmpty) {
          _savedOwnerGroup = ownerGroup;
          _ownerController.text = ownerGroup;
        }
      } else if (Platform.isWindows) {
        final readOnly = await widget.fs.isReadOnly(widget.entry.path);
        if (!mounted) return;
        setState(() {
          _readOnly = readOnly;
          _savedReadOnly = readOnly;
          _loading = false;
        });
      } else {
        setState(() => _loading = false);
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  bool _hasBit(int bit) => (_bits & bit) != 0;

  void _toggleBit(int bit, bool value) {
    setState(() {
      _bits = value ? (_bits | bit) : (_bits & ~bit);
      _message = null;
      _error = null;
    });
  }

  Future<void> _applyPosix() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _message = null;
    });
    try {
      await widget.fs.setPermissionBits(
        widget.entry.path,
        _bits,
        recursive: _recursive,
      );
      final ownerGroup = _ownerController.text.trim();
      if (_isPosix &&
          ownerGroup.isNotEmpty &&
          ownerGroup != _savedOwnerGroup) {
        await widget.fs.setOwnerGroup(
          widget.entry.path,
          ownerGroup,
          recursive: _recursive,
        );
        _savedOwnerGroup = ownerGroup;
      }
      if (!mounted) return;
      setState(() {
        _busy = false;
        _changed = true;
        _message = tr(context, 'permissions_saved');
      });
    } catch (error) {
      if (!mounted) return;
      final message = '$error'.trim();
      setState(() {
        _busy = false;
        _error = message.isEmpty
            ? tr(context, 'permissions_failed')
            : '${tr(context, 'permissions_failed')}\n$message';
      });
    }
  }

  Future<void> _applyReadOnly() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _message = null;
    });
    try {
      await widget.fs.setReadOnly(widget.entry.path, _readOnly);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _savedReadOnly = _readOnly;
        _changed = true;
        _message = tr(context, 'permissions_saved');
      });
    } catch (error) {
      if (!mounted) return;
      final message = '$error'.trim();
      setState(() {
        _busy = false;
        _error = message.isEmpty
            ? tr(context, 'permissions_failed')
            : '${tr(context, 'permissions_failed')}\n$message';
      });
    }
  }

  Future<void> _openWith() async {
    if (_busy) return;
    setState(() {
      _error = null;
      _message = null;
    });
    try {
      if (Platform.isWindows) {
        await widget.fs.openWith(widget.entry.path);
        return;
      }
      final apps = await widget.fs.availableOpenWithApps(
        widget.entry.path,
        locale: widget.languageCode,
      );
      if (!mounted) return;
      if (apps.isEmpty) {
        setState(() => _error = tr(context, 'no_open_with_apps'));
        return;
      }
      final app = await showDialog<OpenWithApp>(
        context: context,
        builder: (dialogContext) => SimpleDialog(
          title: Text(tr(dialogContext, 'open_with')),
          children: [
            for (final candidate in apps)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(dialogContext, candidate),
                child: Text(candidate.name),
              ),
          ],
        ),
      );
      if (app != null) await widget.fs.launchWith(app, widget.entry.path);
    } catch (error) {
      if (mounted) {
        setState(
          () => _error = '${tr(context, 'open_with_failed')}: $error',
        );
      }
    }
  }

  Widget _permissionRow(
    BuildContext context, {
    required String label,
    required int readBit,
    required int writeBit,
    required int executeBit,
  }) {
    Widget box(int bit) => SizedBox(
          width: 58,
          child: Center(
            child: Checkbox(
              value: _hasBit(bit),
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              onChanged: _busy
                  ? null
                  : (value) => _toggleBit(bit, value ?? false),
            ),
          ),
        );
    return Row(
      children: [
        Expanded(
          child: Text(label, style: const TextStyle(fontSize: 12.5)),
        ),
        box(readBit),
        box(writeBit),
        box(executeBit),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final e = widget.entry;
    final octal = _bits.toRadixString(8).padLeft(3, '0');
    return AlertDialog(
      title: Text(tr(context, 'properties')),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SelectableText('${tr(context, 'name')} ${e.name}'),
              SelectableText('${tr(context, 'path')} ${e.path}'),
              if (!e.isDir)
                SelectableText(
                  '${tr(context, 'size')} ${formatSize(e.size, Localizations.localeOf(context))}',
                )
              else
                SelectableText(
                  '${tr(context, 'size')} ${_sizeLoading ? '…' : formatSize(_folderSize ?? 0, Localizations.localeOf(context))}',
                ),
              SelectableText('${tr(context, 'modified')} ${formatDate(e.modified)}'),
              SelectableText('${tr(context, 'accessed')} ${formatDate(e.accessed)}'),
              const SizedBox(height: 12),
              const Divider(height: 1),
              const SizedBox(height: 12),
              Text(
                tr(context, 'permissions'),
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 6),
              if (_loading)
                const Padding(
                  padding: EdgeInsets.all(8),
                  child: Center(
                    child: SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                )
              else if (_isPosix) ...[
                Row(
                  children: [
                    const Expanded(child: SizedBox()),
                    SizedBox(
                      width: 58,
                      child: Center(
                        child: Text(
                          tr(context, 'perm_read'),
                          style: const TextStyle(fontSize: 11),
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 58,
                      child: Center(
                        child: Text(
                          tr(context, 'perm_write'),
                          style: const TextStyle(fontSize: 11),
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 58,
                      child: Center(
                        child: Text(
                          tr(context, 'perm_execute'),
                          style: const TextStyle(fontSize: 11),
                        ),
                      ),
                    ),
                  ],
                ),
                _permissionRow(
                  context,
                  label: tr(context, 'perm_owner'),
                  readBit: 0x100,
                  writeBit: 0x80,
                  executeBit: 0x40,
                ),
                _permissionRow(
                  context,
                  label: tr(context, 'perm_group'),
                  readBit: 0x20,
                  writeBit: 0x10,
                  executeBit: 0x8,
                ),
                _permissionRow(
                  context,
                  label: tr(context, 'perm_others'),
                  readBit: 0x4,
                  writeBit: 0x2,
                  executeBit: 0x1,
                ),
                const SizedBox(height: 4),
                Text(
                  octal,
                  style: TextStyle(
                    fontSize: 12,
                    fontFamily: 'monospace',
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _ownerController,
                  enabled: !_busy,
                  decoration: InputDecoration(
                    isDense: true,
                    labelText: tr(context, 'owner_group'),
                    hintText: tr(context, 'owner_group_hint'),
                  ),
                ),
                CheckboxListTile(
                  value: _recursive,
                  onChanged: _busy
                      ? null
                      : (value) =>
                          setState(() => _recursive = value ?? false),
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  dense: true,
                  title: Text(tr(context, 'recursive')),
                ),
                const SizedBox(height: 8),
                FilledButton.icon(
                  onPressed: _busy ? null : _applyPosix,
                  icon: const Icon(Icons.check, size: 18),
                  label: Text(tr(context, 'permissions_apply')),
                ),
              ] else if (Platform.isWindows) ...[
                CheckboxListTile(
                  value: _readOnly,
                  onChanged: _busy
                      ? null
                      : (value) => setState(() {
                            _readOnly = value ?? false;
                            _message = null;
                            _error = null;
                          }),
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  dense: true,
                  title: Text(tr(context, 'read_only')),
                ),
                const SizedBox(height: 8),
                FilledButton.icon(
                  onPressed: _busy || _readOnly == _savedReadOnly
                      ? null
                      : _applyReadOnly,
                  icon: const Icon(Icons.check, size: 18),
                  label: Text(tr(context, 'permissions_apply')),
                ),
              ],
              if (_message != null) ...[
                const SizedBox(height: 8),
                Text(
                  _message!,
                  style: TextStyle(
                    color: scheme.primary,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(
                  _error!,
                  style: TextStyle(color: scheme.error, fontSize: 12.5),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        if (!e.isDir)
          TextButton(
            onPressed: _busy ? null : _openWith,
            child: Text(tr(context, 'open_with')),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context, _changed),
          child: Text(tr(context, 'close')),
        ),
      ],
    );
  }
}
