import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/i18n/l10n.dart';
import '../../../core/settings/settings_controller.dart';

const Map<String, LogicalKeyboardKey> _shortcutKeys = {
  'a': LogicalKeyboardKey.keyA,
  'b': LogicalKeyboardKey.keyB,
  'c': LogicalKeyboardKey.keyC,
  'd': LogicalKeyboardKey.keyD,
  'e': LogicalKeyboardKey.keyE,
  'f': LogicalKeyboardKey.keyF,
  'g': LogicalKeyboardKey.keyG,
  'h': LogicalKeyboardKey.keyH,
  'i': LogicalKeyboardKey.keyI,
  'j': LogicalKeyboardKey.keyJ,
  'k': LogicalKeyboardKey.keyK,
  'l': LogicalKeyboardKey.keyL,
  'm': LogicalKeyboardKey.keyM,
  'n': LogicalKeyboardKey.keyN,
  'o': LogicalKeyboardKey.keyO,
  'p': LogicalKeyboardKey.keyP,
  'q': LogicalKeyboardKey.keyQ,
  'r': LogicalKeyboardKey.keyR,
  's': LogicalKeyboardKey.keyS,
  't': LogicalKeyboardKey.keyT,
  'u': LogicalKeyboardKey.keyU,
  'v': LogicalKeyboardKey.keyV,
  'w': LogicalKeyboardKey.keyW,
  'x': LogicalKeyboardKey.keyX,
  'y': LogicalKeyboardKey.keyY,
  'z': LogicalKeyboardKey.keyZ,
  '0': LogicalKeyboardKey.digit0,
  '1': LogicalKeyboardKey.digit1,
  '2': LogicalKeyboardKey.digit2,
  '3': LogicalKeyboardKey.digit3,
  '4': LogicalKeyboardKey.digit4,
  '5': LogicalKeyboardKey.digit5,
  '6': LogicalKeyboardKey.digit6,
  '7': LogicalKeyboardKey.digit7,
  '8': LogicalKeyboardKey.digit8,
  '9': LogicalKeyboardKey.digit9,
  'f1': LogicalKeyboardKey.f1,
  'f2': LogicalKeyboardKey.f2,
  'f3': LogicalKeyboardKey.f3,
  'f4': LogicalKeyboardKey.f4,
  'f5': LogicalKeyboardKey.f5,
  'f6': LogicalKeyboardKey.f6,
  'f7': LogicalKeyboardKey.f7,
  'f8': LogicalKeyboardKey.f8,
  'f9': LogicalKeyboardKey.f9,
  'f10': LogicalKeyboardKey.f10,
  'f11': LogicalKeyboardKey.f11,
  'f12': LogicalKeyboardKey.f12,
  'tab': LogicalKeyboardKey.tab,
  'delete': LogicalKeyboardKey.delete,
  'backspace': LogicalKeyboardKey.backspace,
  'escape': LogicalKeyboardKey.escape,
  'enter': LogicalKeyboardKey.enter,
  'space': LogicalKeyboardKey.space,
  'home': LogicalKeyboardKey.home,
  'end': LogicalKeyboardKey.end,
  'insert': LogicalKeyboardKey.insert,
  'pageup': LogicalKeyboardKey.pageUp,
  'pagedown': LogicalKeyboardKey.pageDown,
  'up': LogicalKeyboardKey.arrowUp,
  'down': LogicalKeyboardKey.arrowDown,
  'left': LogicalKeyboardKey.arrowLeft,
  'right': LogicalKeyboardKey.arrowRight,
};

final Set<LogicalKeyboardKey> _modifierKeys = <LogicalKeyboardKey>{
  LogicalKeyboardKey.control,
  LogicalKeyboardKey.controlLeft,
  LogicalKeyboardKey.controlRight,
  LogicalKeyboardKey.shift,
  LogicalKeyboardKey.shiftLeft,
  LogicalKeyboardKey.shiftRight,
  LogicalKeyboardKey.alt,
  LogicalKeyboardKey.altLeft,
  LogicalKeyboardKey.altRight,
  LogicalKeyboardKey.meta,
  LogicalKeyboardKey.metaLeft,
  LogicalKeyboardKey.metaRight,
};

String? _tokenForKey(LogicalKeyboardKey key) {
  for (final entry in _shortcutKeys.entries) {
    if (entry.value == key) return entry.key;
  }
  final label = key.keyLabel.toLowerCase();
  if (RegExp(r'^[a-z0-9]$').hasMatch(label)) return label;
  return null;
}

SingleActivator? parseShortcut(String combo) {
  final parts = combo
      .trim()
      .toLowerCase()
      .split('+')
      .where((part) => part.isNotEmpty)
      .toList();
  if (parts.isEmpty) return null;
  final keyToken = parts.removeLast();
  final key = _shortcutKeys[keyToken];
  if (key == null) return null;
  var ctrl = false;
  var shift = false;
  var alt = false;
  var meta = false;
  for (final mod in parts) {
    switch (mod) {
      case 'ctrl':
      case 'control':
        ctrl = true;
      case 'shift':
        shift = true;
      case 'alt':
      case 'option':
        alt = true;
      case 'meta':
      case 'super':
      case 'cmd':
        meta = true;
    }
  }
  return SingleActivator(
    key,
    control: ctrl,
    shift: shift,
    alt: alt,
    meta: meta,
  );
}

String? comboFromKeyEvent(KeyDownEvent event) {
  final key = event.logicalKey;
  if (_modifierKeys.contains(key)) return null;
  final token = _tokenForKey(key);
  if (token == null) return null;
  final keyboard = HardwareKeyboard.instance;
  final mods = <String>[];
  if (keyboard.isControlPressed) mods.add('ctrl');
  if (keyboard.isShiftPressed) mods.add('shift');
  if (keyboard.isAltPressed) mods.add('alt');
  if (keyboard.isMetaPressed) mods.add('meta');
  mods.add(token);
  return mods.join('+');
}

class ShortcutDialog extends StatelessWidget {
  const ShortcutDialog({super.key});

  static const List<(String, String)> _actions = [
    ('toggle_hidden', 'shortcut_toggle_hidden'),
    ('switch_pane', 'shortcut_switch_pane'),
    ('copy_other', 'shortcut_copy_other'),
    ('move_other', 'shortcut_move_other'),
    ('rename', 'shortcut_rename'),
    ('delete', 'shortcut_delete'),
    ('select_all', 'shortcut_select_all'),
    ('batch_rename', 'shortcut_batch_rename'),
    ('search', 'shortcut_search'),
    ('new_tab', 'shortcut_new_tab'),
    ('close_tab', 'shortcut_close_tab'),
    ('terminal', 'shortcut_terminal'),
  ];

  Future<void> _edit(BuildContext context, String action) async {
    final settings = context.read<SettingsController>();
    final combo = await showDialog<String>(
      context: context,
      builder: (_) => const _ShortcutCaptureDialog(),
    );
    if (combo != null && combo.isNotEmpty) {
      await settings.setShortcut(action, combo);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsController>();
    final scheme = Theme.of(context).colorScheme;
    return AlertDialog(
      title: Row(
        children: [
          Icon(Icons.keyboard_outlined, color: scheme.primary),
          const SizedBox(width: 10),
          Expanded(child: Text(tr(context, 'shortcuts_title'))),
        ],
      ),
      content: SizedBox(
        width: 460,
        height: 460,
        child: ListView.separated(
          itemCount: _actions.length,
          separatorBuilder: (_, __) => const Divider(height: 1),
          itemBuilder: (context, index) {
            final (action, labelKey) = _actions[index];
            final combo = settings.shortcuts[action] ?? '';
            return ListTile(
              dense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 4),
              title: Text(tr(context, labelKey), style: const TextStyle(fontSize: 13.5)),
              trailing: OutlinedButton(
                onPressed: () => _edit(context, action),
                child: Text(
                  combo.isEmpty ? tr(context, 'shortcut_unbound') : combo,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                ),
              ),
              onTap: () => _edit(context, action),
            );
          },
        ),
      ),
      actions: [
        TextButton.icon(
          onPressed: settings.resetShortcuts,
          icon: const Icon(Icons.restart_alt, size: 18),
          label: Text(tr(context, 'shortcut_reset')),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context),
          child: Text(tr(context, 'close')),
        ),
      ],
    );
  }
}

class _ShortcutCaptureDialog extends StatelessWidget {
  const _ShortcutCaptureDialog();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AlertDialog(
      title: Text(tr(context, 'shortcut_press')),
      content: Focus(
        autofocus: true,
        onKeyEvent: (node, event) {
          if (event is! KeyDownEvent) return KeyEventResult.ignored;
          final combo = comboFromKeyEvent(event);
          if (combo == null) return KeyEventResult.handled;
          Navigator.pop(context, combo);
          return KeyEventResult.handled;
        },
        child: Container(
          width: 300,
          padding: const EdgeInsets.all(24),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            border: Border.all(color: scheme.outlineVariant),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            tr(context, 'shortcut_press'),
            textAlign: TextAlign.center,
            style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(tr(context, 'cancel')),
        ),
      ],
    );
  }
}
