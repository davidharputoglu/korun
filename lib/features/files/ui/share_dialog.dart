import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/i18n/l10n.dart';
import '../data/services/share_service.dart';

class ShareDialog extends StatefulWidget {
  const ShareDialog({super.key, required this.paths});

  final List<String> paths;

  @override
  State<ShareDialog> createState() => _ShareDialogState();
}

class _ShareDialogState extends State<ShareDialog> {
  final _service = ShareService();
  List<String>? _urls;
  String? _error;
  bool _stopping = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    try {
      final urls = await _service.start(widget.paths);
      if (!mounted) return;
      setState(() => _urls = urls);
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = tr(context, 'share_failed'));
    }
  }

  Future<void> _stopAndClose() async {
    if (_stopping) return;
    setState(() => _stopping = true);
    await _service.stop();
    if (mounted) Navigator.pop(context);
  }

  Future<void> _copy(String url) async {
    await Clipboard.setData(ClipboardData(text: url));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr(context, 'share_copied'))),
      );
    }
  }

  @override
  void dispose() {
    _service.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final urls = _urls;
    return AlertDialog(
      title: Row(
        children: [
          Icon(Icons.share_outlined, color: scheme.primary),
          const SizedBox(width: 10),
          Expanded(child: Text(tr(context, 'share_title'))),
        ],
      ),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_error != null)
                Text(
                  _error!,
                  style: TextStyle(color: scheme.error),
                )
              else if (urls == null)
                Row(
                  children: [
                    const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    const SizedBox(width: 12),
                    Text(tr(context, 'share_starting')),
                  ],
                )
              else ...[
                Text(
                  tr(context, 'share_active'),
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: scheme.primary,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  tr(context, 'share_hint'),
                  style: TextStyle(
                    fontSize: 12,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
                for (final url in urls)
                  Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.only(left: 10),
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerHighest.withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: scheme.outlineVariant.withValues(alpha: 0.7),
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: SelectableText(
                            url,
                            style: const TextStyle(
                              fontSize: 12,
                              fontFamily: 'monospace',
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: tr(context, 'share_copy'),
                          icon: const Icon(Icons.copy, size: 18),
                          onPressed: () => _copy(url),
                        ),
                      ],
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _stopping ? null : _stopAndClose,
          child: Text(tr(context, 'share_stop')),
        ),
        FilledButton(
          onPressed: _stopping ? null : _stopAndClose,
          child: Text(tr(context, 'close')),
        ),
      ],
    );
  }
}
