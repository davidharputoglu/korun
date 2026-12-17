import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../../../../core/i18n/l10n.dart';
import '../../../../core/platform/platform_service.dart';
import '../../../../core/platform/system_actions.dart';

class Sidebar extends StatelessWidget {
  const Sidebar({
    super.key,
    required this.activePath,
    required this.homePath,
    required this.onHome,
    required this.onQuickFolder,
    required this.favorites,
    required this.onFavoriteSelected,
    required this.volumes,
    required this.onVolumeSelected,
    required this.onEjectVolume,
    required this.onRefreshVolumes,
    required this.recentPaths,
    required this.onRecentSelected,
    required this.onClearRecent,
    required this.onTerminal,
  });

  final String activePath;
  final String homePath;
  final VoidCallback onHome;
  final ValueChanged<QuickFolder> onQuickFolder;
  final List<String> favorites;
  final ValueChanged<String> onFavoriteSelected;
  final List<VolumeInfo> volumes;
  final ValueChanged<VolumeInfo> onVolumeSelected;
  final ValueChanged<VolumeInfo> onEjectVolume;
  final VoidCallback onRefreshVolumes;
  final List<String> recentPaths;
  final ValueChanged<String> onRecentSelected;
  final VoidCallback onClearRecent;
  final VoidCallback onTerminal;

  IconData _quickIcon(QuickFolder folder) => switch (folder) {
        QuickFolder.desktop => Icons.desktop_windows_outlined,
        QuickFolder.downloads => Icons.download_outlined,
        QuickFolder.videos => Icons.movie_outlined,
        QuickFolder.pictures => Icons.image_outlined,
        QuickFolder.documents => Icons.description_outlined,
        QuickFolder.music => Icons.music_note_outlined,
      };

  Widget _tile(
    BuildContext context, {
    required IconData icon,
    required String title,
    String? subtitle,
    String? tooltip,
    bool active = false,
    VoidCallback? onTap,
    Widget? trailing,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      child: Container(
        color: active ? scheme.primaryContainer.withOpacity(0.45) : null,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        child: Row(
          children: [
            Icon(
              icon,
              size: 16,
              color: active ? scheme.primary : scheme.onSurfaceVariant,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Tooltip(
                message: tooltip ?? subtitle ?? title,
                waitDuration: const Duration(milliseconds: 500),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight:
                            active ? FontWeight.w600 : FontWeight.normal,
                      ),
                    ),
                    if (subtitle != null && subtitle.isNotEmpty)
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
            ),
            if (trailing != null) trailing,
          ],
        ),
      ),
    );
  }

  Widget _header(BuildContext context, String title, {Widget? trailing}) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 10, 4, 2),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title.toUpperCase(),
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.4,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
          if (trailing != null) trailing,
        ],
      ),
    );
  }

  String _basename(String path) {
    if (path == '/') return '/';
    final trimmed = path.endsWith('/') && path.length > 1
        ? path.substring(0, path.length - 1)
        : path;
    final name = p.basename(trimmed);
    return name.isEmpty ? trimmed : name;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final normalizedActive = p.normalize(activePath);
    return Container(
      width: 205,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        border: Border(right: BorderSide(color: scheme.outlineVariant)),
      ),
      child: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(bottom: 8),
              children: [
                _header(context, tr(context, 'quick_access')),
                _tile(
                  context,
                  icon: Icons.home_outlined,
                  title: tr(context, 'home'),
                  subtitle: homePath,
                  active: normalizedActive == p.normalize(homePath),
                  onTap: onHome,
                ),
                for (final folder in QuickFolder.values)
                  _tile(
                    context,
                    icon: _quickIcon(folder),
                    title: tr(context, folder.localizationKey),
                    onTap: () => onQuickFolder(folder),
                  ),
                if (favorites.isNotEmpty) ...[
                  _header(context, tr(context, 'favorites')),
                  for (final path in favorites)
                    _tile(
                      context,
                      icon: Icons.star_outline,
                      title: _basename(path),
                      subtitle: path,
                      active: normalizedActive == p.normalize(path),
                      onTap: () => onFavoriteSelected(path),
                    ),
                ],
                _header(
                  context,
                  tr(context, 'volumes'),
                  trailing: InkWell(
                    onTap: onRefreshVolumes,
                    borderRadius: BorderRadius.circular(4),
                    child: Padding(
                      padding: const EdgeInsets.all(3),
                      child: Icon(
                        Icons.refresh,
                        size: 15,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
                if (volumes.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    child: Text(
                      tr(context, 'volumes_none'),
                      style: TextStyle(
                        fontSize: 11.5,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  )
                else
                  for (final volume in volumes)
                    _tile(
                      context,
                      icon: volume.removable
                          ? Icons.usb_outlined
                          : Icons.storage_outlined,
                      title: volume.name,
                      subtitle: volume.path,
                      active: normalizedActive == p.normalize(volume.path),
                      onTap: () => onVolumeSelected(volume),
                      trailing: volume.removable
                          ? InkWell(
                              onTap: () => onEjectVolume(volume),
                              borderRadius: BorderRadius.circular(4),
                              child: Tooltip(
                                message: tr(context, 'eject'),
                                child: Padding(
                                  padding: const EdgeInsets.all(3),
                                  child: Icon(
                                    Icons.eject_outlined,
                                    size: 16,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            )
                          : null,
                    ),
                _header(
                  context,
                  tr(context, 'recent'),
                  trailing: recentPaths.isEmpty
                      ? null
                      : InkWell(
                          onTap: onClearRecent,
                          borderRadius: BorderRadius.circular(4),
                          child: Tooltip(
                            message: tr(context, 'clear_recent'),
                            child: Padding(
                              padding: const EdgeInsets.all(3),
                              child: Icon(
                                Icons.clear_all,
                                size: 16,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ),
                ),
                if (recentPaths.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    child: Text(
                      tr(context, 'recent_none'),
                      style: TextStyle(
                        fontSize: 11.5,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  )
                else
                  for (final path in recentPaths.take(10))
                    _tile(
                      context,
                      icon: Icons.history,
                      title: _basename(path),
                      subtitle: path,
                      active: normalizedActive == p.normalize(path),
                      onTap: () => onRecentSelected(path),
                    ),
              ],
            ),
          ),
          const Divider(height: 1),
          _tile(
            context,
            icon: Icons.terminal,
            title: tr(context, 'terminal_here'),
            tooltip: tr(context, 'terminal_here'),
            onTap: onTerminal,
          ),
        ],
      ),
    );
  }
}
