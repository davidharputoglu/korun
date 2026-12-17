import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/i18n/l10n.dart';
import '../data/services/file_tools_service.dart';

class HashDialog extends StatefulWidget {
  const HashDialog({super.key, required this.path});

  final String path;

  @override
  State<HashDialog> createState() => _HashDialogState();
}

class _HashDialogState extends State<HashDialog> {
  final Map<HashAlgorithm, String> _hashes = {};
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _compute();
  }

  Future<void> _compute() async {
    try {
      final results = await Future.wait([
        for (final algorithm in HashAlgorithm.values)
          FileToolsService.hashFile(widget.path, algorithm),
      ]);
      if (!mounted) return;
      setState(() {
        for (var i = 0; i < HashAlgorithm.values.length; i++) {
          _hashes[HashAlgorithm.values[i]] = results[i];
        }
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '${tr(context, 'tools_hash_failed')}\n$error';
      });
    }
  }

  Future<void> _copy(String value) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(content: Text(tr(context, 'copy'))),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AlertDialog(
      title: Row(
        children: [
          Icon(Icons.fingerprint, color: scheme.primary),
          const SizedBox(width: 10),
          Expanded(child: Text(tr(context, 'tools_hash_title'))),
        ],
      ),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SelectableText(
                widget.path,
                style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: 14),
              if (_loading)
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (_error != null)
                Text(_error!, style: TextStyle(color: scheme.error, fontSize: 12.5))
              else
                for (final algorithm in HashAlgorithm.values) ...[
                  Text(
                    tr(
                      context,
                      switch (algorithm) {
                        HashAlgorithm.md5 => 'tools_hash_md5',
                        HashAlgorithm.sha1 => 'tools_hash_sha1',
                        HashAlgorithm.sha256 => 'tools_hash_sha256',
                      },
                    ),
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
                          decoration: BoxDecoration(
                            color: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: SelectableText(
                            _hashes[algorithm] ?? '',
                            style: const TextStyle(fontFamily: 'monospace', fontSize: 11.5),
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: tr(context, 'copy'),
                        icon: const Icon(Icons.copy, size: 17),
                        onPressed: () => _copy(_hashes[algorithm] ?? ''),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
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
