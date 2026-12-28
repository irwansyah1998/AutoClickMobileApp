import 'dart:convert';

import 'package:autoclickmobileapp/data/models/click_configuration.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SettingsStorage {
  static const String _configKey = 'autoclick_config';
  static const String _loopModeKey = 'autoclick_loop_mode';
  static const String _themeKey = 'autoclick_theme';

  Future<SharedPreferences> _prefs() => SharedPreferences.getInstance();

  Future<void> saveConfiguration(ClickConfiguration config) async {
    final prefs = await _prefs();
    await prefs.setString(_configKey, jsonEncode(config.toJson()));
    await prefs.setString(_loopModeKey, config.loopMode.name);
  }

  Future<ClickConfiguration?> loadConfiguration() async {
    try {
      final prefs = await _prefs();
      final raw = prefs.getString(_configKey);
      if (raw == null || raw.isEmpty) return null;

      final decoded = jsonDecode(raw);
      if (decoded is! Map) {
        return null;
      }

      return ClickConfiguration.fromJson(Map<String, dynamic>.from(decoded));
    } on FormatException {
      return null;
    } on ArgumentError {
      return null;
    } on TypeError {
      return null;
    }
  }

  Future<void> clearConfiguration() async {
    final prefs = await _prefs();
    await prefs.remove(_configKey);
  }

  Future<void> saveThemeMode(String mode) async {
    final prefs = await _prefs();
    await prefs.setString(_themeKey, mode);
  }

  Future<String> loadThemeMode() async {
    final prefs = await _prefs();
    return prefs.getString(_themeKey) ?? 'system';
  }

  Future<void> saveLoopMode(String mode) async {
    final prefs = await _prefs();
    await prefs.setString(_loopModeKey, mode);
  }

  Future<String> loadLoopMode() async {
    final prefs = await _prefs();
    return prefs.getString(_loopModeKey) ?? 'unlimited';
  }
}
