import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../../../core/i18n/l10n.dart';
import '../data/services/file_operation_service.dart';

class OperationProgressDialog extends StatelessWidget {
  const OperationProgressDialog({super.key, required this.progress});

  final FileOperationProgress progress;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AlertDialog(
      title: Row(
        children: [
          Icon(Icons.drive_file_move_outline, color: scheme.primary),
          const SizedBox(width: 10),
          Expanded(child: Text(tr(context, 'op_in_progress'))),
        ],
      ),
      content: SizedBox(
        width: 420,
        child: AnimatedBuilder(
          animation: progress,
          builder: (context, _) {
            final total = progress.total;
            final completed = progress.completed;
            final value = total > 0
                ? (completed / total).clamp(0.0, 1.0).toDouble()
                : null;
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LinearProgressIndicator(value: value),
                const SizedBox(height: 12),
                Text(
                  '$completed / $total',
                  style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                ),
                if (progress.currentName != null &&
                    progress.currentName!.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    progress.currentName!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12.5),
                  ),
                ],
                if (progress.paused) ...[
                  const SizedBox(height: 6),
                  Text(
                    tr(context, 'op_pause'),
                    style: TextStyle(fontSize: 11.5, color: scheme.primary),
                  ),
                ],
              ],
            );
          },
        ),
      ),
      actions: [
        AnimatedBuilder(
          animation: progress,
          builder: (context, _) {
            final paused = progress.paused;
            return Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextButton.icon(
                  onPressed: progress.cancelled
                      ? null
                      : () => paused ? progress.resume() : progress.pause(),
                  icon: Icon(
                    paused ? Icons.play_arrow : Icons.pause,
                    size: 18,
                  ),
                  label: Text(
                    tr(context, paused ? 'op_resume' : 'op_pause'),
                  ),
                ),
                const SizedBox(width: 4),
                TextButton.icon(
                  onPressed: progress.cancelled ? null : progress.cancel,
                  icon: const Icon(Icons.close, size: 18),
                  label: Text(tr(context, 'op_cancel')),
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}

Future<ConflictChoice> showConflictDialog(
  BuildContext context, {
  required String sourcePath,
  required String destinationPath,
  required bool applyAll,
  required void Function(bool) onApplyAllChanged,
}) async {
  final choice = await showDialog<ConflictChoice>(
    context: context,
    builder: (_) => _ConflictDialog(
      sourcePath: sourcePath,
      destinationPath: destinationPath,
      applyAll: applyAll,
      onApplyAllChanged: onApplyAllChanged,
    ),
  );
  return choice ?? ConflictChoice.cancel;
}

class _ConflictDialog extends StatefulWidget {
  const _ConflictDialog({
    required this.sourcePath,
    required this.destinationPath,
    required this.applyAll,
    required this.onApplyAllChanged,
  });

  final String sourcePath;
  final String destinationPath;
  final bool applyAll;
  final void Function(bool) onApplyAllChanged;

  @override
  State<_ConflictDialog> createState() => _ConflictDialogState();
}

class _ConflictDialogState extends State<_ConflictDialog> {
  late bool _applyAll;

  @override
  void initState() {
    super.initState();
    _applyAll = widget.applyAll;
  }

  void _finish(ConflictChoice choice) {
    widget.onApplyAllChanged(_applyAll);
    Navigator.pop(context, choice);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AlertDialog(
      title: Row(
        children: [
          Icon(Icons.warning_amber_rounded, color: scheme.error),
          const SizedBox(width: 10),
          Expanded(child: Text(tr(context, 'op_conflict_title'))),
        ],
      ),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(tr(context, 'op_conflict_message')),
            const SizedBox(height: 10),
            SelectableText(
              '${p.basename(widget.sourcePath)}  →  ${widget.destinationPath}',
              style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 8),
            CheckboxListTile(
              value: _applyAll,
              onChanged: (value) =>
                  setState(() => _applyAll = value ?? false),
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              dense: true,
              title: Text(tr(context, 'op_apply_all')),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => _finish(ConflictChoice.cancel),
          child: Text(tr(context, 'op_cancel_all')),
        ),
        OutlinedButton(
          onPressed: () => _finish(ConflictChoice.skip),
          child: Text(tr(context, 'op_skip')),
        ),
        OutlinedButton(
          onPressed: () => _finish(ConflictChoice.rename),
          child: Text(tr(context, 'op_rename')),
        ),
        FilledButton(
          onPressed: () => _finish(ConflictChoice.replace),
          child: Text(tr(context, 'op_replace')),
        ),
      ],
    );
  }
}
