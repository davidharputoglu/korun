import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';

import '../../../core/app_info.dart';
import '../../../core/i18n/l10n.dart';
import '../../../core/platform/platform_service.dart';
import '../../../core/platform/system_actions.dart';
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
import '../data/services/file_operation_service.dart';
import '../data/services/network_service.dart';
import '../data/services/trash_service.dart';
import '../state/pane_controller.dart';
import 'batch_rename_dialog.dart';
import 'compare_dialog.dart';
import 'connect_server_dialog.dart';
import 'date_editor_dialog.dart';
import 'duplicates_dialog.dart';
import 'file_dialogs.dart';
import 'file_search_dialog.dart';
import 'hash_dialog.dart';
import 'image_tools_dialog.dart';
import 'network_dialog.dart';
import 'operation_dialog.dart';
import 'properties_dialog.dart';
import 'samba_share_dialog.dart';
import 'send_to_dialog.dart';
import 'share_dialog.dart';
import 'shortcut_dialog.dart';
import 'text_editor_dialog.dart';
import 'trash_dialog.dart';
import 'widgets/file_pane.dart';
import 'widgets/sidebar.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key, this.initialPath});
  final String? initialPath;
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final _fs = FileSystemService();
  final _platform = createPlatformService();
  final _trash = TrashService();
  final _systemActions = SystemActions();
  final _fileOps = FileOperationService();
  late final _searchService = FileSearchService(platform: _platform);
  Timer? _autoTimer;
  List<VolumeInfo> _volumes = const [];
  String? _initialSelectPath;
  bool _sessionRestored = false;
  bool _sessionReady = false;
  double? _dragSplit;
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
    var leftPath = _platform.homePath;
    final requested = widget.initialPath?.trim() ?? '';
    if (requested.isNotEmpty) {
      var target = requested;
      if (target.startsWith('file://')) {
        try {
          target = Uri.parse(target).toFilePath();
        } catch (_) {
          // Keep the raw value.
        }
      }
      if (Directory(target).existsSync()) {
        leftPath = target;
      } else if (File(target).existsSync()) {
        leftPath = p.dirname(target);
        _initialSelectPath = target;
      }
    }
    _leftTabs = [_makePane(leftPath)];
    _rightTabs = [_makePane(_platform.homePath)];
    _autoTimer = Timer.periodic(
      const Duration(seconds: 4),
      (_) => _autoRefreshTick(),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || !_sessionReady) return;
      await _reloadBoth();
      if (!mounted) return;
      await context.read<SettingsController>().addRecent(_left.currentPath);
      _scheduleSaveSession();
    });
  }

  @override
  void dispose() {
    _autoTimer?.cancel();
    super.dispose();
  }

  PaneController _makePane([String? initialPath]) => PaneController(
        _fs,
        initialPath: initialPath,
        onPathChanged: _onPathChanged,
      );

  void _onPathChanged(String path) {
    if (!mounted) return;
    context.read<SettingsController>().addRecent(path);
    _scheduleSaveSession();
  }

  void _scheduleSaveSession() {
    if (!_sessionRestored || !_sessionReady) return;
    Future<void>.microtask(() {
      if (!mounted || !_sessionRestored || !_sessionReady) return;
      final settings = context.read<SettingsController>();
      if (!settings.isLoaded) return;
      settings.saveSession(
        leftTabs: _leftTabs.map((tab) => tab.currentPath).toList(),
        rightTabs: _rightTabs.map((tab) => tab.currentPath).toList(),
        leftTab: _leftTab,
        rightTab: _rightTab,
      );
    });
  }

  void _restoreSession(SettingsController settings) {
    if (widget.initialPath?.trim().isNotEmpty ?? false) {
      _sessionReady = true;
      return;
    }
    final leftPaths = settings.sessionLeftTabs
        .where((path) => path.trim().isNotEmpty)
        .toList();
    final rightPaths = settings.sessionRightTabs
        .where((path) => path.trim().isNotEmpty)
        .toList();
    if (leftPaths.isEmpty && rightPaths.isEmpty) {
      _sessionReady = true;
      return;
    }
    final leftIndex = settings.sessionLeftTab;
    final rightIndex = settings.sessionRightTab;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final old = [..._leftTabs, ..._rightTabs];
      setState(() {
        if (leftPaths.isNotEmpty) {
          _leftTabs = [for (final path in leftPaths) _makePane(path)];
          _leftTab = leftIndex.clamp(0, _leftTabs.length - 1);
        }
        if (rightPaths.isNotEmpty) {
          _rightTabs = [for (final path in rightPaths) _makePane(path)];
          _rightTab = rightIndex.clamp(0, _rightTabs.length - 1);
        }
        _sessionReady = true;
      });
      await _reloadBoth();
      if (!mounted) return;
      await context.read<SettingsController>().addRecent(_left.currentPath);
      _scheduleSaveSession();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        for (final controller in old) {
          controller.dispose();
        }
      });
    });
  }

  void _autoRefreshTick() {
    if (!mounted || !_sessionReady) return;
    final settings = context.read<SettingsController>();
    if (!settings.autoRefresh) return;
    final seen = <PaneController>{};
    for (final tab in [..._leftTabs, ..._rightTabs]) {
      if (seen.add(tab)) tab.autoRefresh();
    }
  }

  Future<void> _loadVolumes() async {
    final volumes = await _systemActions.listVolumes();
    if (!mounted) return;
    setState(() => _volumes = volumes);
  }

  Future<void> _ejectVolume(VolumeInfo volume) async {
    final ok = await _systemActions.ejectVolume(volume);
    if (!mounted) return;
    await _loadVolumes();
    if (!mounted) return;
    if (!ok) _showOperationMessage(tr(context, 'eject_failed'));
  }

  Future<void> _openTerminal() async {
    final ok = await _systemActions.openTerminal(_active.currentPath);
    if (!mounted || ok) return;
    _showOperationMessage(tr(context, 'terminal_failed'));
  }

  Future<void> _openHashes(FileEntry entry) async {
    await showDialog<void>(
      context: context,
      builder: (_) => HashDialog(path: entry.path),
    );
  }

  Future<void> _openDuplicateFinder(PaneController pane) async {
    await showDialog<void>(
      context: context,
      builder: (_) => DuplicatesDialog(folderPath: pane.currentPath),
    );
    if (mounted) await _reloadBoth();
  }

  Future<void> _openImageTools({
    String? folderPath,
    List<String>? selectedPaths,
  }) async {
    final changed = await showDialog<bool>(
      context: context,
      builder: (_) => ImageToolsDialog(
        folderPath: folderPath ?? _active.currentPath,
        selectedPaths: selectedPaths ??
            _active.selectedEntries
                .where((entry) => !entry.isDir)
                .map((entry) => entry.path)
                .toList(),
      ),
    );
    if (changed == true && mounted) await _reloadBoth();
  }

  Future<void> _openImageToolsForEntry(
    PaneController pane,
    FileEntry entry,
  ) async {
    if (entry.isDir) {
      await _openImageTools(folderPath: entry.path);
      return;
    }
    final selected = pane.selectedEntries
        .where((item) => !item.isDir)
        .map((item) => item.path)
        .toList();
    await _openImageTools(
      folderPath: pane.currentPath,
      selectedPaths: selected.contains(entry.path) ? selected : [entry.path],
    );
  }

  Future<void> _openCompare() async {
    await showDialog<void>(
      context: context,
      builder: (_) => CompareDialog(
        leftPath: _left.currentPath,
        rightPath: _right.currentPath,
      ),
    );
    if (mounted) await _reloadBoth();
  }

  Future<void> _openTextEditor(FileEntry entry) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => TextEditorDialog(path: entry.path),
    );
    if (saved == true && mounted) await _reloadBoth();
  }

  Future<FileOperationResult?> _runFileOperation({
    required List<String> sources,
    required String destinationDir,
    required bool move,
  }) async {
    if (sources.isEmpty) return null;
    final progress = FileOperationProgress();
    BuildContext? progressContext;
    final dialogFuture = showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        progressContext = dialogContext;
        return OperationProgressDialog(progress: progress);
      },
    );
    await WidgetsBinding.instance.endOfFrame;
    var applyAll = false;
    ConflictChoice? applyAllChoice;
    Future<ConflictChoice> resolver(String source, String destination) async {
      if (applyAll && applyAllChoice != null) return applyAllChoice!;
      if (!mounted) return ConflictChoice.cancel;
      final choice = await showConflictDialog(
        context,
        sourcePath: source,
        destinationPath: destination,
        applyAll: applyAll,
        onApplyAllChanged: (value) => applyAll = value,
      );
      if (applyAll) applyAllChoice = choice;
      return choice;
    }

    FileOperationResult? result;
    String? error;
    try {
      result = move
          ? await _fileOps.move(
              sources: sources,
              destinationDir: destinationDir,
              progress: progress,
              resolveConflict: resolver,
            )
          : await _fileOps.copy(
              sources: sources,
              destinationDir: destinationDir,
              progress: progress,
              resolveConflict: resolver,
            );
    } catch (failure) {
      error = '$failure';
      progress.setError(error);
    }
    if (progressContext != null && progressContext!.mounted) {
      Navigator.of(progressContext!).pop();
    }
    await dialogFuture;
    if (!mounted) return result;
    await _reloadBoth();
    if (!mounted) return result;
    if (error != null) {
      _showOperationMessage('${tr(context, 'operation_failed')}: $error');
    } else if (result != null) {
      if (result.cancelled) {
        _showOperationMessage(tr(context, 'op_cancelled'));
      } else if (result.failed > 0) {
        _showOperationMessage(
          '${tr(context, 'operation_failed')} '
          '(${result.completed}/${result.completed + result.failed})\n'
          '${result.failures.take(3).join('\n')}',
        );
      } else if (result.skipped > 0) {
        _showOperationMessage(
          '${tr(context, 'op_completed')}: ${result.completed}, '
          '${tr(context, 'op_skipped')}: ${result.skipped}',
        );
      }
    }
    return result;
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
    _scheduleSaveSession();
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
    _scheduleSaveSession();
  }

  void _addTab(int paneIdx) {
    final current = _pane(paneIdx);
    final tab = _makePane(current.currentPath);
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
    _scheduleSaveSession();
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
    _scheduleSaveSession();
  }

  Future<void> _reloadBoth() async {
    await Future.wait([
      for (final tab in [..._leftTabs, ..._rightTabs])
        tab.load(showHidden: _showHidden),
    ]);
    if (!mounted) return;
    final target = _initialSelectPath;
    if (target != null) {
      _initialSelectPath = null;
      for (final tab in [..._leftTabs, ..._rightTabs]) {
        for (final entry in tab.entries) {
          if (entry.path == target) {
            tab.selectOnly(entry);
            break;
          }
        }
      }
    }
  }

  Future<void> _dropFiles(List<String> paths, String destDir) async {
    final dest = p.normalize(destDir);
    final sources = paths
        .where((source) => p.normalize(p.dirname(source)) != dest)
        .toList();
    if (sources.isEmpty) return;
    await _runFileOperation(
      sources: sources,
      destinationDir: destDir,
      move: true,
    );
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
    final wasCut = _isCut;
    final result = await _runFileOperation(
      sources: List<String>.from(_clipPaths),
      destinationDir: pane.currentPath,
      move: wasCut,
    );
    if (wasCut &&
        result != null &&
        !result.cancelled &&
        result.failed == 0) {
      _clipPaths = const [];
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
          final result = await _runFileOperation(
            sources: selected.map((entry) => entry.path).toList(),
            destinationDir: destination,
            move: choice.action == SendAction.move,
          );
          if (result != null && result.failed == 0 && !result.cancelled) {
            _showOperationMessage(
              '${tr(context, 'send_completed')} (${result.completed})',
            );
          }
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
      case 'hashes':
        _openHashes(entry);
      case 'text_editor':
        _openTextEditor(entry);
      case 'find_duplicates':
        _openDuplicateFinder(pane);
      case 'images':
        _openImageToolsForEntry(pane, entry);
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

  Map<ShortcutActivator, VoidCallback> _shortcutBindings(
    SettingsController settings,
  ) {
    final actions = <String, VoidCallback>{
      'toggle_hidden': _toggleHidden,
      'switch_pane': () =>
          setState(() => _activePane = _activePane == 0 ? 1 : 0),
      'copy_other': () {
        if (_active.selected != null) {
          _onAction(_activePane, 'copy_other', _active.selected!);
        }
      },
      'move_other': () {
        if (_active.selected != null) {
          _onAction(_activePane, 'move_other', _active.selected!);
        }
      },
      'rename': () {
        if (_active.selected != null) {
          _rename(_active, _active.selected!);
        }
      },
      'delete': () => _delete(_active),
      'select_all': () => _active.selectAll(),
      'batch_rename': () => _batchRename(_active),
      'search': _searchFiles,
      'new_tab': () => _addTab(_activePane),
      'close_tab': () => _closeTab(_activePane, _tabIndex(_activePane)),
      'terminal': _openTerminal,
    };
    final bindings = <ShortcutActivator, VoidCallback>{};
    settings.shortcuts.forEach((action, combo) {
      final activator = parseShortcut(combo);
      final callback = actions[action];
      if (activator != null && callback != null) {
        bindings[activator] = callback;
      }
    });
    return bindings;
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
    if (settings.isLoaded && !_sessionRestored) {
      _sessionRestored = true;
      _restoreSession(settings);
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
    final showSidebar = MediaQuery.sizeOf(context).width >= 900;
    return CallbackShortcuts(
      bindings: _shortcutBindings(settings),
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
                tooltip: tr(context, 'tools_menu'),
                icon: const Icon(Icons.build_outlined),
                onSelected: (value) {
                  switch (value) {
                    case 'terminal':
                      _openTerminal();
                    case 'compare':
                      _openCompare();
                    case 'duplicates':
                      _openDuplicateFinder(_active);
                    case 'hashes':
                      final selected = _active.selected;
                      if (selected != null && !selected.isDir) {
                        _openHashes(selected);
                      } else {
                        _showOperationMessage(
                          tr(context, 'tools_select_file'),
                        );
                      }
                    case 'images':
                      _openImageTools();
                    case 'shortcuts':
                      showDialog<void>(
                        context: context,
                        builder: (_) => const ShortcutDialog(),
                      );
                  }
                },
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: 'terminal',
                    child: Text(tr(context, 'terminal_here')),
                  ),
                  PopupMenuItem(
                    value: 'compare',
                    child: Text(tr(context, 'tools_compare')),
                  ),
                  PopupMenuItem(
                    value: 'duplicates',
                    child: Text(tr(context, 'tools_duplicates')),
                  ),
                  PopupMenuItem(
                    value: 'hashes',
                    child: Text(tr(context, 'tools_hashes')),
                  ),
                  PopupMenuItem(
                    value: 'images',
                    child: Text(tr(context, 'tools_images')),
                  ),
                  PopupMenuItem(
                    value: 'shortcuts',
                    child: Text(tr(context, 'shortcuts_title')),
                  ),
                ],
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
          body: Row(
            children: [
              if (showSidebar)
                Sidebar(
                activePath: _active.currentPath,
                homePath: _platform.homePath,
                onHome: () => _active.cd(_platform.homePath),
                onQuickFolder: (folder) => _goQuickFolder(_active, folder),
                favorites: settings.favoritePaths,
                onFavoriteSelected: (path) => _active.cd(path),
                volumes: _volumes,
                onVolumeSelected: (volume) => _active.cd(volume.path),
                onEjectVolume: _ejectVolume,
                onRefreshVolumes: _loadVolumes,
                recentPaths: settings.recentPaths,
                onRecentSelected: (path) => _active.cd(path),
                onClearRecent: settings.clearRecent,
                onTerminal: _openTerminal,
              ),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
              final previewWidth =
                  constraints.maxWidth < 1100 ? 190.0 : 240.0;
              final leftFiles = FilePane(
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
                );
              final rightFiles = FilePane(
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
                );
              final sharedPreview = PreviewPanel(
                key: const ValueKey('shared-preview'),
                controller: _active,
                width: previewWidth,
              );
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
              final showLeft = settings.showLeftPane;
              final showRight = settings.showRightPane;
              final both = showLeft && showRight;
              final shared = settings.previewLayout == PreviewLayout.shared;
              if (!both) {
                if (shared) {
                  return Row(
                    children: [
                      if (showLeft) Expanded(child: leftFiles),
                      sharedPreview,
                      if (showRight) Expanded(child: rightFiles),
                    ],
                  );
                }
                if (showLeft) {
                  return Row(
                    children: [
                      if (settings.leftPreviewPosition == PreviewPosition.left)
                        leftPreview,
                      Expanded(child: leftFiles),
                      if (settings.leftPreviewPosition == PreviewPosition.right)
                        leftPreview,
                    ],
                  );
                }
                return Row(
                  children: [
                    if (settings.rightPreviewPosition == PreviewPosition.left)
                      rightPreview,
                    Expanded(child: rightFiles),
                    if (settings.rightPreviewPosition == PreviewPosition.right)
                      rightPreview,
                  ],
                );
              }
              const gap = 10.0;
              final reserved = shared ? previewWidth + gap : gap;
              final usable = constraints.maxWidth - reserved;
              if (usable <= 0) {
                return Row(
                  children: [
                    Expanded(child: leftFiles),
                    Expanded(child: rightFiles),
                  ],
                );
              }
              double previewAllowance = 0;
              if (!shared) {
                final leftWidth = settings.leftPreviewPosition ==
                        PreviewPosition.hidden
                    ? 0.0
                    : previewWidth;
                final rightWidth = settings.rightPreviewPosition ==
                        PreviewPosition.hidden
                    ? 0.0
                    : previewWidth;
                previewAllowance = leftWidth > rightWidth ? leftWidth : rightWidth;
              }
              final desiredMin = previewAllowance + 110.0;
              final half = usable / 2;
              final minGroup = desiredMin < half ? desiredMin : half;
              final minRatio = (minGroup / usable).clamp(0.15, 0.5).toDouble();
              final maxRatio = 1 - minRatio;
              final baseRatio = (_dragSplit ?? settings.paneSplitRatio)
                  .clamp(minRatio, maxRatio)
                  .toDouble();
              final leftWidth = usable * baseRatio;
              void updateDrag(DragUpdateDetails details) {
                final current = _dragSplit ?? baseRatio;
                final next = current + details.delta.dx / usable;
                setState(() => _dragSplit =
                    next.clamp(minRatio, maxRatio).toDouble());
              }
              void endDrag() {
                final value = _dragSplit;
                if (value != null) {
                  context.read<SettingsController>().setPaneSplitRatio(value);
                }
                setState(() => _dragSplit = null);
              }
              final divider = MouseRegion(
                cursor: SystemMouseCursors.resizeColumn,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onHorizontalDragUpdate: updateDrag,
                  onHorizontalDragEnd: (_) => endDrag(),
                  onHorizontalDragCancel: endDrag,
                  onDoubleTap: () {
                    context.read<SettingsController>().setPaneSplitRatio(0.5);
                    setState(() => _dragSplit = null);
                  },
                  child: SizedBox(
                    width: gap,
                    height: double.infinity,
                    child: Center(
                      child: Container(
                        width: 3,
                        height: 54,
                        decoration: BoxDecoration(
                          color: scheme.outlineVariant,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                  ),
                ),
              );
              if (shared) {
                return Row(
                  children: [
                    SizedBox(width: leftWidth, child: leftFiles),
                    divider,
                    sharedPreview,
                    Expanded(child: rightFiles),
                  ],
                );
              }
              return Row(
                children: [
                  SizedBox(
                    width: leftWidth,
                    child: Row(
                      children: [
                        if (settings.leftPreviewPosition == PreviewPosition.left)
                          leftPreview,
                        Expanded(child: leftFiles),
                        if (settings.leftPreviewPosition ==
                            PreviewPosition.right)
                          leftPreview,
                      ],
                    ),
                  ),
                  divider,
                  Expanded(
                    child: Row(
                      children: [
                        if (settings.rightPreviewPosition ==
                            PreviewPosition.left)
                          rightPreview,
                        Expanded(child: rightFiles),
                        if (settings.rightPreviewPosition ==
                            PreviewPosition.right)
                          rightPreview,
                      ],
                    ),
                  ),
                ],
              );
            },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
