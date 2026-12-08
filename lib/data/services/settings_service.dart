import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/models/ojt_settings.dart';

/// Persists customizable OJT profile, calculation toggles, and export settings
/// locally via [SharedPreferences].
class SettingsService {
  static const _settingsKey = 'ojt_tracker_settings_v1';

  Future<OjtSettings> loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_settingsKey);
    if (raw == null || raw.isEmpty) {
      return const OjtSettings();
    }
    try {
      return OjtSettings.fromJson(raw);
    } catch (_) {
      return const OjtSettings();
    }
  }

  Future<void> saveSettings(OjtSettings settings) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_settingsKey, settings.toJson());
  }
}
