import 'dart:io';

import 'package:flutter/material.dart';

import '../../../core/i18n/l10n.dart';
import '../data/services/credential_service.dart';
import '../data/services/network_service.dart';

class ConnectServerDialog extends StatefulWidget {
  const ConnectServerDialog({super.key});

  @override
  State<ConnectServerDialog> createState() => _ConnectServerDialogState();
}

class _ConnectServerDialogState extends State<ConnectServerDialog> {
  final _service = NetworkService();
  final _savedService = SavedConnectionService();
  final _addressController = TextEditingController();
  final _userController = TextEditingController();
  final _passwordController = TextEditingController();
  final _nameController = TextEditingController();
  List<SavedConnection> _saved = const [];
  bool _busy = false;
  bool _showPassword = false;
  bool _saveConnection = false;
  bool _gvfsMissing = false;
  bool _installingTools = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadSaved();
  }

  @override
  void dispose() {
    _addressController.dispose();
    _userController.dispose();
    _passwordController.dispose();
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _loadSaved() async {
    final saved = await _savedService.list();
    if (!mounted) return;
    setState(() => _saved = saved);
  }

  Future<void> _applySaved(SavedConnection connection) async {
    if (_busy) return;
    final password = await _savedService.passwordFor(connection);
    if (!mounted) return;
    setState(() {
      _addressController.text = connection.address;
      _userController.text = connection.username;
      _passwordController.text = password ?? '';
      _nameController.text = connection.name;
      _saveConnection = false;
      _error = null;
    });
  }

  Future<void> _deleteSaved(SavedConnection connection) async {
    if (_busy) return;
    await _savedService.remove(connection.name);
    await _loadSaved();
  }

  Future<void> _connect() async {
    final address = _addressController.text.trim();
    if (address.isEmpty || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _gvfsMissing = false;
    });
    try {
      final username = _userController.text.trim();
      final password = _passwordController.text;
      final path = await _service.connect(
        address,
        username: username,
        password: password,
      );
      if (_saveConnection) {
        final name = _nameController.text.trim().isEmpty
            ? address
            : _nameController.text.trim();
        try {
          await _savedService.save(
            SavedConnection(
              name: name,
              address: address,
              username: username,
              savePassword: password.isNotEmpty,
            ),
            password,
          );
        } catch (_) {
          // Saving is optional and must not block a successful connection.
        }
      }
      if (!mounted) return;
      Navigator.pop(context, path);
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
      await _connect();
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
        ? tr(context, 'connect_failed')
        : '${tr(context, 'connect_failed')}\n$message';
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AlertDialog(
      title: Row(
        children: [
          Icon(Icons.login, color: scheme.primary),
          const SizedBox(width: 10),
          Expanded(child: Text(tr(context, 'connect_server'))),
        ],
      ),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_saved.isNotEmpty) ...[
                Text(
                  tr(context, 'saved_conn_title'),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 4),
                for (final connection in _saved)
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.history, size: 18),
                    title: Text(connection.name),
                    subtitle: Text(
                      connection.address,
                      style: const TextStyle(fontSize: 11.5),
                    ),
                    onTap: _busy ? null : () => _applySaved(connection),
                    trailing: IconButton(
                      tooltip: tr(context, 'saved_conn_delete'),
                      icon: const Icon(Icons.delete_outline, size: 18),
                      onPressed: _busy
                          ? null
                          : () => _deleteSaved(connection),
                    ),
                  ),
                const SizedBox(height: 8),
              ],
              TextField(
                controller: _addressController,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: tr(context, 'network_address'),
                  hintText: tr(context, 'network_address_hint'),
                  border: const OutlineInputBorder(),
                  isDense: true,
                ),
                onSubmitted: (_) => _connect(),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _userController,
                decoration: InputDecoration(
                  labelText: tr(context, 'connect_username'),
                  border: const OutlineInputBorder(),
                  isDense: true,
                ),
                onSubmitted: (_) => _connect(),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _passwordController,
                obscureText: !_showPassword,
                decoration: InputDecoration(
                  labelText: tr(context, 'connect_password'),
                  border: const OutlineInputBorder(),
                  isDense: true,
                  suffixIcon: IconButton(
                    icon: Icon(
                      _showPassword
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                      size: 18,
                    ),
                    onPressed: () =>
                        setState(() => _showPassword = !_showPassword),
                  ),
                ),
                onSubmitted: (_) => _connect(),
              ),
              const SizedBox(height: 4),
              CheckboxListTile(
                value: _saveConnection,
                onChanged: _busy
                    ? null
                    : (value) =>
                        setState(() => _saveConnection = value ?? false),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                dense: true,
                title: Text(tr(context, 'saved_conn_save')),
              ),
              if (_saveConnection) ...[
                TextField(
                  controller: _nameController,
                  decoration: InputDecoration(
                    labelText: tr(context, 'saved_conn_name'),
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                  onSubmitted: (_) => _connect(),
                ),
                const SizedBox(height: 4),
                Text(
                  tr(context, 'saved_conn_password_saved'),
                  style: TextStyle(
                    fontSize: 11.5,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
              if (Platform.isLinux) ...[
                const SizedBox(height: 8),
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
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: Text(tr(context, 'cancel')),
        ),
        FilledButton(
          onPressed: _busy ? null : _connect,
          child: _busy
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(tr(context, 'connect_button')),
        ),
      ],
    );
  }
}
