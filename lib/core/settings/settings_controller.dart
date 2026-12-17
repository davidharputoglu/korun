import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/files/data/services/file_system_service.dart';

enum AppThemeMode { light, dark, oledBlack }

/// Two previews (one per pane) or one preview shared by both panes.
enum PreviewLayout { separate, shared }

/// Position of a pane preview relative to its file pane.
enum PreviewPosition { left, right, hidden }

class CustomTheme {
  const CustomTheme({required this.id, required this.name, required this.mode, required this.colorValue});
  final String id;
  final String name;
  final AppThemeMode mode;
  final int colorValue;
  Color get color => Color(colorValue);
  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'mode': mode.index, 'color': colorValue};
  static CustomTheme fromJson(Map<String, dynamic> j) => CustomTheme(
    id: j['id'] as String, name: j['name'] as String,
    mode: AppThemeMode.values[j['mode'] as int],
    colorValue: (j['color'] as num).toInt(),
  );
}

class SettingsController extends ChangeNotifier {
  static const Map<String, Color> presetAccents = {
    'turquoise': Color(0xFF2DD4BF), 'blue': Color(0xFF2196F3),
    'emerald': Color(0xFF50C878), 'purple': Color(0xFF7C4DFF),
    'amber': Color(0xFFFFC107), 'gold': Color(0xFFFFD700),
    'crimson': Color(0xFFEF5350),
  };

  AppThemeMode _mode = AppThemeMode.oledBlack;
  Color _accent = const Color(0xFF2DD4BF);
  String _activeThemeId = 'preset:turquoise';
  List<CustomTheme> _customThemes = [];
  Locale _locale = const Locale('fr');
  bool _showHidden = false;
  PreviewLayout _previewLayout = PreviewLayout.separate;
  PreviewPosition _leftPreviewPosition = PreviewPosition.right;
  PreviewPosition _rightPreviewPosition = PreviewPosition.left;
  bool _showLeftPane = true;
  bool _showRightPane = true;
  ViewMode _defaultViewMode = ViewMode.list;
  SortBy _defaultSortBy = SortBy.name;
  bool _defaultSortAscending = true;
  bool _otkenEnabled = true;
  bool _autoUpdate = true;
  bool _useTrash = true;
  List<String> _favoritePaths = [];
  bool _showFirstUseGuide = true;
  bool _autoRefresh = true;
  double _paneSplitRatio = 0.5;
  List<String> _recentPaths = [];
  Map<String, String> _shortcuts = {...defaultShortcuts};
  List<String> _sessionLeftTabs = [];
  List<String> _sessionRightTabs = [];
  int _sessionLeftTab = 0;
  int _sessionRightTab = 0;
  bool _isLoaded = false;

  static const Map<String, String> defaultShortcuts = {
    'toggle_hidden': 'ctrl+h',
    'switch_pane': 'tab',
    'copy_other': 'f5',
    'move_other': 'f6',
    'rename': 'f2',
    'delete': 'delete',
    'select_all': 'ctrl+a',
    'batch_rename': 'ctrl+m',
    'search': 'ctrl+f',
    'new_tab': 'ctrl+t',
    'close_tab': 'ctrl+w',
    'terminal': 'ctrl+alt+t',
  };

  AppThemeMode get mode => _mode;
  Color get accent => _accent;
  String get activeThemeId => _activeThemeId;
  List<CustomTheme> get customThemes => List.unmodifiable(_customThemes);
  Locale get locale => _locale;
  bool get showHidden => _showHidden;
  PreviewLayout get previewLayout => _previewLayout;
  PreviewPosition get leftPreviewPosition => _leftPreviewPosition;
  PreviewPosition get rightPreviewPosition => _rightPreviewPosition;
  bool get showLeftPane => _showLeftPane;
  bool get showRightPane => _showRightPane;
  ViewMode get defaultViewMode => _defaultViewMode;
  SortBy get defaultSortBy => _defaultSortBy;
  bool get defaultSortAscending => _defaultSortAscending;
  bool get otkenEnabled => _otkenEnabled;
  bool get autoUpdate => _autoUpdate;
  bool get useTrash => _useTrash;
  List<String> get favoritePaths => List.unmodifiable(_favoritePaths);
  bool isFavorite(String path) => _favoritePaths.contains(path);
  bool get showFirstUseGuide => _showFirstUseGuide;
  bool get isLoaded => _isLoaded;
  bool get autoRefresh => _autoRefresh;
  double get paneSplitRatio => _paneSplitRatio;
  List<String> get recentPaths => List.unmodifiable(_recentPaths);
  Map<String, String> get shortcuts => Map.unmodifiable(_shortcuts);
  List<String> get sessionLeftTabs => List.unmodifiable(_sessionLeftTabs);
  List<String> get sessionRightTabs => List.unmodifiable(_sessionRightTabs);
  int get sessionLeftTab => _sessionLeftTab;
  int get sessionRightTab => _sessionRightTab;

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    _mode = AppThemeMode.values[p.getInt('theme.mode') ?? AppThemeMode.oledBlack.index];
    _accent = Color(p.getInt('theme.accent') ?? const Color(0xFF2DD4BF).value);
    _activeThemeId = p.getString('theme.activeId') ?? 'preset:turquoise';
    _customThemes = (p.getStringList('theme.customs') ?? const [])
        .map((s) => CustomTheme.fromJson(jsonDecode(s) as Map<String, dynamic>)).toList();
    _locale = Locale(p.getString('locale') ?? 'fr');
    _showHidden = p.getBool('showHidden') ?? false;
    final showPreviews = p.getBool('showPreviews') ?? true;
    final legacyLeftPreview = p.getBool('showLeftPreview') ?? showPreviews;
    final legacyRightPreview = p.getBool('showRightPreview') ?? showPreviews;
    _previewLayout = PreviewLayout.values.firstWhere(
      (value) => value.name == p.getString('previewLayout'),
      orElse: () => PreviewLayout.separate,
    );
    PreviewPosition parsePreviewPosition(
      String? name,
      PreviewPosition fallback,
    ) =>
        PreviewPosition.values.firstWhere(
          (value) => value.name == name,
          orElse: () => fallback,
        );
    _leftPreviewPosition = parsePreviewPosition(
      p.getString('leftPreviewPosition'),
      legacyLeftPreview ? PreviewPosition.right : PreviewPosition.hidden,
    );
    _rightPreviewPosition = parsePreviewPosition(
      p.getString('rightPreviewPosition'),
      legacyRightPreview ? PreviewPosition.left : PreviewPosition.hidden,
    );
    _showLeftPane = p.getBool('showLeftPane') ?? true;
    _showRightPane = p.getBool('showRightPane') ?? true;
    if (!_showLeftPane && !_showRightPane) _showLeftPane = true;
    _defaultViewMode = ViewMode.values.firstWhere(
      (value) => value.name == p.getString('defaultViewMode'),
      orElse: () => ViewMode.list,
    );
    _defaultSortBy = SortBy.values.firstWhere(
      (value) => value.name == p.getString('defaultSortBy'),
      orElse: () => SortBy.name,
    );
    _defaultSortAscending = p.getBool('defaultSortAscending') ?? true;
    _otkenEnabled = p.getBool('otkenEnabled') ?? true;
    _autoUpdate = p.getBool('autoUpdate') ?? true;
    _useTrash = p.getBool('useTrash') ?? true;
    _favoritePaths = List<String>.from(p.getStringList('favoritePaths') ?? const []);
    _showFirstUseGuide = p.getBool('showFirstUseGuide') ?? true;
    _autoRefresh = p.getBool('autoRefresh') ?? true;
    _paneSplitRatio =
        (p.getDouble('paneSplitRatio') ?? 0.5).clamp(0.15, 0.85).toDouble();
    _recentPaths = List<String>.from(p.getStringList('recentPaths') ?? const []);
    final savedShortcuts = p.getString('shortcuts');
    if (savedShortcuts != null && savedShortcuts.isNotEmpty) {
      try {
        final decoded = jsonDecode(savedShortcuts);
        if (decoded is Map) {
          final merged = {...defaultShortcuts};
          decoded.forEach((key, value) {
            if (key is String && value is String) {
              merged[key] = value;
            }
          });
          _shortcuts = merged;
        }
      } catch (_) {
        _shortcuts = {...defaultShortcuts};
      }
    }
    _sessionLeftTabs = List<String>.from(p.getStringList('session.leftTabs') ?? const []);
    _sessionRightTabs = List<String>.from(p.getStringList('session.rightTabs') ?? const []);
    _sessionLeftTab = p.getInt('session.leftTab') ?? 0;
    _sessionRightTab = p.getInt('session.rightTab') ?? 0;
    _isLoaded = true;
    notifyListeners();
  }

  Future<void> setMode(AppThemeMode m) => _apply(id: _activeThemeId, color: _accent, mode: m);
  Future<void> applyPreset(String key) => _apply(id: 'preset:$key', color: presetAccents[key]!, mode: _mode);

  Future<void> saveCustomTheme(String name, AppThemeMode m, Color color) async {
    final t = CustomTheme(id: 'custom:${DateTime.now().millisecondsSinceEpoch}', name: name, mode: m, colorValue: color.value);
    _customThemes.add(t);
    await _apply(id: t.id, color: color, mode: m);
  }

  Future<void> applyCustomTheme(String id) async {
    final t = _customThemes.firstWhere((t) => t.id == id);
    await _apply(id: id, color: t.color, mode: t.mode);
  }

  Future<void> deleteCustomTheme(String id) async {
    _customThemes.removeWhere((t) => t.id == id);
    if (_activeThemeId == id) await applyPreset('turquoise');
    else { await _persist(); notifyListeners(); }
  }

  Future<void> setLocale(Locale l) async { _locale = l; notifyListeners(); await _persist(); }
  Future<void> toggleHidden() async { _showHidden = !_showHidden; notifyListeners(); await _persist(); }
  Future<void> setPreviewLayout(PreviewLayout value) async {
    _previewLayout = value;
    notifyListeners();
    await _persist();
  }
  Future<void> setLeftPreviewPosition(PreviewPosition value) async {
    _leftPreviewPosition = value;
    notifyListeners();
    await _persist();
  }
  Future<void> setRightPreviewPosition(PreviewPosition value) async {
    _rightPreviewPosition = value;
    notifyListeners();
    await _persist();
  }
  Future<void> setShowLeftPane(bool value) async {
    if (!value && !_showRightPane) return;
    _showLeftPane = value;
    notifyListeners();
    await _persist();
  }
  Future<void> setShowRightPane(bool value) async {
    if (!value && !_showLeftPane) return;
    _showRightPane = value;
    notifyListeners();
    await _persist();
  }
  Future<void> setDefaultViewMode(ViewMode value) async {
    _defaultViewMode = value;
    notifyListeners();
    await _persist();
  }
  Future<void> setDefaultSortBy(SortBy value) async {
    _defaultSortBy = value;
    notifyListeners();
    await _persist();
  }
  Future<void> setDefaultSortAscending(bool value) async {
    _defaultSortAscending = value;
    notifyListeners();
    await _persist();
  }
  Future<void> setOtkenEnabled(bool value) async {
    _otkenEnabled = value;
    notifyListeners();
    await _persist();
  }
  Future<void> setAutoUpdate(bool value) async {
    _autoUpdate = value;
    notifyListeners();
    await _persist();
  }
  Future<void> setUseTrash(bool value) async {
    _useTrash = value;
    notifyListeners();
    await _persist();
  }
  Future<void> addFavorite(String path) async {
    if (_favoritePaths.contains(path)) return;
    _favoritePaths.add(path);
    notifyListeners();
    await _persist();
  }
  Future<void> removeFavorite(String path) async {
    if (!_favoritePaths.remove(path)) return;
    notifyListeners();
    await _persist();
  }
  Future<void> toggleFavorite(String path) async {
    if (_favoritePaths.contains(path)) {
      await removeFavorite(path);
    } else {
      await addFavorite(path);
    }
  }
  Future<void> setShowFirstUseGuide(bool value) async {
    _showFirstUseGuide = value;
    notifyListeners();
    await _persist();
  }
  Future<void> setAutoRefresh(bool value) async {
    _autoRefresh = value;
    notifyListeners();
    await _persist();
  }
  Future<void> setPaneSplitRatio(double value) async {
    _paneSplitRatio = value.clamp(0.15, 0.85).toDouble();
    notifyListeners();
    await _persist();
  }
  Future<void> addRecent(String path) async {
    final clean = path.trim();
    if (clean.isEmpty) return;
    _recentPaths.remove(clean);
    _recentPaths.insert(0, clean);
    if (_recentPaths.length > 20) {
      _recentPaths = _recentPaths.sublist(0, 20);
    }
    notifyListeners();
    await _persist();
  }
  Future<void> clearRecent() async {
    if (_recentPaths.isEmpty) return;
    _recentPaths = [];
    notifyListeners();
    await _persist();
  }
  Future<void> setShortcut(String action, String combo) async {
    final clean = combo.trim().toLowerCase();
    if (clean.isEmpty || action.isEmpty) return;
    _shortcuts.forEach((key, value) {
      if (key != action && value == clean) {
        _shortcuts[key] = '';
      }
    });
    _shortcuts[action] = clean;
    notifyListeners();
    await _persist();
  }
  Future<void> resetShortcuts() async {
    _shortcuts = {...defaultShortcuts};
    notifyListeners();
    await _persist();
  }
  Future<void> saveSession({
    required List<String> leftTabs,
    required List<String> rightTabs,
    required int leftTab,
    required int rightTab,
  }) async {
    _sessionLeftTabs = List<String>.from(leftTabs);
    _sessionRightTabs = List<String>.from(rightTabs);
    _sessionLeftTab = leftTab;
    _sessionRightTab = rightTab;
    await _persist();
  }

  Future<void> _apply({required String id, required Color color, required AppThemeMode mode}) async {
    _activeThemeId = id; _accent = color; _mode = mode;
    notifyListeners(); await _persist();
  }

  Future<void> _persist() async {
    final p = await SharedPreferences.getInstance();
    await p.setInt('theme.mode', _mode.index);
    await p.setInt('theme.accent', _accent.value);
    await p.setString('theme.activeId', _activeThemeId);
    await p.setStringList('theme.customs', _customThemes.map((t) => jsonEncode(t.toJson())).toList());
    await p.setString('locale', _locale.languageCode);
    await p.setBool('showHidden', _showHidden);
    await p.setString('previewLayout', _previewLayout.name);
    await p.setString('leftPreviewPosition', _leftPreviewPosition.name);
    await p.setString('rightPreviewPosition', _rightPreviewPosition.name);
    final showLeft = _previewLayout == PreviewLayout.shared ||
        _leftPreviewPosition != PreviewPosition.hidden;
    final showRight = _previewLayout == PreviewLayout.shared ||
        _rightPreviewPosition != PreviewPosition.hidden;
    await p.setBool('showPreviews', showLeft || showRight);
    await p.setBool('showLeftPreview', showLeft);
    await p.setBool('showRightPreview', showRight);
    await p.setBool('showLeftPane', _showLeftPane);
    await p.setBool('showRightPane', _showRightPane);
    await p.setString('defaultViewMode', _defaultViewMode.name);
    await p.setString('defaultSortBy', _defaultSortBy.name);
    await p.setBool('defaultSortAscending', _defaultSortAscending);
    await p.setBool('otkenEnabled', _otkenEnabled);
    await p.setBool('autoUpdate', _autoUpdate);
    await p.setBool('useTrash', _useTrash);
    await p.setStringList('favoritePaths', _favoritePaths);
    await p.setBool('showFirstUseGuide', _showFirstUseGuide);
    await p.setBool('autoRefresh', _autoRefresh);
    await p.setDouble('paneSplitRatio', _paneSplitRatio);
    await p.setStringList('recentPaths', _recentPaths);
    await p.setString('shortcuts', jsonEncode(_shortcuts));
    await p.setStringList('session.leftTabs', _sessionLeftTabs);
    await p.setStringList('session.rightTabs', _sessionRightTabs);
    await p.setInt('session.leftTab', _sessionLeftTab);
    await p.setInt('session.rightTab', _sessionRightTab);
  }

  ThemeData buildTheme() {
    final brightness =
        _mode == AppThemeMode.light ? Brightness.light : Brightness.dark;
    var scheme = ColorScheme.fromSeed(seedColor: _accent, brightness: brightness);
    if (_mode == AppThemeMode.oledBlack) {
      scheme = scheme.copyWith(
        surface: Colors.black,
        surfaceContainerLowest: Colors.black,
        surfaceContainerLow: const Color(0xFF0B0B0B),
        surfaceContainer: const Color(0xFF121212),
        surfaceContainerHigh: const Color(0xFF181818),
        surfaceContainerHighest: const Color(0xFF222222),
        onSurface: const Color(0xFFE8E8E8),
        onSurfaceVariant: const Color(0xFFB4B4B4),
        outline: const Color(0xFF6B6B6B),
        outlineVariant: const Color(0xFF2E2E2E),
      );
    } else if (_mode == AppThemeMode.light) {
      scheme = scheme.copyWith(
        surface: const Color(0xFFF7F8FA),
        surfaceContainerLowest: const Color(0xFFFFFFFF),
        surfaceContainerLow: const Color(0xFFF1F3F6),
        surfaceContainer: const Color(0xFFEBEEF2),
        surfaceContainerHigh: const Color(0xFFE5E9EE),
        surfaceContainerHighest: const Color(0xFFDDE2E8),
        outlineVariant: const Color(0xFFD5DBE3),
      );
    } else {
      scheme = scheme.copyWith(
        surface: const Color(0xFF121417),
        surfaceContainerLowest: const Color(0xFF0D0F11),
        surfaceContainerLow: const Color(0xFF16191D),
        surfaceContainer: const Color(0xFF1B1F24),
        surfaceContainerHigh: const Color(0xFF22272D),
        surfaceContainerHighest: const Color(0xFF2A3038),
        outlineVariant: const Color(0xFF343B44),
      );
    }
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: scheme.surface,
      canvasColor: scheme.surface,
    );
    return base.copyWith(
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        foregroundColor: scheme.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: scheme.onSurface,
        ),
      ),
      cardTheme: CardThemeData(
        color: scheme.surfaceContainerLow,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: scheme.outlineVariant.withOpacity(0.7)),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: scheme.outlineVariant.withOpacity(0.7),
        thickness: 1,
        space: 1,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: scheme.surfaceContainerHigh,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        titleTextStyle: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w600,
          color: scheme.onSurface,
        ),
        contentTextStyle: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
      ),
      inputDecorationTheme: InputDecorationThemeData(
        isDense: true,
        filled: true,
        fillColor: scheme.surfaceContainerHighest.withOpacity(0.45),
        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        labelStyle: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
        hintStyle: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: scheme.primary, width: 1.5),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: scheme.surfaceContainerHigh,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        textStyle: TextStyle(fontSize: 12.5, color: scheme.onSurface),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: scheme.inverseSurface,
        contentTextStyle: TextStyle(fontSize: 12, color: scheme.onInverseSurface),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      tooltipTheme: TooltipThemeData(
        waitDuration: const Duration(milliseconds: 400),
        decoration: BoxDecoration(
          color: scheme.inverseSurface,
          borderRadius: BorderRadius.circular(6),
        ),
        textStyle: TextStyle(fontSize: 11, color: scheme.onInverseSurface),
      ),
      scrollbarTheme: ScrollbarThemeData(
        thickness: WidgetStateProperty.all(6),
        radius: const Radius.circular(3),
        thumbColor: WidgetStateProperty.all(
          scheme.onSurfaceVariant.withOpacity(0.35),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
        ),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: scheme.onSurfaceVariant,
        textColor: scheme.onSurface,
      ),
    );
  }
}
