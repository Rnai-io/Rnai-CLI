// lib/services/app_prefs.dart
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// ค่าตั้งค่าหน้าจอ (ธีมสี & ขนาดตัวอักษร) ให้ตรงกับ WebApp
/// ค่าเริ่มต้น: โหมดสว่าง (Light) และขนาดตัวอักษรปกติ (1.0)
class AppPrefs extends ChangeNotifier {
  static const _keyTheme = 'stou_theme_mode';
  static const _keyScale = 'stou_font_scale';

  ThemeMode _themeMode = ThemeMode.light;
  double _fontScale = 1.0;

  ThemeMode get themeMode => _themeMode;
  double get fontScale => _fontScale;

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    final t = prefs.getString(_keyTheme) ?? 'light';
    _themeMode = switch (t) {
      'dark' => ThemeMode.dark,
      'system' => ThemeMode.system,
      _ => ThemeMode.light,
    };
    _fontScale = (prefs.getDouble(_keyScale) ?? 1.0).clamp(0.88, 1.25);
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    if (_themeMode == mode) return;
    _themeMode = mode;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    final val = switch (mode) {
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
      ThemeMode.light => 'light',
    };
    await prefs.setString(_keyTheme, val);
  }

  Future<void> setFontScale(double scale) async {
    final clamped = scale.clamp(0.88, 1.25);
    if ((_fontScale - clamped).abs() < 0.005) return;
    _fontScale = clamped;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_keyScale, clamped);
  }
}
