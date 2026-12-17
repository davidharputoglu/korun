import 'package:flutter/material.dart';

import '../../../core/i18n/l10n.dart';
import '../data/services/file_tools_service.dart';

class CompareDialog extends StatefulWidget {
  const CompareDialog({
    super.key,
    required this.leftPath,
    required this.rightPath,
  });

  final String leftPath;
  final String rightPath;

  @override
  State<CompareDialog> createState() => _CompareDialogState();
}

class _CompareDialogState extends State<CompareDialog> {
  late final TextEditingController _leftController;
  late final TextEditingController _rightController;
  List<CompareEntry> _entries = const [];
  bool _loading = false;
  bool _busy = false;
  bool _scanned = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _leftController = TextEditingController(text: widget.leftPath);
    _rightController = TextEditingController(text: widget.rightPath);
    WidgetsBinding.instance.addPostFrameCallback((_) => _scan());
  }

  @override
  void dispose() {
    _leftController.dispose();
    _rightController.dispose();
    super.dispose();
  }

  Future<void> _scan() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final entries = await FileToolsService.compareDirectories(
        _leftController.text.trim(),
        _rightController.text.trim(),
      );
      if (!mounted) return;
      setState(() {
        _entries = entries;
        _scanned = true;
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

  Future<void> _copy(CompareEntry entry, bool toRight) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final left = _leftController.text.trim();
      final right = _rightController.text.trim();
      await FileToolsService.copyRelative(
        toRight ? left : right,
        toRight ? right : left,
        entry.relativePath,
      );
      if (!mounted) return;
      setState(() => _busy = false);
      await _scan();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = '$error';
      });
    }
  }

  String _statusText(BuildContext context, CompareStatus status) => switch (status) {
        CompareStatus.same => tr(context, 'tools_compare_same'),
        CompareStatus.leftOnly => tr(context, 'tools_compare_left_only'),
        CompareStatus.rightOnly => tr(context, 'tools_compare_right_only'),
        CompareStatus.different => tr(context, 'tools_compare_different'),
      };

  Color _statusColor(BuildContext context, CompareStatus status) {
    final scheme = Theme.of(context).colorScheme;
    return switch (status) {
      CompareStatus.same => scheme.onSurfaceVariant,
      CompareStatus.leftOnly => scheme.primary,
      CompareStatus.rightOnly => scheme.tertiary,
      CompareStatus.different => scheme.error,
    };
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AlertDialog(
      title: Row(
        children: [
          Icon(Icons.compare_arrows, color: scheme.primary),
          const SizedBox(width: 10),
          Expanded(child: Text(tr(context, 'tools_compare_title'))),
        ],
      ),
      content: SizedBox(
        width: 700,
        height: 480,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _leftController,
                    decoration: InputDecoration(
                      labelText: tr(context, 'tools_compare_left'),
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _rightController,
                    decoration: InputDecoration(
                      labelText: tr(context, 'tools_compare_right'),
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  onPressed: _loading || _busy ? null : _scan,
                  icon: const Icon(Icons.search, size: 16),
                  label: Text(tr(context, 'tools_compare_run')),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (_loading)
              const Expanded(
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_error != null)
              Expanded(
                child: Center(
                  child: Text(_error!, style: TextStyle(color: scheme.error, fontSize: 12.5)),
                ),
              )
            else if (_scanned && _entries.isEmpty)
              Expanded(
                child: Center(
                  child: Text(
                    tr(context, 'tools_compare_same'),
                    style: const TextStyle(fontSize: 13),
                  ),
                ),
              )
            else
              Expanded(
                child: ListView.separated(
                  itemCount: _entries.length,
                  separatorBuilder: (_, __) => Divider(height: 1, color: scheme.outlineVariant),
                  itemBuilder: (context, index) {
                    final entry = _entries[index];
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 2),
                      child: Row(
                        children: [
                          Icon(
                            entry.isDirectory
                                ? Icons.folder_outlined
                                : Icons.insert_drive_file_outlined,
                            size: 17,
                            color: scheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  entry.relativePath,
                                  style: const TextStyle(fontSize: 12.5),
                                  overflow: TextOverflow.ellipsis,
                                ),
                                Text(
                                  _statusText(context, entry.status),
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: _statusColor(context, entry.status),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (entry.status == CompareStatus.leftOnly ||
                              entry.status == CompareStatus.different)
                            IconButton(
                              tooltip: tr(context, 'tools_compare_copy_right'),
                              onPressed: _busy ? null : () => _copy(entry, true),
                              icon: const Icon(Icons.arrow_forward, size: 18),
                            ),
                          if (entry.status == CompareStatus.rightOnly ||
                              entry.status == CompareStatus.different)
                            IconButton(
                              tooltip: tr(context, 'tools_compare_copy_left'),
                              onPressed: _busy ? null : () => _copy(entry, false),
                              icon: const Icon(Icons.arrow_back, size: 18),
                            ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            if (_error != null && !_loading) ...[
              const SizedBox(height: 6),
              Text(_error!, style: TextStyle(color: scheme.error, fontSize: 11.5)),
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
