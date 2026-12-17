import 'package:flutter/material.dart';

import '../../../core/i18n/l10n.dart';
import '../../../core/utils/file_utils.dart';
import '../data/models/trash_entry.dart';
import '../data/services/trash_service.dart';

class TrashDialog extends StatefulWidget {
  const TrashDialog({super.key, required this.service});

  final TrashService service;

  @override
  State<TrashDialog> createState() => _TrashDialogState();
}

class _TrashDialogState extends State<TrashDialog> {
  List<TrashEntry>? _entries;
  bool _changed = false;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final entries = await widget.service.list();
    if (!mounted) return;
    setState(() => _entries = entries);
  }

  Future<void> _restore(TrashEntry entry) async {
    try {
      await widget.service.restore(entry);
      _changed = true;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tr(context, 'trash_restored'))),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${tr(context, 'operation_failed')}: $error')),
        );
      }
    }
    await _reload();
  }

  Future<void> _deleteForever(TrashEntry entry) async {
    try {
      await widget.service.deleteEntry(entry);
      _changed = true;
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${tr(context, 'operation_failed')}: $error')),
        );
      }
    }
    await _reload();
  }

  Future<void> _empty() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(tr(dialogContext, 'empty_trash')),
        content: Text(tr(dialogContext, 'confirm_empty_trash')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(tr(dialogContext, 'cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(tr(dialogContext, 'empty_trash')),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await widget.service.empty();
      _changed = true;
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${tr(context, 'operation_failed')}: $error')),
        );
      }
    }
    await _reload();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final entries = _entries;
    return AlertDialog(
      title: Row(
        children: [
          Icon(Icons.delete_outline, color: scheme.primary),
          const SizedBox(width: 10),
          Expanded(child: Text(tr(context, 'trash'))),
          if (entries != null && entries.isNotEmpty)
            TextButton(
              onPressed: _empty,
              child: Text(tr(context, 'empty_trash')),
            ),
        ],
      ),
      content: SizedBox(
        width: 480,
        height: 340,
        child: entries == null
            ? const Center(child: CircularProgressIndicator())
            : entries.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.delete_outline, size: 40, color: scheme.outline),
                        const SizedBox(height: 8),
                        Text(
                          tr(context, 'trash_empty'),
                          style: TextStyle(color: scheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                  )
                : ListView.separated(
                    itemCount: entries.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final entry = entries[index];
                      return ListTile(
                        dense: true,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                        leading: Icon(
                          entry.isDir
                              ? Icons.folder_outlined
                              : Icons.insert_drive_file_outlined,
                          color: scheme.onSurfaceVariant,
                        ),
                        title: Text(
                          entry.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          '${formatDate(entry.deletedAt)} · ${entry.originalPath}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: tr(context, 'restore'),
                              icon: const Icon(Icons.restore, size: 18),
                              onPressed: () => _restore(entry),
                            ),
                            IconButton(
                              tooltip: tr(context, 'delete'),
                              icon: const Icon(Icons.delete_forever, size: 18),
                              onPressed: () => _deleteForever(entry),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, _changed),
          child: Text(tr(context, 'cancel')),
        ),
      ],
    );
  }
}
