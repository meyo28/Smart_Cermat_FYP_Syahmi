import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'app_theme.dart';

/// Holds the look and accent colour the user picked, saves it on the phone, and
/// applies it to [AppColors]. The app listens to it and rebuilds when it changes.
class ThemeController extends ChangeNotifier {
  ThemeController._();
  static final ThemeController instance = ThemeController._();

  static const _themeKey = 'appearance_theme';
  static const _accentKey = 'appearance_accent';

  /// Midnight is the default: dark, but softer than Neon Dark.
  ThemeId _theme = ThemeId.midnight;
  AccentId _accent = AccentId.teal;

  ThemeId get theme => _theme;
  AccentId get accent => _accent;

  AppPalette get palette => AppPalette.of(_theme, _accent);

  /// Reads the saved choice. Call once before `runApp` so the first frame
  /// already has the right colours.
  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _theme = _byName(ThemeId.values, prefs.getString(_themeKey), _theme);
      _accent = _byName(AccentId.values, prefs.getString(_accentKey), _accent);
    } catch (e) {
      debugPrint('Could not read the saved appearance: $e');
    }
    AppColors.use(palette);
  }

  /// Switches the look and/or accent, applies it, and saves it.
  Future<void> select({ThemeId? theme, AccentId? accent}) async {
    final newTheme = theme ?? _theme;
    final newAccent = accent ?? _accent;
    if (newTheme == _theme && newAccent == _accent) return;
    _theme = newTheme;
    _accent = newAccent;
    AppColors.use(palette);
    notifyListeners();
    rebuildEverything();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_themeKey, _theme.name);
      await prefs.setString(_accentKey, _accent.name);
    } catch (e) {
      debugPrint('Could not save the appearance: $e');
    }
  }

  static T _byName<T extends Enum>(List<T> values, String? name, T fallback) {
    for (final v in values) {
      if (v.name == name) return v;
    }
    return fallback;
  }

  /// Most widgets read [AppColors] while they build and do not otherwise know
  /// the colours changed, so after a switch every widget is rebuilt once. This
  /// keeps the user on the same screen with all their state.
  static void rebuildEverything() {
    void mark(Element element) {
      element.markNeedsBuild();
      element.visitChildren(mark);
    }

    // Without a running app (plain unit tests) there is nothing to rebuild.
    try {
      WidgetsBinding.instance.rootElement?.visitChildren(mark);
    } catch (_) {}
  }
}
