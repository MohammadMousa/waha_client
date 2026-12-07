import 'package:flutter/material.dart';

import '../services/local_prefs.dart';

/// Light, dark or follow-the-device. Light until the customer chooses.
class ThemeService extends ChangeNotifier {
  ThemeMode _mode = ThemeMode.light;
  ThemeMode get mode => _mode;

  void load() {
    _mode = ThemeMode.values
            .where((m) => m.name == LocalPrefs.themeMode)
            .firstOrNull ??
        ThemeMode.light;
  }

  void setMode(ThemeMode mode) {
    if (_mode == mode) return;
    _mode = mode;
    LocalPrefs.setThemeMode(mode.name);
    notifyListeners();
  }
}

final themeService = ThemeService();
