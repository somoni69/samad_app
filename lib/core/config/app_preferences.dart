import 'dart:ui';

import 'package:shared_preferences/shared_preferences.dart';

import 'app_config.dart';

/// Persisted native shell theme preference.
enum AppThemePreference {
  system(id: 'system', label: 'Как в системе'),
  light(id: 'light', label: 'Светлая'),
  dark(id: 'dark', label: 'Тёмная');

  const AppThemePreference({required this.id, required this.label});

  final String id;
  final String label;

  /// Maps preference to Flutter brightness override, or null for system mode.
  Brightness? get brightnessOverride => switch (this) {
    AppThemePreference.system => null,
    AppThemePreference.light => Brightness.light,
    AppThemePreference.dark => Brightness.dark,
  };

  static AppThemePreference fromId(String? raw) {
    for (final value in values) {
      if (value.id == raw) {
        return value;
      }
    }
    return AppThemePreference.system;
  }
}

/// Lightweight persisted preferences backed by [SharedPreferences].
class AppPreferences {
  AppPreferences(this._prefs);

  static const String _keyStartSection = 'samad.start_section';
  static const String _keyLastPath = 'samad.last_visited_path';
  static const String _keyThemePreference = 'samad.theme_preference';
  static const String _keyBiometricLock = 'samad.biometric_lock_enabled';
  static const int _maxStoredPathLength = 512;

  final SharedPreferences _prefs;

  /// Initializes preferences from platform storage.
  static Future<AppPreferences> create() async {
    final prefs = await SharedPreferences.getInstance();
    return AppPreferences(prefs);
  }

  /// True when the user explicitly selected a default section in the app menu.
  bool get hasCustomStartSection => _prefs.containsKey(_keyStartSection);

  /// Chosen default section, falling back to [AppSection.crm].
  AppSection get startSection =>
      AppSection.fromId(_prefs.getString(_keyStartSection));

  /// Saves the preferred section loaded on next cold start.
  Future<void> setStartSection(AppSection section) async {
    await _prefs.setString(_keyStartSection, section.id);
  }

  /// Last safe internal path visited by the user, if any.
  String? get lastVisitedPath {
    final raw = _prefs.getString(_keyLastPath);
    if (raw == null || !_isValidRelativePath(raw)) {
      return null;
    }
    return raw;
  }

  /// Stores the last safe relative path (rejects external URLs and oversize strings).
  Future<void> setLastVisitedPath(String path) async {
    if (!_isValidRelativePath(path)) {
      return;
    }
    await _prefs.setString(_keyLastPath, path);
  }

  /// Persisted shell theme preference (`system`, `light`, or `dark`).
  AppThemePreference get themePreference =>
      AppThemePreference.fromId(_prefs.getString(_keyThemePreference));

  /// Saves the shell theme preference.
  Future<void> setThemePreference(AppThemePreference preference) async {
    await _prefs.setString(_keyThemePreference, preference.id);
  }

  /// Whether biometric/device-passcode app lock is enabled (default `false`).
  bool get biometricLockEnabled => _prefs.getBool(_keyBiometricLock) ?? false;

  /// Persists the biometric app lock toggle.
  Future<void> setBiometricLockEnabled(bool enabled) async {
    await _prefs.setBool(_keyBiometricLock, enabled);
  }

  /// Resets stored app preferences.
  Future<void> reset() async {
    await _prefs.remove(_keyStartSection);
    await _prefs.remove(_keyLastPath);
    await _prefs.remove(_keyThemePreference);
    await _prefs.remove(_keyBiometricLock);
  }

  static bool _isValidRelativePath(String path) {
    return path.isNotEmpty &&
        path.length <= _maxStoredPathLength &&
        path.startsWith('/') &&
        !path.startsWith('//') &&
        !path.contains('://');
  }
}
