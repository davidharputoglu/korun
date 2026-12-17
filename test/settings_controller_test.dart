import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:korun/core/settings/settings_controller.dart';
import 'package:korun/features/files/data/services/file_system_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('user guide startup preference loads and persists', () async {
    SharedPreferences.setMockInitialValues({});
    final settings = SettingsController();

    expect(settings.isLoaded, isFalse);
    await settings.load();
    expect(settings.isLoaded, isTrue);
    expect(settings.showFirstUseGuide, isTrue);

    await settings.setShowFirstUseGuide(false);
    final preferences = await SharedPreferences.getInstance();
    expect(preferences.getBool('showFirstUseGuide'), isFalse);
  });

  test('previews default to the middle and layout choices persist', () async {
    SharedPreferences.setMockInitialValues({});
    final settings = SettingsController();
    await settings.load();

    expect(settings.previewLayout, PreviewLayout.separate);
    expect(settings.leftPreviewPosition, PreviewPosition.right);
    expect(settings.rightPreviewPosition, PreviewPosition.left);

    await settings.setPreviewLayout(PreviewLayout.shared);
    await settings.setLeftPreviewPosition(PreviewPosition.hidden);
    await settings.setRightPreviewPosition(PreviewPosition.right);

    final reloaded = SettingsController();
    await reloaded.load();
    expect(reloaded.previewLayout, PreviewLayout.shared);
    expect(reloaded.leftPreviewPosition, PreviewPosition.hidden);
    expect(reloaded.rightPreviewPosition, PreviewPosition.right);
  });

  test('pane visibility, view and sort defaults persist', () async {
    SharedPreferences.setMockInitialValues({});
    final settings = SettingsController();
    await settings.load();

    expect(settings.showLeftPane, isTrue);
    expect(settings.showRightPane, isTrue);
    expect(settings.defaultViewMode, ViewMode.list);
    expect(settings.defaultSortBy, SortBy.name);
    expect(settings.defaultSortAscending, isTrue);

    await settings.setShowRightPane(false);
    await settings.setShowLeftPane(false);
    expect(settings.showLeftPane, isTrue);
    await settings.setDefaultViewMode(ViewMode.grid);
    await settings.setDefaultSortBy(SortBy.date);
    await settings.setDefaultSortAscending(false);
    await settings.setAutoUpdate(false);
    expect(settings.useTrash, isTrue);
    await settings.setUseTrash(false);

    final reloaded = SettingsController();
    await reloaded.load();
    expect(reloaded.showLeftPane, isTrue);
    expect(reloaded.showRightPane, isFalse);
    expect(reloaded.defaultViewMode, ViewMode.grid);
    expect(reloaded.defaultSortBy, SortBy.date);
    expect(reloaded.defaultSortAscending, isFalse);
    expect(reloaded.autoUpdate, isFalse);
    expect(reloaded.useTrash, isFalse);
  });

  test('favorites persist', () async {
    SharedPreferences.setMockInitialValues({});
    final settings = SettingsController();
    await settings.load();
    await settings.toggleFavorite('/tmp/documents');
    expect(settings.isFavorite('/tmp/documents'), isTrue);

    final reloaded = SettingsController();
    await reloaded.load();
    expect(reloaded.favoritePaths, ['/tmp/documents']);

    await reloaded.toggleFavorite('/tmp/documents');
    expect(reloaded.isFavorite('/tmp/documents'), isFalse);
  });

  test('legacy preview visibility settings are migrated', () async {
    SharedPreferences.setMockInitialValues({
      'showLeftPreview': false,
      'showRightPreview': true,
    });
    final settings = SettingsController();
    await settings.load();

    expect(settings.previewLayout, PreviewLayout.separate);
    expect(settings.leftPreviewPosition, PreviewPosition.hidden);
    expect(settings.rightPreviewPosition, PreviewPosition.left);
  });
}
