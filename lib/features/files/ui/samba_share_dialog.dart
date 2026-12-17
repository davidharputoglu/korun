import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../../../core/i18n/l10n.dart';
import '../data/services/samba_service.dart';

class SambaShareDialog extends StatefulWidget {
  const SambaShareDialog({super.key, required this.folderPath});

  final String folderPath;

  @override
  State<SambaShareDialog> createState() => _SambaShareDialogState();
}

class _SambaShareDialogState extends State<SambaShareDialog> {
  final _service = SambaService();
  final _nameController = TextEditingController();
  bool _loading = true;
  bool? _installed;
  bool _readOnly = true;
  bool _busy = false;
  String? _error;
  String? _message;
  List<SambaShare> _shares = const [];

  @override
  void initState() {
    super.initState();
    _nameController.text = SambaService.sanitizeShareName(
      p.basename(widget.folderPath),
    );
    _refresh();
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    final installed = await _service.isInstalled();
    final shares = await _service.listShares();
    if (!mounted) return;
    setState(() {
      _installed = installed;
      _shares = shares;
      _loading = false;
    });
  }

  String _errorText(Object error) {
    if (error is SambaException) {
      if (error.pkexecMissing) return tr(context, 'samba_pkexec_missing');
      if (error.notInstalled) return tr(context, 'samba_not_installed');
      final message = error.message.trim();
      return message.isEmpty
          ? tr(context, 'samba_failed')
          : '${tr(context, 'samba_failed')}\n$message';
    }
    return '${tr(context, 'samba_failed')}\n$error';
  }

  Future<void> _install() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _message = null;
    });
    try {
      await _service.installSamba();
      await _refresh();
      if (!mounted) return;
      setState(() {
        _busy = false;
        _installed = true;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = _errorText(error);
      });
    }
  }

  Future<void> _addShare() async {
    if (_busy) return;
    final name = SambaService.sanitizeShareName(_nameController.text);
    if (name.isEmpty) {
      setState(() {
        _error = tr(context, 'samba_name_required');
        _message = null;
      });
      return;
    }
    _nameController.text = name;
    setState(() {
      _busy = true;
      _error = null;
      _message = null;
    });
    try {
      await _service.addShare(
        widget.folderPath,
        name: name,
        readOnly: _readOnly,
      );
      final shares = await _service.listShares();
      String? address;
      try {
        final interfaces = await NetworkInterface.list(
          type: InternetAddressType.IPv4,
          includeLoopback: false,
        );
        for (final interface in interfaces) {
          if (interface.addresses.isNotEmpty) {
            address = '\\\\${interface.addresses.first.address}\\$name';
            break;
          }
        }
      } catch (_) {
        // An address hint is optional.
      }
      if (!mounted) return;
      setState(() {
        _busy = false;
        _shares = shares;
        _message = address == null
            ? tr(context, 'samba_added')
            : '${tr(context, 'samba_added')} — $address';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = _errorText(error);
      });
    }
  }

  Future<void> _removeShare(SambaShare share) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _message = null;
    });
    try {
      await _service.removeShare(share.name);
      final shares = await _service.listShares();
      if (!mounted) return;
      setState(() {
        _busy = false;
        _shares = shares;
        _message = tr(context, 'samba_removed');
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = _errorText(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AlertDialog(
      title: Row(
        children: [
          Icon(Icons.folder_shared_outlined, color: scheme.primary),
          const SizedBox(width: 10),
          Expanded(child: Text(tr(context, 'samba_title'))),
        ],
      ),
      content: SizedBox(
        width: 540,
        child: SingleChildScrollView(
          child: _loading
              ? const Padding(
                  padding: EdgeInsets.all(16),
                  child: Center(child: CircularProgressIndicator()),
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_installed == false) ...[
                      Text(tr(context, 'samba_not_installed')),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        onPressed: _busy ? null : _install,
                        icon: const Icon(Icons.download, size: 18),
                        label: Text(tr(context, 'samba_install_samba')),
                      ),
                    ] else ...[
                      Text(
                        widget.folderPath,
                        style: TextStyle(
                          fontSize: 12,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _nameController,
                        decoration: InputDecoration(
                          labelText: tr(context, 'samba_name'),
                          border: const OutlineInputBorder(),
                          isDense: true,
                        ),
                        onSubmitted: (_) => _addShare(),
                      ),
                      const SizedBox(height: 4),
                      CheckboxListTile(
                        value: _readOnly,
                        onChanged: _busy
                            ? null
                            : (value) =>
                                setState(() => _readOnly = value ?? true),
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        dense: true,
                        title: Text(tr(context, 'samba_read_only')),
                      ),
                      Text(
                        tr(context, 'samba_guest'),
                        style: TextStyle(
                          fontSize: 12,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        tr(context, 'samba_guest_note'),
                        style: TextStyle(
                          fontSize: 12,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        onPressed: _busy ? null : _addShare,
                        icon: const Icon(Icons.share_outlined, size: 18),
                        label: Text(tr(context, 'samba_create')),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        tr(context, 'samba_existing'),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 4),
                      if (_shares.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Text(tr(context, 'samba_none')),
                        )
                      else
                        for (final share in _shares)
                          ListTile(
                            dense: true,
                            contentPadding:
                                const EdgeInsets.symmetric(horizontal: 2),
                            leading: Icon(
                              share.readOnly
                                  ? Icons.folder_shared_outlined
                                  : Icons.folder_open_outlined,
                              size: 20,
                            ),
                            title: Text(share.name),
                            subtitle: Text(
                              '${share.path}${share.readOnly ? ' · ${tr(context, 'samba_read_only')}' : ''}',
                              style: const TextStyle(fontSize: 11.5),
                            ),
                            trailing: IconButton(
                              tooltip: tr(context, 'samba_remove'),
                              icon: const Icon(Icons.delete_outline, size: 18),
                              onPressed:
                                  _busy ? null : () => _removeShare(share),
                            ),
                          ),
                    ],
                    if (_message != null) ...[
                      const SizedBox(height: 10),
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
                      const SizedBox(height: 10),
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
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: Text(tr(context, 'close')),
        ),
      ],
    );
  }
}
