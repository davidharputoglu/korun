import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/i18n/l10n.dart';
import '../../../core/settings/settings_controller.dart';
import '../../files/data/services/file_system_service.dart';
import 'about_dialog.dart';
import 'guide_dialog.dart';
import 'theme_dialog.dart';

class SettingsDialog extends StatelessWidget {
  const SettingsDialog({super.key, required this.onShowHiddenChanged});

  final VoidCallback onShowHiddenChanged;

  List<DropdownMenuItem<PreviewPosition>> _previewPositionItems(
    BuildContext context,
  ) =>
      [
        DropdownMenuItem(
          value: PreviewPosition.left,
          child: Text(tr(context, 'preview_position_left')),
        ),
        DropdownMenuItem(
          value: PreviewPosition.right,
          child: Text(tr(context, 'preview_position_right')),
        ),
        DropdownMenuItem(
          value: PreviewPosition.hidden,
          child: Text(tr(context, 'preview_position_hidden')),
        ),
      ];

  @override
  Widget build(BuildContext context) {
    final s = context.watch<SettingsController>();
    return AlertDialog(
      title: Text(tr(context, 'settings')),
      content: SizedBox(
        width: 400,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SwitchListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(tr(context, 'show_hidden')),
                value: s.showHidden,
                onChanged: (_) async {
                  await s.toggleHidden();
                  onShowHiddenChanged();
                },
              ),
              SwitchListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(tr(context, 'show_left_pane')),
                value: s.showLeftPane,
                onChanged: (!s.showRightPane && s.showLeftPane)
                    ? null
                    : s.setShowLeftPane,
              ),
              SwitchListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(tr(context, 'show_right_pane')),
                value: s.showRightPane,
                onChanged: (!s.showLeftPane && s.showRightPane)
                    ? null
                    : s.setShowRightPane,
              ),
              SwitchListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(tr(context, 'use_trash')),
                value: s.useTrash,
                onChanged: s.setUseTrash,
              ),
              SwitchListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(tr(context, 'auto_refresh')),
                value: s.autoRefresh,
                onChanged: s.setAutoRefresh,
              ),
              const SizedBox(height: 6),
              DropdownButtonFormField<ViewMode>(
                value: s.defaultViewMode,
                decoration: InputDecoration(
                  labelText: tr(context, 'default_view'),
                ),
                items: [
                  DropdownMenuItem(
                    value: ViewMode.list,
                    child: Text(tr(context, 'view_list')),
                  ),
                  DropdownMenuItem(
                    value: ViewMode.grid,
                    child: Text(tr(context, 'view_grid')),
                  ),
                ],
                onChanged: (value) {
                  if (value != null) s.setDefaultViewMode(value);
                },
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<SortBy>(
                value: s.defaultSortBy,
                decoration: InputDecoration(
                  labelText: tr(context, 'default_sort'),
                ),
                items: [
                  DropdownMenuItem(
                    value: SortBy.name,
                    child: Text(tr(context, 'sort_name')),
                  ),
                  DropdownMenuItem(
                    value: SortBy.size,
                    child: Text(tr(context, 'sort_size')),
                  ),
                  DropdownMenuItem(
                    value: SortBy.date,
                    child: Text(tr(context, 'sort_date')),
                  ),
                ],
                onChanged: (value) {
                  if (value != null) s.setDefaultSortBy(value);
                },
              ),
              const SizedBox(height: 4),
              SwitchListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(tr(context, 'sort_ascending')),
                value: s.defaultSortAscending,
                onChanged: s.setDefaultSortAscending,
              ),
              const Divider(height: 20),
              DropdownButtonFormField<PreviewLayout>(
                value: s.previewLayout,
                decoration: InputDecoration(
                  labelText: tr(context, 'preview_layout'),
                ),
                items: [
                  DropdownMenuItem(
                    value: PreviewLayout.separate,
                    child: Text(tr(context, 'preview_layout_separate')),
                  ),
                  DropdownMenuItem(
                    value: PreviewLayout.shared,
                    child: Text(tr(context, 'preview_layout_shared')),
                  ),
                ],
                onChanged: (value) {
                  if (value != null) s.setPreviewLayout(value);
                },
              ),
              if (s.previewLayout == PreviewLayout.separate) ...[
                const SizedBox(height: 8),
                DropdownButtonFormField<PreviewPosition>(
                  value: s.leftPreviewPosition,
                  decoration: InputDecoration(
                    labelText: tr(context, 'left_preview_position'),
                  ),
                  items: _previewPositionItems(context),
                  onChanged: (value) {
                    if (value != null) s.setLeftPreviewPosition(value);
                  },
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<PreviewPosition>(
                  value: s.rightPreviewPosition,
                  decoration: InputDecoration(
                    labelText: tr(context, 'right_preview_position'),
                  ),
                  items: _previewPositionItems(context),
                  onChanged: (value) {
                    if (value != null) s.setRightPreviewPosition(value);
                  },
                ),
              ],
              const Divider(height: 20),
              SwitchListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(tr(context, 'otken_title')),
                value: s.otkenEnabled,
                onChanged: s.setOtkenEnabled,
              ),
              const Divider(),
              DropdownButtonFormField<String>(
                value: s.locale.languageCode,
                decoration:
                    InputDecoration(labelText: tr(context, 'language_title')),
                items: [
                  for (final language in L10n.nativeNames.entries)
                    DropdownMenuItem(
                      value: language.key,
                      child: Text(language.value),
                    ),
                ],
                onChanged: (code) {
                  if (code != null) s.setLocale(Locale(code));
                },
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  icon: const Icon(Icons.help_outline),
                  label: Text(tr(context, 'guide_button')),
                  onPressed: () => showUserGuide(context),
                ),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  icon: const Icon(Icons.palette_outlined),
                  label: Text(tr(context, 'theme_title')),
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (_) => const ThemeDialog(),
                  ),
                ),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  icon: const Icon(Icons.policy_outlined),
                  label: Text(tr(context, 'legal_information')),
                  onPressed: () => showKorunLicenses(context),
                ),
              ),
            ],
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
