import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import '../../../../core/i18n/l10n.dart';
import '../../../../core/platform/platform_service.dart';
import '../../../../core/utils/file_utils.dart';
import '../../data/models/file_entry.dart';
import '../../data/services/file_system_service.dart';
import '../../state/pane_controller.dart';

/// Icône + couleur selon le type de fichier.
({IconData icon, Color color}) iconForEntry(FileEntry e) {
  if (e.isDir) return (icon: Icons.folder, color: const Color(0xFFFFB74D));
  switch (e.extension) {
    case '.png': case '.jpg': case '.jpeg': case '.gif':
    case '.webp': case '.bmp': case '.ico': case '.svg':
      return (icon: Icons.image, color: const Color(0xFFFF7043));
    case '.mp4': case '.mkv': case '.avi': case '.mov':
    case '.webm': case '.flv':
      return (icon: Icons.movie, color: const Color(0xFFEF5350));
    case '.mp3': case '.wav': case '.ogg': case '.flac':
    case '.m4a': case '.aac':
      return (icon: Icons.audiotrack, color: const Color(0xFFAB47BC));
    case '.pdf':
      return (icon: Icons.picture_as_pdf, color: const Color(0xFFE53935));
    case '.txt': case '.md': case '.log':
      return (icon: Icons.description, color: const Color(0xFF81D4FA));
    case '.doc': case '.docx': case '.odt':
      return (icon: Icons.article, color: const Color(0xFF42A5F5));
    case '.xls': case '.xlsx': case '.ods': case '.csv':
      return (icon: Icons.table_chart, color: const Color(0xFF66BB6A));
    case '.zip': case '.tar': case '.gz': case '.bz2':
    case '.xz': case '.7z': case '.rar':
      return (icon: Icons.folder_zip, color: const Color(0xFFFFA726));
    case '.dart': case '.py': case '.js': case '.ts': case '.html':
    case '.css': case '.json': case '.yaml': case '.yml': case '.xml':
    case '.c': case '.cpp': case '.h': case '.rs': case '.sh':
      return (icon: Icons.code, color: const Color(0xFF4DB6AC));
    case '.exe': case '.bin': case '.app': case '.deb':
    case '.rpm': case '.flatpak':
      return (icon: Icons.terminal, color: const Color(0xFF4FC3F7));
    default:
      return (icon: Icons.insert_drive_file, color: const Color(0xFF90A4AE));
  }
}

class FilePane extends StatefulWidget {
  const FilePane({
    super.key,
    required this.controller,
    required this.active,
    required this.onActivate,
    required this.onOpen,
    required this.onAction,
    required this.onNewFolder,
    required this.onQuickFolder,
    required this.locale,
    required this.tabs,
    required this.activeTab,
    required this.onTabSelected,
    required this.onAddTab,
    required this.onCloseTab,
    required this.favorites,
    required this.isFavorite,
    required this.onToggleFavorite,
    required this.onFavoriteSelected,
    required this.onDropFiles,
    required this.onNetwork,
    required this.onConnectServer,
    required this.onSambaShare,
    this.onPathSubmitted,
  });

  final PaneController controller;
  final bool active;
  final VoidCallback onActivate;
  final void Function(FileEntry) onOpen;
  final void Function(String action, FileEntry entry) onAction;
  final VoidCallback onNewFolder;
  final ValueChanged<QuickFolder> onQuickFolder;
  final Locale locale;
  final List<PaneController> tabs;
  final int activeTab;
  final ValueChanged<int> onTabSelected;
  final VoidCallback onAddTab;
  final ValueChanged<int> onCloseTab;
  final List<String> favorites;
  final bool isFavorite;
  final VoidCallback onToggleFavorite;
  final ValueChanged<String> onFavoriteSelected;
  final void Function(List<String> paths, String destDir) onDropFiles;
  final VoidCallback onNetwork;
  final VoidCallback onConnectServer;
  final ValueChanged<String> onSambaShare;
  final Future<bool> Function(String path)? onPathSubmitted;

  @override
  State<FilePane> createState() => _FilePaneState();
}

class _FilePaneState extends State<FilePane> {
  final _pathCtl = TextEditingController();
  final _pathFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    _pathCtl.text = widget.controller.currentPath;
    widget.controller.addListener(_syncPath);
  }

  @override
  void didUpdateWidget(covariant FilePane oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_syncPath);
      widget.controller.addListener(_syncPath);
      _pathCtl.text = widget.controller.currentPath;
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_syncPath);
    _pathCtl.dispose();
    _pathFocus.dispose();
    super.dispose();
  }

  void _syncPath() {
    if (!_pathFocus.hasFocus &&
        _pathCtl.text != widget.controller.currentPath) {
      _pathCtl.text = widget.controller.currentPath;
    }
  }

  void _showMenu(BuildContext context, Offset pos, FileEntry entry) {
    final multi = widget.controller.selection.length > 1;
    showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(pos.dx, pos.dy, pos.dx, pos.dy),
      items: [
        PopupMenuItem(value: 'open', child: Text(tr(context, 'open'))),
        if (!entry.isDir && (Platform.isWindows || Platform.isLinux))
          PopupMenuItem(
              value: 'open_with', child: Text(tr(context, 'open_with'))),
        PopupMenuItem(
          value: 'images',
          child: Text(tr(context, 'tools_images')),
        ),
        PopupMenuItem(value: 'copy', child: Text(tr(context, 'copy'))),
        PopupMenuItem(value: 'cut', child: Text(tr(context, 'cut'))),
        PopupMenuItem(value: 'paste', child: Text(tr(context, 'paste'))),
        PopupMenuItem(value: 'send_to', child: Text(tr(context, 'send_to'))),
        if (!entry.isDir)
          PopupMenuItem(
            value: 'hashes',
            child: Text(tr(context, 'tools_hashes')),
          ),
        if (!entry.isDir)
          PopupMenuItem(
            value: 'text_editor',
            child: Text(tr(context, 'tools_editor')),
          ),
        if (entry.isDir)
          PopupMenuItem(
            value: 'find_duplicates',
            child: Text(tr(context, 'tools_duplicates')),
          ),
        PopupMenuItem(value: 'share', child: Text(tr(context, 'share'))),
        if (Platform.isLinux && entry.isDir)
          PopupMenuItem(
            value: 'samba_share',
            child: Text(tr(context, 'samba_share')),
          ),
        const PopupMenuDivider(),
        PopupMenuItem(value: 'rename', child: Text(tr(context, 'rename'))),
        if (multi)
          PopupMenuItem(
              value: 'batch_rename', child: Text(tr(context, 'batch_rename'))),
        PopupMenuItem(value: 'delete', child: Text(tr(context, 'delete'))),
        const PopupMenuDivider(),
        PopupMenuItem(value: 'compress', child: Text(tr(context, 'compress'))),
        if (!entry.isDir &&
            const {
              '.zip',
              '.cbz',
              '.tar',
              '.tar.gz',
              '.tgz',
              '.tar.bz2',
              '.tbz',
              '.tbz2',
              '.tar.xz',
              '.txz',
              '.7z',
              '.rar',
              '.gz',
              '.bz2',
              '.xz',
            }.any(entry.path.toLowerCase().endsWith))
          PopupMenuItem(value: 'extract', child: Text(tr(context, 'extract_here'))),
        const PopupMenuDivider(),
        PopupMenuItem(value: 'newfolder', child: Text(tr(context, 'new_folder'))),
        PopupMenuItem(value: 'props', child: Text(tr(context, 'properties'))),
      ],
    ).then((action) {
      if (action != null) widget.onAction(action, entry);
    });
  }

  List<String> _dragPaths(FileEntry entry) {
    final selection = widget.controller.selection;
    if (selection.contains(entry.path) && selection.length > 1) {
      return selection.toList();
    }
    return [entry.path];
  }

  bool _canDrop(List<String> paths, String destDir) {
    final dest = p.normalize(destDir);
    for (final src in paths) {
      final normalized = p.normalize(src);
      if (normalized == dest) return false;
      if (p.normalize(p.dirname(src)) == dest) return false;
      if (p.isWithin(normalized, dest)) return false;
    }
    return true;
  }

  Widget _dragFeedback(
    BuildContext context,
    FileEntry entry,
    int count,
  ) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: Colors.transparent,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: scheme.inverseSurface,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              iconForEntry(entry).icon,
              size: 16,
              color: scheme.onInverseSurface,
            ),
            const SizedBox(width: 6),
            Text(
              count > 1 ? '$count' : entry.name,
              style: TextStyle(fontSize: 12, color: scheme.onInverseSurface),
            ),
          ],
        ),
      ),
    );
  }

  Widget _wrapDrag(
    BuildContext context,
    FileEntry entry,
    Widget child,
  ) {
    final paths = _dragPaths(entry);
    return Draggable<List<String>>(
      data: paths,
      feedback: _dragFeedback(context, entry, paths.length),
      childWhenDragging: Opacity(opacity: 0.35, child: child),
      child: child,
    );
  }

  Widget _wrapDropTarget({
    required BuildContext context,
    required String destDir,
    required Widget child,
  }) {
    return DragTarget<List<String>>(
      onWillAcceptWithDetails: (details) => _canDrop(details.data, destDir),
      onAcceptWithDetails: (details) =>
          widget.onDropFiles(details.data, destDir),
      builder: (context, candidates, rejected) {
        final scheme = Theme.of(context).colorScheme;
        final hovering = candidates.isNotEmpty;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          decoration: BoxDecoration(
            color: hovering
                ? scheme.primary.withOpacity(0.10)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: child,
        );
      },
    );
  }

  Widget _tile(BuildContext context, FileEntry entry) {
    final selected = widget.controller.selection.contains(entry.path);
    final primary = widget.controller.selected?.path == entry.path;
    final ic = iconForEntry(entry);
    final scheme = Theme.of(context).colorScheme;
    final tile = GestureDetector(
      onTap: () {
        widget.onActivate();
        final kb = HardwareKeyboard.instance;
        if (kb.isControlPressed) {
          widget.controller.toggleSelect(entry.path);
        } else if (kb.isShiftPressed && widget.controller.selected != null) {
          widget.controller
              .rangeSelect(widget.controller.selected!.path, entry.path);
        } else {
          widget.controller.selectOnly(entry);
        }
      },
      onDoubleTap: () {
        widget.onActivate();
        widget.onOpen(entry);
      },
      onSecondaryTapUp: (d) {
        widget.onActivate();
        if (!widget.controller.selection.contains(entry.path)) {
          widget.controller.selectOnly(entry);
        }
        _showMenu(context, d.globalPosition, entry);
      },
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
        decoration: BoxDecoration(
          color: primary
              ? scheme.primary.withOpacity(0.16)
              : (selected ? scheme.primary.withOpacity(0.08) : null),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            Icon(
              ic.icon,
              size: 20,
              color: entry.isHidden
                  ? scheme.onSurfaceVariant.withOpacity(0.5)
                  : ic.color,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                entry.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  color: entry.isHidden
                      ? scheme.onSurfaceVariant.withOpacity(0.55)
                      : scheme.onSurface,
                  fontWeight: entry.isDir ? FontWeight.w600 : null,
                ),
              ),
            ),
            if (!entry.isDir)
              SizedBox(
                width: 70,
                child: Text(formatSize(entry.size, widget.locale),
                    textAlign: TextAlign.right,
                    style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant)),
              ),
            SizedBox(
              width: 110,
              child: Text(formatDate(entry.modified),
                  textAlign: TextAlign.right,
                  style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant)),
            ),
          ],
        ),
      ),
    );
    final draggable = _wrapDrag(context, entry, tile);
    if (entry.isDir) {
      return _wrapDropTarget(
        context: context,
        destDir: entry.path,
        child: draggable,
      );
    }
    return draggable;
  }

  Widget _gridItem(BuildContext context, FileEntry entry) {
    final selected = widget.controller.selection.contains(entry.path);
    final primary = widget.controller.selected?.path == entry.path;
    final ic = iconForEntry(entry);
    final scheme = Theme.of(context).colorScheme;
    final item = GestureDetector(
      onTap: () {
        widget.onActivate();
        final kb = HardwareKeyboard.instance;
        if (kb.isControlPressed) {
          widget.controller.toggleSelect(entry.path);
        } else if (kb.isShiftPressed && widget.controller.selected != null) {
          widget.controller
              .rangeSelect(widget.controller.selected!.path, entry.path);
        } else {
          widget.controller.selectOnly(entry);
        }
      },
      onDoubleTap: () {
        widget.onActivate();
        widget.onOpen(entry);
      },
      onSecondaryTapUp: (d) {
        widget.onActivate();
        if (!widget.controller.selection.contains(entry.path)) {
          widget.controller.selectOnly(entry);
        }
        _showMenu(context, d.globalPosition, entry);
      },
      child: Container(
        margin: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: primary
              ? scheme.primary.withOpacity(0.18)
              : (selected
                  ? scheme.primary.withOpacity(0.08)
                  : scheme.surfaceContainerHigh.withOpacity(0.55)),
          borderRadius: BorderRadius.circular(10),
          border: primary
              ? Border.all(color: scheme.primary.withOpacity(0.55))
              : Border.all(color: scheme.outlineVariant.withOpacity(0.5)),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              ic.icon,
              size: 40,
              color: entry.isHidden
                  ? scheme.onSurfaceVariant.withOpacity(0.5)
                  : ic.color,
            ),
            const SizedBox(height: 6),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                entry.name,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  color: entry.isHidden
                      ? scheme.onSurfaceVariant.withOpacity(0.55)
                      : scheme.onSurface,
                ),
              ),
            ),
          ],
        ),
      ),
    );
    final draggable = _wrapDrag(context, entry, item);
    if (entry.isDir) {
      return _wrapDropTarget(
        context: context,
        destDir: entry.path,
        child: draggable,
      );
    }
    return draggable;
  }

  Widget _compactButton({
    required String tooltip,
    required IconData icon,
    required VoidCallback? onPressed,
  }) =>
      SizedBox(
        width: 32,
        height: 32,
        child: IconButton(
          tooltip: tooltip,
          padding: EdgeInsets.zero,
          visualDensity: VisualDensity.compact,
          constraints: const BoxConstraints.tightFor(width: 32, height: 32),
          icon: Icon(icon, size: 18),
          onPressed: onPressed,
        ),
      );

  Widget _navigationButtons(BuildContext context, PaneController controller) =>
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _compactButton(
            tooltip: '<-',
            icon: Icons.arrow_back,
            onPressed: controller.canGoBack ? controller.back : null,
          ),
          _compactButton(
            tooltip: '->',
            icon: Icons.arrow_forward,
            onPressed: controller.canGoForward ? controller.forward : null,
          ),
          _compactButton(
            tooltip: '..',
            icon: Icons.arrow_upward,
            onPressed: controller.goUp,
          ),
          _compactButton(
            tooltip: tr(context, 'refresh'),
            icon: Icons.refresh,
            onPressed: controller.refresh,
          ),
        ],
      );

  Widget _pathField(PaneController controller) => Expanded(
        child: TextField(
          controller: _pathCtl,
          focusNode: _pathFocus,
          style: const TextStyle(fontSize: 12),
          decoration: InputDecoration(
            isDense: true,
            prefixIcon: PopupMenuButton<Object>(
              tooltip: tr(context, 'quick_folders'),
              padding: EdgeInsets.zero,
              icon: const Icon(Icons.folder_special, size: 18),
              onSelected: (value) {
                if (value is QuickFolder) {
                  widget.onQuickFolder(value);
                } else if (value == 'network') {
                  widget.onNetwork();
                } else if (value == 'connect_server') {
                  widget.onConnectServer();
                } else if (value == 'samba_current') {
                  widget.onSambaShare(widget.controller.currentPath);
                } else if (value is String) {
                  widget.onFavoriteSelected(value);
                }
              },
              itemBuilder: (context) {
                final scheme = Theme.of(context).colorScheme;
                return [
                  for (final folder in QuickFolder.values)
                    PopupMenuItem<Object>(
                      value: folder,
                      child: Row(
                        children: [
                          Icon(_quickFolderIcon(folder), size: 18),
                          const SizedBox(width: 8),
                          Text(tr(context, folder.localizationKey)),
                        ],
                      ),
                    ),
                  const PopupMenuDivider(),
                  PopupMenuItem<Object>(
                    value: 'network',
                    child: Row(
                      children: [
                        const Icon(Icons.lan_outlined, size: 18),
                        const SizedBox(width: 8),
                        Text(tr(context, 'network')),
                      ],
                    ),
                  ),
                  PopupMenuItem<Object>(
                    value: 'connect_server',
                    child: Row(
                      children: [
                        const Icon(Icons.login, size: 18),
                        const SizedBox(width: 8),
                        Text(tr(context, 'connect_server')),
                      ],
                    ),
                  ),
                  if (Platform.isLinux)
                    PopupMenuItem<Object>(
                      value: 'samba_current',
                      child: Row(
                        children: [
                          const Icon(Icons.folder_shared_outlined, size: 18),
                          const SizedBox(width: 8),
                          Text(tr(context, 'samba_share_current')),
                        ],
                      ),
                    ),
                  if (widget.favorites.isNotEmpty) ...[
                    const PopupMenuDivider(),
                    PopupMenuItem<Object>(
                      enabled: false,
                      height: 28,
                      child: Text(
                        tr(context, 'favorites'),
                        style: TextStyle(
                          fontSize: 11,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    for (final path in widget.favorites)
                      PopupMenuItem<Object>(
                        value: path,
                        child: Row(
                          children: [
                            Icon(Icons.star, size: 16, color: scheme.primary),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                p.basename(path).isEmpty
                                    ? path
                                    : p.basename(path),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ];
              },
            ),
            suffixIcon: IconButton(
              tooltip: tr(
                context,
                widget.isFavorite ? 'remove_favorite' : 'add_favorite',
              ),
              padding: EdgeInsets.zero,
              iconSize: 18,
              icon: Icon(
                widget.isFavorite ? Icons.star : Icons.star_border,
              ),
              onPressed: widget.onToggleFavorite,
            ),
            suffixIconConstraints:
                const BoxConstraints(minWidth: 32, minHeight: 32),
            prefixIconConstraints:
                const BoxConstraints(minWidth: 32, minHeight: 32),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            border: const OutlineInputBorder(),
          ),
          onSubmitted: (value) async {
            _pathFocus.unfocus();
            var ok = true;
            final handler = widget.onPathSubmitted;
            if (handler != null) {
              ok = await handler(value);
            } else {
              await controller.cd(value);
            }
            if (!mounted) return;
            if (!ok) _pathCtl.text = controller.currentPath;
          },
          onTap: widget.onActivate,
        ),
      );

  Widget _actionButtons(BuildContext context, PaneController controller) =>
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _compactButton(
            tooltip: tr(context, 'new_folder'),
            icon: Icons.create_new_folder,
            onPressed: widget.onNewFolder,
          ),
          SizedBox(
            width: 32,
            height: 32,
            child: PopupMenuButton<SortBy>(
              tooltip: tr(context, 'sort_name'),
              padding: EdgeInsets.zero,
              iconSize: 18,
              onSelected: controller.setSort,
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: SortBy.name,
                  child: Text(tr(context, 'sort_name')),
                ),
                PopupMenuItem(
                  value: SortBy.size,
                  child: Text(tr(context, 'sort_size')),
                ),
                PopupMenuItem(
                  value: SortBy.date,
                  child: Text(tr(context, 'sort_date')),
                ),
              ],
              icon: const Icon(Icons.sort),
            ),
          ),
          _compactButton(
            tooltip: tr(context, 'view_mode'),
            icon: controller.viewMode == ViewMode.list
                ? Icons.grid_view
                : Icons.view_list,
            onPressed: () => controller.setViewMode(
              controller.viewMode == ViewMode.list
                  ? ViewMode.grid
                  : ViewMode.list,
            ),
          ),
        ],
      );

  Widget _toolbar(BuildContext context, PaneController controller) =>
      LayoutBuilder(
        builder: (context, constraints) {
          final navigation = _navigationButtons(context, controller);
          final path = _pathField(controller);
          final actions = _actionButtons(context, controller);
          if (constraints.maxWidth < 420) {
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(children: [navigation, path]),
                Align(alignment: Alignment.centerRight, child: actions),
              ],
            );
          }
          return Row(children: [navigation, path, actions]);
        },
      );

  Widget _tabsBar(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge(widget.tabs),
        builder: (context, _) {
          final scheme = Theme.of(context).colorScheme;
          return Container(
            height: 34,
            color: scheme.surfaceContainer,
            child: Row(
              children: [
                Expanded(
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      for (var i = 0; i < widget.tabs.length; i++)
                        _tabChip(context, i, widget.tabs[i]),
                    ],
                  ),
                ),
                _compactButton(
                  tooltip: tr(context, 'new_tab'),
                  icon: Icons.add,
                  onPressed: widget.onAddTab,
                ),
              ],
            ),
          );
        },
      );

  Widget _tabChip(BuildContext context, int index, PaneController controller) {
    final scheme = Theme.of(context).colorScheme;
    final active = index == widget.activeTab;
    final title = p.basename(controller.currentPath);
    return InkWell(
      onTap: () => widget.onTabSelected(index),
      child: Container(
        constraints: const BoxConstraints(minWidth: 72, maxWidth: 170),
        height: 34,
        padding: const EdgeInsets.only(left: 9, right: 4),
        decoration: BoxDecoration(
          color: active ? scheme.surfaceContainerLow : Colors.transparent,
          border: Border(
            bottom: BorderSide(
              color: active ? scheme.primary : Colors.transparent,
              width: 2,
            ),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.folder_outlined,
              size: 14,
              color: active ? scheme.primary : scheme.onSurfaceVariant,
            ),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                title.isEmpty ? controller.currentPath : title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: active ? FontWeight.w600 : FontWeight.normal,
                ),
              ),
            ),
            if (widget.tabs.length > 1)
              InkWell(
                onTap: () => widget.onCloseTab(index),
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Tooltip(
                    message: tr(context, 'close_tab'),
                    child: Icon(Icons.close, size: 13, color: scheme.onSurfaceVariant),
                  ),
                ),
              )
            else
              const SizedBox(width: 6),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final c = widget.controller;
    return Container(
      margin: const EdgeInsets.all(6),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: widget.active
              ? scheme.primary.withOpacity(0.65)
              : scheme.outlineVariant.withOpacity(0.7),
          width: widget.active ? 1.5 : 1,
        ),
      ),
      child: Column(
        children: [
          _tabsBar(context),
          const Divider(height: 1),
          Container(
            color: widget.active
                ? scheme.primary.withOpacity(0.08)
                : scheme.surfaceContainerHigh,
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            child: _toolbar(context, c),
          ),
          const Divider(height: 1),
          Expanded(
            child: _wrapDropTarget(
              context: context,
              destDir: c.currentPath,
              child: ListenableBuilder(
                listenable: c,
                builder: (context, _) {
                  if (c.loading) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  if (c.error != null) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: SelectableText(
                          '${tr(context, 'folder_access_failed')}\n${c.error}',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    );
                  }
                  if (c.entries.isEmpty) {
                    return Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.folder_open,
                            size: 40,
                            color: scheme.outline,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            tr(context, 'empty'),
                            style: TextStyle(
                              fontSize: 12,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    );
                  }
                  if (c.viewMode == ViewMode.grid) {
                    return GridView.builder(
                      padding: const EdgeInsets.all(4),
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 3,
                        childAspectRatio: 1.0,
                      ),
                      itemCount: c.entries.length,
                      itemBuilder: (context, i) =>
                          _gridItem(context, c.entries[i]),
                    );
                  }
                  return ListView.builder(
                    itemCount: c.entries.length,
                    itemBuilder: (context, i) => _tile(context, c.entries[i]),
                  );
                },
              ),
            ),
          ),
            ListenableBuilder(
              listenable: c,
              builder: (context, _) {
                if (c.entries.isEmpty) return const SizedBox.shrink();
                return Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  child: Text(
                    '${c.selection.length} ${tr(context, 'selected')} · '
                    '${tr(context, 'selection_hint')}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}

IconData _quickFolderIcon(QuickFolder folder) => switch (folder) {
      QuickFolder.desktop => Icons.desktop_windows,
      QuickFolder.downloads => Icons.download,
      QuickFolder.videos => Icons.video_library,
      QuickFolder.pictures => Icons.image,
      QuickFolder.documents => Icons.description,
      QuickFolder.music => Icons.music_note,
    };
