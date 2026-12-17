import 'dart:io';

import 'package:flutter/material.dart';

import '../../../core/i18n/l10n.dart';
import '../data/services/network_service.dart';

class NetworkDialog extends StatefulWidget {
  const NetworkDialog({super.key});

  @override
  State<NetworkDialog> createState() => _NetworkDialogState();
}

class _NetworkDialogState extends State<NetworkDialog> {
  final _service = NetworkService();
  final _addressController = TextEditingController();
  List<NetworkLocation>? _locations;
  List<NetworkLocation>? _shares;
  String? _sharesServer;
  bool _sharesLoading = false;
  bool _busy = false;
  bool _gvfsMissing = false;
  bool _installingTools = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _discover();
  }

  @override
  void dispose() {
    _addressController.dispose();
    super.dispose();
  }

  Future<void> _discover() async {
    final locations = await _service.discover();
    if (!mounted) return;
    setState(() => _locations = locations);
  }

  Future<void> _loadShares(String server, String title) async {
    setState(() {
      _sharesServer = title;
      _shares = null;
      _sharesLoading = true;
      _error = null;
      _gvfsMissing = false;
      _busy = true;
    });
    try {
      final shares = await _service.listShares(server);
      if (!mounted) return;
      setState(() {
        _shares = shares;
        _sharesLoading = false;
        _busy = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _shares = const [];
        _sharesLoading = false;
        _busy = false;
        _gvfsMissing = error is NetworkException && error.gvfsMissing;
        _error = _errorText(error);
      });
    }
  }

  Future<void> _openShare(NetworkLocation location) async {
    if (location.localPath != null) {
      Navigator.pop(context, location.localPath);
      return;
    }
    await _openAddress(location.address);
  }

  Future<void> _openAddress(String raw, {String? title}) async {
    final input = raw.trim();
    if (input.isEmpty || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _gvfsMissing = false;
    });
    try {
      final result = await _service.open(input);
      if (!mounted) return;
      if (result.path != null) {
        Navigator.pop(context, result.path);
        return;
      }
      final server = result.server!;
      setState(() => _busy = false);
      await _loadShares(server, title ?? server);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _gvfsMissing = error is NetworkException && error.gvfsMissing;
        _error = _errorText(error);
      });
    }
  }

  Future<void> _installTools() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _installingTools = true;
      _error = null;
    });
    try {
      await _service.installGvfsSmb();
      if (!mounted) return;
      setState(() {
        _busy = false;
        _installingTools = false;
        _gvfsMissing = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _installingTools = false;
        _gvfsMissing = error is NetworkException && error.gvfsMissing;
        _error = _errorText(error);
      });
    }
  }

  String _errorText(Object error) {
    if (error is NetworkException && error.pkexecMissing) {
      return tr(context, 'network_pkexec_missing');
    }
    if (error is NetworkException && error.gvfsMissing) {
      return tr(context, 'network_gvfs_missing');
    }
    final message = error is NetworkException ? error.message : '$error';
    return message.trim().isEmpty
        ? tr(context, 'network_failed')
        : '${tr(context, 'network_failed')}\n$message';
  }

  void _backToLocations() {
    setState(() {
      _sharesServer = null;
      _shares = null;
      _sharesLoading = false;
      _error = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final locations = _locations;
    return AlertDialog(
      title: Row(
        children: [
          Icon(Icons.lan_outlined, color: scheme.primary),
          const SizedBox(width: 10),
          Expanded(child: Text(tr(context, 'network'))),
        ],
      ),
      content: SizedBox(
        width: 540,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _addressController,
                      autofocus: true,
                      decoration: InputDecoration(
                        labelText: tr(context, 'network_address'),
                        hintText: tr(context, 'network_address_hint'),
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                      onSubmitted: (value) => _openAddress(value),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: _busy
                        ? null
                        : () => _openAddress(_addressController.text),
                    child: Text(tr(context, 'network_open')),
                  ),
                ],
              ),
              if (Platform.isLinux) ...[
                const SizedBox(height: 6),
                Text(
                  tr(context, 'network_linux_hint'),
                  style: TextStyle(
                    fontSize: 11.5,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
              if (_gvfsMissing) ...[
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: _busy ? null : _installTools,
                  icon: _installingTools
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.download, size: 18),
                  label: Text(tr(context, 'network_install_tools')),
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(
                  _error!,
                  style: TextStyle(color: scheme.error, fontSize: 12.5),
                ),
              ],
              if (_sharesServer != null) ...[
                const SizedBox(height: 14),
                Row(
                  children: [
                    IconButton(
                      tooltip: tr(context, 'network_back'),
                      padding: EdgeInsets.zero,
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.arrow_back, size: 18),
                      onPressed: _busy ? null : _backToLocations,
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        '${tr(context, 'network_shares')} $_sharesServer',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
                if (_sharesLoading)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Row(
                      children: [
                        const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                        const SizedBox(width: 10),
                        Text(tr(context, 'network_loading_shares')),
                      ],
                    ),
                  )
                else if (_shares != null && _shares!.isNotEmpty)
                  for (final share in _shares!)
                    ListTile(
                      dense: true,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                      leading: const Icon(Icons.folder_shared_outlined, size: 20),
                      title: Text(share.name),
                      onTap: _busy ? null : () => _openShare(share),
                    )
                else if (_shares != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Text(tr(context, 'network_no_shares')),
                  ),
              ] else ...[
                const SizedBox(height: 16),
                Text(
                  tr(context, 'network_detected'),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 6),
                if (locations == null)
                  Row(
                    children: [
                      const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                      const SizedBox(width: 10),
                      Text(tr(context, 'network_scanning')),
                    ],
                  )
                else if (locations.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(tr(context, 'network_none_detected')),
                  )
                else
                  for (final location in locations)
                    ListTile(
                      dense: true,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                      leading: Icon(
                        location.kind == NetworkLocationKind.server
                            ? Icons.dns_outlined
                            : Icons.folder_shared_outlined,
                        size: 20,
                      ),
                      title: Text(location.name),
                      subtitle: Text(
                        location.address,
                        style: const TextStyle(fontSize: 11.5),
                      ),
                      onTap: _busy
                          ? null
                          : () => location.kind == NetworkLocationKind.server
                              ? _loadShares(location.address, location.name)
                              : _openShare(location),
                    ),
              ],
            ],
          ),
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
