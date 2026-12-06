import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ThemeProvider extends ChangeNotifier {
  /// Playora green (design default accent).
  static const Color defaultAccent = Color(0xFF16A34A);

  ThemeMode _themeMode = ThemeMode.system;
  Color _accentColor = defaultAccent;

  ThemeMode get themeMode => _themeMode;
  Color get accentColor => _accentColor;

  ThemeProvider() {
    _loadPrefs();
  }

  Future<void> _loadPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    final mode = prefs.getString('theme_mode') ?? 'system';
    _themeMode = mode == 'light'
        ? ThemeMode.light
        : mode == 'dark'
        ? ThemeMode.dark
        : ThemeMode.system;
    final colorValue = prefs.getInt('accent_color') ?? defaultAccent.toARGB32();
    _accentColor = Color(colorValue);
    notifyListeners();
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    _themeMode = mode;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('theme_mode', mode.name);
    notifyListeners();
  }

  Future<void> setAccentColor(Color color) async {
    _accentColor = color;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('accent_color', color.toARGB32());
    notifyListeners();
  }

  bool get isDark => _themeMode == ThemeMode.dark;
}
