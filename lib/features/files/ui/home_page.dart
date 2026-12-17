import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';

import '../../../core/app_info.dart';
import '../../../core/i18n/l10n.dart';
import '../../../core/platform/platform_service.dart';
import '../../../core/settings/settings_controller.dart';
import '../../../core/update/update_service.dart';
import '../../otken/ui/otken_dialog.dart';
import '../../preview/ui/preview_panel.dart';
import '../../settings/ui/about_dialog.dart';
import '../../settings/ui/guide_dialog.dart';
import '../../settings/ui/settings_dialog.dart';
import '../../settings/ui/theme_dialog.dart';
import '../data/models/file_entry.dart';
import '../data/services/file_search_service.dart';
import '../data/services/file_system_service.dart';
import '../data/services/network_service.dart';
import '../data/services/trash_service.dart';
import '../state/pane_controller.dart';
import 'batch_rename_dialog.dart';
import 'connect_server_dialog.dart';
import 'date_editor_dialog.dart';
import 'file_dialogs.dart';
import 'file_search_dialog.dart';
import 'network_dialog.dart';
import 'properties_dialog.dart';
import 'samba_share_dialog.dart';
import 'send_to_dialog.dart';
import 'share_dialog.dart';
import 'trash_dialog.dart';
import 'widgets/file_pane.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final _fs = FileSystemService();
  final _platform = createPlatformService();
  final _trash = TrashService();
  late final _searchService = FileSearchService(platform: _platform);
  late List<PaneController> _leftTabs;
  late List<PaneController> _rightTabs;
  int _leftTab = 0;
  int _rightTab = 0;
  int _activePane = 0;
  List<String> _clipPaths = const [];
  bool _isCut = false;
  bool _firstGuideScheduled = false;
  bool _autoUpdateScheduled = false;
  ViewMode? _appliedViewMode;
  SortBy? _appliedSortBy;
  bool? _appliedSortAscending;

  @override
  void initState() {
    super.initState();
    _leftTabs = [PaneController(_fs, initialPath: _platform.homePath)];
    _rightTabs = [PaneController(_fs, initialPath: _platform.homePath)];
    WidgetsBinding.instance.addPostFrameCallback((_) => _reloadBoth());
  }

  bool get _showHidden => context.read<SettingsController>().showHidden;
  PaneController get _left => _leftTabs[_leftTab];
  PaneController get _right => _rightTabs[_rightTab];
  PaneController _pane(int i) => i == 0 ? _left : _right;
  int _tabIndex(int paneIdx) => paneIdx == 0 ? _leftTab : _rightTab;
  List<PaneController> _tabsFor(int paneIdx) =>
      paneIdx == 0 ? _leftTabs : _rightTabs;
  PaneController get _active {
    final settings = context.read<SettingsController>();
    if (_activePane == 0 && !settings.showLeftPane) return _right;
    if (_activePane == 1 && !settings.showRightPane) return _left;
    return _pane(_activePane);
  }

  void _swapPanes() {
    setState(() {
      final temporaryTabs = _leftTabs;
      _leftTabs = _rightTabs;
      _rightTabs = temporaryTabs;
      final temporaryTab = _leftTab;
      _leftTab = _rightTab;
      _rightTab = temporaryTab;
    });
  }

  void _selectTab(int paneIdx, int tabIndex) {
    setState(() {
      if (paneIdx == 0) {
        _leftTab = tabIndex;
      } else {
        _rightTab = tabIndex;
      }
      _activePane = paneIdx;
    });
  }

  void _addTab(int paneIdx) {
    final current = _pane(paneIdx);
    final tab = PaneController(_fs, initialPath: current.currentPath);
    tab.setViewMode(current.viewMode);
    setState(() {
      if (paneIdx == 0) {
        _leftTabs.add(tab);
        _leftTab = _leftTabs.length - 1;
      } else {
        _rightTabs.add(tab);
        _rightTab = _rightTabs.length - 1;
      }
      _activePane = paneIdx;
    });
    tab.load(showHidden: _showHidden);
  }

  void _closeTab(int paneIdx, int tabIndex) {
    final tabs = _tabsFor(paneIdx);
    if (tabs.length <= 1) return;
    final removed = tabs[tabIndex];
    setState(() {
      tabs.removeAt(tabIndex);
      if (paneIdx == 0) {
        if (_leftTab >= tabs.length) {
          _leftTab = tabs.length - 1;
        } else if (_leftTab > tabIndex) {
          _leftTab--;
        }
      } else {
        if (_rightTab >= tabs.length) {
          _rightTab = tabs.length - 1;
        } else if (_rightTab > tabIndex) {
          _rightTab--;
        }
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => removed.dispose());
  }

  void _reloadBoth() {
    for (final tab in [..._leftTabs, ..._rightTabs]) {
      tab.load(showHidden: _showHidden);
    }
  }

  Future<void> _dropFiles(List<String> paths, String destDir) async {
    final failures = <String>[];
    var moved = 0;
    for (final source in paths) {
      if (p.normalize(p.dirname(source)) == p.normalize(destDir)) continue;
      try {
        await _fs.moveEntityUnique(source, destDir);
        moved++;
      } catch (error) {
        failures.add('${p.basename(source)}: $error');
      }
    }
    if (moved > 0) _reloadBoth();
    if (failures.isNotEmpty) {
      _showOperationMessage(
        '${tr(context, 'operation_failed')} ($moved/${paths.length})\n'
        '${failures.take(3).join('\n')}',
      );
    }
  }

  Future<void> _shareItems(PaneController pane) async {
    final paths = pane.selectedEntries.map((e) => e.path).toList();
    if (paths.isEmpty) return;
    await showDialog<void>(
      context: context,
      builder: (_) => ShareDialog(paths: paths),
    );
  }

  Future<void> _openTrash() async {
    final changed = await showDialog<bool>(
      context: context,
      builder: (_) => TrashDialog(service: _trash),
    );
    if (changed == true) _reloadBoth();
  }

  Future<void> _toggleHidden() async {
    await context.read<SettingsController>().toggleHidden();
    _reloadBoth();
  }

  Future<void> _goQuickFolder(
    PaneController pane,
    QuickFolder folder,
  ) async {
    final path = await _platform.getQuickFolderPath(folder);
    if (path == null) {
      if (mounted) {
        _showOperationMessage(
          '${tr(context, folder.localizationKey)}: '
          '${tr(context, 'quick_folder_not_found')}',
        );
      }
      return;
    }
    await pane.cd(path);
  }

  Future<void> _openNetwork(PaneController pane) async {
    final path = await showDialog<String>(
      context: context,
      builder: (_) => const NetworkDialog(),
    );
    if (path != null) await pane.cd(path);
  }

  Future<bool> _navigatePath(PaneController pane, String raw) async {
    final input = raw.trim();
    if (input.isEmpty) return false;
    if (!NetworkService.looksLikeNetworkPath(input)) {
      await pane.cd(input);
      return true;
    }
    final service = NetworkService();
    try {
      final result = await service.open(input);
      if (!mounted) return false;
      if (result.path != null) {
        await pane.cd(result.path!);
        return true;
      }
      await _showNetworkError(NetworkException(result.server ?? input));
      return false;
    } catch (error) {
      if (!mounted) return false;
      await _showNetworkError(error);
      return false;
    }
  }

  Future<void> _showNetworkError(Object error) async {
    final String message;
    if (error is NetworkException) {
      if (error.gvfsMissing) {
        message = tr(context, 'network_gvfs_missing');
      } else if (error.pkexecMissing) {
        message = tr(context, 'network_pkexec_missing');
      } else {
        message = '${tr(context, 'network_failed')}\n${error.message}';
      }
    } else {
      message = '${tr(context, 'network_failed')}\n$error';
    }
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(tr(dialogContext, 'network_failed')),
        content: SelectableText(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(tr(dialogContext, 'close')),
          ),
        ],
      ),
    );
  }

  Future<void> _connectServer(PaneController pane) async {
    final path = await showDialog<String>(
      context: context,
      builder: (_) => const ConnectServerDialog(),
    );
    if (path != null) await pane.cd(path);
  }

  Future<void> _openSambaShare(String path) async {
    await showDialog<void>(
      context: context,
      builder: (_) => SambaShareDialog(folderPath: path),
    );
  }

  Future<void> _showPropertiesDialog(FileEntry entry) async {
    final languageCode =
        context.read<SettingsController>().locale.languageCode;
    final changed = await showDialog<bool>(
      context: context,
      builder: (_) => PropertiesDialog(
        entry: entry,
        fs: _fs,
        languageCode: languageCode,
      ),
    );
    if (changed == true) _reloadBoth();
  }

  Future<void> _searchFiles() async {
    final result = await showDialog<SearchResult>(
      context: context,
      builder: (_) => FileSearchDialog(
        service: _searchService,
        locale: context.read<SettingsController>().locale,
      ),
    );
    if (result == null) return;
    final pane = _active;
    if (result.isDirectory) {
      await pane.cd(result.path);
      return;
    }
    await pane.cd(p.dirname(result.path));
    for (final entry in pane.entries) {
      if (entry.path == result.path) {
        pane.selectOnly(entry);
        break;
      }
    }
  }

  Future<void> _open(FileEntry entry, PaneController pane) async {
    if (entry.isDir) {
      await pane.cd(entry.path);
    } else {
      await _fs.openExternal(entry.path);
    }
  }

  Future<void> _openWith(FileEntry entry) async {
    try {
      if (Platform.isWindows) {
        await _fs.openWith(entry.path);
        return;
      }
      final apps = await _fs.availableOpenWithApps(
        entry.path,
        locale: context.read<SettingsController>().locale.languageCode,
      );
      if (!mounted) return;
      if (apps.isEmpty) {
        _showOperationMessage(tr(context, 'no_open_with_apps'));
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
      if (app != null) await _fs.launchWith(app, entry.path);
    } catch (error) {
      if (mounted) _showOperationMessage(
        '${tr(context, 'open_with_failed')}: $error',
      );
    }
  }

  Future<void> _compress(PaneController pane) async {
    final entries = pane.selectedEntries;
    if (entries.isEmpty) return;
    final initialName = entries.length == 1
        ? p.basenameWithoutExtension(entries.first.name)
        : 'archive';
    final request = await askArchiveName(
      context,
      initialName,
      allowStandaloneFormats:
          entries.length == 1 && !entries.first.isDir,
    );
    if (request == null) return;
    var baseName = request.name;
    final existingExtension = ArchiveFormat.values
        .map((format) => format.extension)
        .toList()
      ..sort((a, b) => b.length.compareTo(a.length));
    for (final extension in existingExtension) {
      if (baseName.toLowerCase().endsWith(extension)) {
        baseName = baseName.substring(0, baseName.length - extension.length);
        break;
      }
    }
    final archiveName = '$baseName${request.format.extension}';
    try {
      final archivePath = await _fs.compressToArchive(
        entries.map((entry) => entry.path).toList(),
        p.join(pane.currentPath, archiveName),
        format: request.format,
        engine: request.engine,
        compressionLevel: request.compressionLevel,
      );
      await pane.refresh();
      if (mounted) _showOperationMessage(
        '${tr(context, 'archive_created')}: ${p.basename(archivePath)}',
      );
    } catch (error) {
      if (mounted) _showOperationMessage('${tr(context, 'operation_failed')}: $error');
    }
  }

  Future<void> _extract(FileEntry entry, PaneController pane) async {
    try {
      final outputPath = await _fs.extractArchive(entry.path);
      await pane.refresh();
      if (mounted) _showOperationMessage(
        '${tr(context, 'archive_extracted')}: ${p.basename(outputPath)}',
      );
    } catch (error) {
      if (mounted) _showOperationMessage('${tr(context, 'operation_failed')}: $error');
    }
  }

  void _showOperationMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _paste(PaneController pane) async {
    if (_clipPaths.isEmpty) return;
    final total = _clipPaths.length;
    final failures = <String>[];
    var completed = 0;
    for (final src in _clipPaths) {
      try {
        if (_isCut) {
          await _fs.moveEntity(src, pane.currentPath);
        } else {
          await _fs.copyEntity(src, pane.currentPath);
        }
        completed++;
      } catch (error) {
        failures.add('${p.basename(src)}: $error');
      }
    }
    if (_isCut && failures.isEmpty) _clipPaths = const [];
    _reloadBoth();
    if (failures.isNotEmpty) {
      _showOperationMessage(
        '${tr(context, 'operation_failed')} ($completed/$total)\n'
        '${failures.take(3).join('\n')}',
      );
    }
  }

  Future<void> _delete(PaneController pane) async {
    final entries = pane.selectedEntries;
    if (entries.isEmpty) return;
    final label = entries.length == 1
        ? entries.first.name
        : '${entries.length} éléments';
    final useTrash = context.read<SettingsController>().useTrash;
    final ok = await confirmDelete(
      context,
      label,
      messageKey: useTrash ? 'confirm_trash_msg' : 'confirm_delete_msg',
    );
    if (!ok) return;
    final failures = <String>[];
    var deleted = 0;
    for (final e in entries) {
      try {
        if (useTrash) {
          await _trash.moveToTrash(e.path);
        } else {
          await _fs.deleteEntity(e.path);
        }
        deleted++;
      } catch (error) {
        failures.add('${e.name}: $error');
      }
    }
    pane.clearSelection();
    _reloadBoth();
    if (failures.isNotEmpty) {
      _showOperationMessage(
        '${tr(context, 'delete_result')}: $deleted/${entries.length}\n'
        '${failures.take(3).join('\n')}',
      );
    }
  }

  Future<void> _rename(PaneController pane, FileEntry e) async {
    final newName = await askRename(context, e.name);
    if (newName == null || newName.isEmpty || newName == e.name) return;
    try {
      await _fs.renameEntity(e.path, newName);
      _reloadBoth();
    } catch (error) {
      _showOperationMessage('${tr(context, 'operation_failed')}: $error');
    }
  }

  Future<void> _batchRename(PaneController pane) async {
    final entries = pane.selectedEntries;
    if (entries.length < 2) return;
    final newNames = await showDialog<List<String>>(
      context: context,
      builder: (_) =>
          BatchRenameDialog(names: entries.map((e) => e.name).toList()),
    );
    if (newNames == null) return;
    final failures = <String>[];
    for (var i = 0; i < entries.length && i < newNames.length; i++) {
      final n = newNames[i];
      if (n.isEmpty || n == entries[i].name) continue;
      try {
        await _fs.renameEntity(entries[i].path, n);
      } catch (error) {
        failures.add('${entries[i].name}: $error');
      }
    }
    _reloadBoth();
    if (failures.isNotEmpty) {
      _showOperationMessage(
        '${tr(context, 'batch_rename')}: ${failures.take(3).join('\n')}',
      );
    }
  }

  Future<void> _newFolder(PaneController pane) async {
    final name = await askNewFolder(context);
    if (name == null || name.isEmpty) return;
    try {
      await _fs.createFolder(pane.currentPath, name);
      await pane.refresh();
    } catch (error) {
      _showOperationMessage('${tr(context, 'operation_failed')}: $error');
    }
  }

  Future<void> _sendTo(PaneController pane, PaneController other) async {
    final selected = pane.selectedEntries;
    if (selected.isEmpty) return;
    final targets = <SendToTarget>[];
    const folders = [
      (QuickFolder.desktop, Icons.desktop_windows),
      (QuickFolder.downloads, Icons.download),
      (QuickFolder.documents, Icons.description),
      (QuickFolder.videos, Icons.video_library),
      (QuickFolder.pictures, Icons.image),
      (QuickFolder.music, Icons.music_note),
    ];
    for (final (folder, icon) in folders) {
      final path = await _platform.getQuickFolderPath(folder);
      if (path != null) {
        targets.add(
          SendToTarget(
            name: tr(context, folder.localizationKey),
            path: path,
            icon: icon,
          ),
        );
      }
    }
    if (p.normalize(other.currentPath) != p.normalize(pane.currentPath)) {
      targets.add(
        SendToTarget(
          name: tr(context, 'other_panel'),
          path: other.currentPath,
          icon: Icons.compare_arrows,
        ),
      );
    }
    final roots = await _platform.searchRoots();
    for (final root in roots) {
      if (p.normalize(root) == p.normalize(pane.currentPath)) continue;
      if (targets.any((target) => p.normalize(target.path) == p.normalize(root))) {
        continue;
      }
      targets.add(
        SendToTarget(name: root, path: root, icon: Icons.storage),
      );
    }
    if (!mounted) return;
    final choice = await showDialog<SendToSelection>(
      context: context,
      builder: (_) => SendToDialog(targets: targets),
    );
    if (choice == null) return;
    try {
      switch (choice.action) {
        case SendAction.email:
          final files = selected.where((entry) => !entry.isDir).toList();
          if (files.isEmpty) {
            _showOperationMessage(tr(context, 'email_no_files'));
            return;
          }
          await _platform.composeEmail(files.map((file) => file.path).toList());
        case SendAction.shortcut:
          for (final entry in selected) {
            await _platform.createDesktopShortcut(entry.path);
          }
          _showOperationMessage(tr(context, 'send_completed'));
        case SendAction.copy:
        case SendAction.move:
          final destination = choice.path;
          if (destination == null) return;
          final failures = <String>[];
          var completed = 0;
          for (final entry in selected) {
            try {
              if (choice.action == SendAction.copy) {
                await _fs.copyEntityUnique(entry.path, destination);
              } else {
                await _fs.moveEntityUnique(entry.path, destination);
              }
              completed++;
            } catch (error) {
              failures.add('${entry.name}: $error');
            }
          }
          _reloadBoth();
          _showOperationMessage(
            failures.isEmpty
                ? '${tr(context, 'send_completed')} ($completed)'
                : '${tr(context, 'operation_failed')} ($completed/${selected.length})\n'
                    '${failures.take(3).join('\n')}',
          );
      }
    } catch (error) {
      _showOperationMessage('${tr(context, 'operation_failed')}: $error');
    }
  }

  void _onAction(int paneIdx, String action, FileEntry entry) {
    final pane = _pane(paneIdx);
    final other = _pane(paneIdx == 0 ? 1 : 0);
    switch (action) {
      case 'open':
        _open(entry, pane);
      case 'open_with':
        _openWith(entry);
      case 'compress':
        _compress(pane);
      case 'extract':
        _extract(entry, pane);
      case 'copy':
        _clipPaths = pane.selectedEntries.map((e) => e.path).toList();
        _isCut = false;
      case 'cut':
        _clipPaths = pane.selectedEntries.map((e) => e.path).toList();
        _isCut = true;
      case 'paste':
        _paste(pane);
      case 'send_to':
        _sendTo(pane, other);
      case 'share':
        _shareItems(pane);
      case 'samba_share':
        _openSambaShare(entry.path);
      case 'rename':
        _rename(pane, entry);
      case 'batch_rename':
        _batchRename(pane);
      case 'delete':
        _delete(pane);
      case 'newfolder':
        _newFolder(pane);
      case 'props':
        _showPropertiesDialog(entry);
      case 'copy_other':
        _clipPaths = pane.selectedEntries.map((e) => e.path).toList();
        _isCut = false;
        _paste(other);
      case 'move_other':
        _clipPaths = pane.selectedEntries.map((e) => e.path).toList();
        _isCut = true;
        _paste(other);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsController>();
    if (!settings.showLeftPane && _activePane == 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => _activePane = 1);
      });
    } else if (!settings.showRightPane && _activePane == 1) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => _activePane = 0);
      });
    }
    if (_appliedViewMode != settings.defaultViewMode ||
        _appliedSortBy != settings.defaultSortBy ||
        _appliedSortAscending != settings.defaultSortAscending) {
      final viewMode = settings.defaultViewMode;
      final sortBy = settings.defaultSortBy;
      final ascending = settings.defaultSortAscending;
      _appliedViewMode = viewMode;
      _appliedSortBy = sortBy;
      _appliedSortAscending = ascending;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        for (final tab in [..._leftTabs, ..._rightTabs]) {
          tab.setViewMode(viewMode);
          tab.applySort(sortBy, ascending);
        }
      });
    }
    if (settings.isLoaded && !_autoUpdateScheduled) {
      _autoUpdateScheduled = true;
      if (settings.autoUpdate) {
        WidgetsBinding.instance.addPostFrameCallback((_) async {
          final version = await UpdateService.instance.runAutoUpdateIfDue();
          if (!mounted || version == null) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                '${tr(context, 'update_installed_restart')} ($version)',
              ),
            ),
          );
        });
      }
    }
    if (settings.isLoaded && !_firstGuideScheduled) {
      _firstGuideScheduled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && context.read<SettingsController>().showFirstUseGuide) {
          showUserGuide(context);
        }
      });
    }
    final scheme = Theme.of(context).colorScheme;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyH, control: true):
            _toggleHidden,
        const SingleActivator(LogicalKeyboardKey.tab): () =>
            setState(() => _activePane = _activePane == 0 ? 1 : 0),
        const SingleActivator(LogicalKeyboardKey.f5): () {
          if (_active.selected != null) {
            _onAction(_activePane, 'copy_other', _active.selected!);
          }
        },
        const SingleActivator(LogicalKeyboardKey.f6): () {
          if (_active.selected != null) {
            _onAction(_activePane, 'move_other', _active.selected!);
          }
        },
        const SingleActivator(LogicalKeyboardKey.f2): () {
          if (_active.selected != null) {
            _rename(_active, _active.selected!);
          }
        },
        const SingleActivator(LogicalKeyboardKey.delete): () =>
            _delete(_active),
        const SingleActivator(LogicalKeyboardKey.keyA, control: true): () =>
            _active.selectAll(),
        const SingleActivator(LogicalKeyboardKey.keyM, control: true): () =>
            _batchRename(_active),
        const SingleActivator(LogicalKeyboardKey.keyF, control: true):
            _searchFiles,
        const SingleActivator(LogicalKeyboardKey.keyT, control: true): () =>
            _addTab(_activePane),
        const SingleActivator(LogicalKeyboardKey.keyW, control: true): () =>
            _closeTab(_activePane, _tabIndex(_activePane)),
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          appBar: AppBar(
            titleSpacing: 12,
            bottom: const PreferredSize(
              preferredSize: Size.fromHeight(1),
              child: Divider(height: 1),
            ),
            title: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Image.asset(AppInfo.logoAsset, width: 28, height: 28),
                const SizedBox(width: 8),
                Flexible(
                    child: Text(tr(context, 'title'),
                        overflow: TextOverflow.ellipsis)),
                const SizedBox(width: 8),
                Text('v${AppInfo.version}',
                    style: TextStyle(fontSize: 11, color: scheme.outline)),
              ],
            ),
            actions: [
              IconButton(
                tooltip: tr(context, 'swap_panes'),
                icon: const Icon(Icons.swap_horiz),
                onPressed: _swapPanes,
              ),
              IconButton(
                tooltip: tr(context, 'quick_search'),
                icon: const Icon(Icons.search),
                onPressed: _searchFiles,
              ),
              if (settings.otkenEnabled)
                IconButton(
                  tooltip: tr(context, 'otken_title'),
                  icon: const Icon(Icons.history),
                  onPressed: () => showDialog(
                    context: context,
                    builder: (_) => OtkenDialog(
                      onSnapshotSelected: (p) => _active.cd(p),
                    ),
                  ),
                ),
              IconButton(
                tooltip: tr(context, 'edit_dates'),
                icon: const Icon(Icons.edit_calendar),
                onPressed: (_active.selected == null || _active.selected!.isDir)
                    ? null
                    : () async {
                        final saved = await showDialog<bool>(
                          context: context,
                          builder: (_) => DateEditorDialog(
                              path: _active.selected!.path),
                        );
                        if (saved == true) _reloadBoth();
                      },
              ),
              IconButton(
                tooltip: tr(context, 'trash'),
                icon: const Icon(Icons.delete_outline),
                onPressed: _openTrash,
              ),
              IconButton(
                tooltip: settings.showHidden
                    ? tr(context, 'hide_hidden')
                    : tr(context, 'show_hidden'),
                icon: Icon(settings.showHidden
                    ? Icons.visibility
                    : Icons.visibility_off),
                onPressed: _toggleHidden,
              ),
              IconButton(
                tooltip: tr(context, 'theme_title'),
                icon: const Icon(Icons.palette),
                onPressed: () => showDialog(
                    context: context, builder: (_) => const ThemeDialog()),
              ),
              PopupMenuButton<String>(
                tooltip: tr(context, 'language_title'),
                icon: const Icon(Icons.language),
                onSelected: (code) => settings.setLocale(Locale(code)),
                itemBuilder: (_) => [
                  for (final e in L10n.nativeNames.entries)
                    PopupMenuItem(value: e.key, child: Text(e.value)),
                ],
              ),
              IconButton(
                tooltip: tr(context, 'settings'),
                icon: const Icon(Icons.settings),
                onPressed: () => showDialog(
                    context: context,
                    builder: (_) =>
                        SettingsDialog(onShowHiddenChanged: _reloadBoth)),
              ),
              IconButton(
                tooltip: tr(context, 'about'),
                icon: const Icon(Icons.info_outline),
                onPressed: () => showDialog(
                    context: context, builder: (_) => const KorunAboutDialog()),
              ),
            ],
          ),
          body: LayoutBuilder(
            builder: (context, constraints) {
              final previewWidth =
                  constraints.maxWidth < 1100 ? 190.0 : 240.0;
              final leftFiles = Expanded(
                child: FilePane(
                  controller: _left,
                  active: _activePane == 0,
                  locale: settings.locale,
                  onActivate: () => setState(() => _activePane = 0),
                  onOpen: (e) => _open(e, _left),
                  onAction: (a, e) => _onAction(0, a, e),
                  onNewFolder: () => _newFolder(_left),
                  onQuickFolder: (folder) => _goQuickFolder(_left, folder),
                  onNetwork: () => _openNetwork(_left),
                  onConnectServer: () => _connectServer(_left),
                  onSambaShare: _openSambaShare,
                  onPathSubmitted: (value) => _navigatePath(_left, value),
                  tabs: _leftTabs,
                  activeTab: _leftTab,
                  onTabSelected: (i) => _selectTab(0, i),
                  onAddTab: () => _addTab(0),
                  onCloseTab: (i) => _closeTab(0, i),
                  favorites: settings.favoritePaths,
                  isFavorite: settings.isFavorite(_left.currentPath),
                  onToggleFavorite: () =>
                      settings.toggleFavorite(_left.currentPath),
                  onFavoriteSelected: (path) => _left.cd(path),
                  onDropFiles: _dropFiles,
                ),
              );
              final rightFiles = Expanded(
                child: FilePane(
                  controller: _right,
                  active: _activePane == 1,
                  locale: settings.locale,
                  onActivate: () => setState(() => _activePane = 1),
                  onOpen: (e) => _open(e, _right),
                  onAction: (a, e) => _onAction(1, a, e),
                  onNewFolder: () => _newFolder(_right),
                  onQuickFolder: (folder) => _goQuickFolder(_right, folder),
                  onNetwork: () => _openNetwork(_right),
                  onConnectServer: () => _connectServer(_right),
                  onSambaShare: _openSambaShare,
                  onPathSubmitted: (value) => _navigatePath(_right, value),
                  tabs: _rightTabs,
                  activeTab: _rightTab,
                  onTabSelected: (i) => _selectTab(1, i),
                  onAddTab: () => _addTab(1),
                  onCloseTab: (i) => _closeTab(1, i),
                  favorites: settings.favoritePaths,
                  isFavorite: settings.isFavorite(_right.currentPath),
                  onToggleFavorite: () =>
                      settings.toggleFavorite(_right.currentPath),
                  onFavoriteSelected: (path) => _right.cd(path),
                  onDropFiles: _dropFiles,
                ),
              );
              if (settings.previewLayout == PreviewLayout.shared) {
                return Row(
                  children: [
                    if (settings.showLeftPane) leftFiles,
                    PreviewPanel(
                      key: const ValueKey('shared-preview'),
                      controller: _active,
                      width: previewWidth,
                    ),
                    if (settings.showRightPane) rightFiles,
                  ],
                );
              }
              final leftPreview = PreviewPanel(
                key: const ValueKey('left-preview'),
                controller: _left,
                width: previewWidth,
              );
              final rightPreview = PreviewPanel(
                key: const ValueKey('right-preview'),
                controller: _right,
                width: previewWidth,
              );
              return Row(
                children: [
                  if (settings.showLeftPane) ...[
                    if (settings.leftPreviewPosition == PreviewPosition.left)
                      leftPreview,
                    leftFiles,
                    if (settings.leftPreviewPosition == PreviewPosition.right)
                      leftPreview,
                  ],
                  if (settings.showRightPane) ...[
                    if (settings.rightPreviewPosition == PreviewPosition.left)
                      rightPreview,
                    rightFiles,
                    if (settings.rightPreviewPosition == PreviewPosition.right)
                      rightPreview,
                  ],
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
