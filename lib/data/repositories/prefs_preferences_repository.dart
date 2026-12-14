import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/models/user_preferences.dart';
import '../../domain/repositories/preferences_repository.dart';

/// [PreferencesRepository] persisted via [SharedPreferences] JSON storage.
class PrefsPreferencesRepository implements PreferencesRepository {
  PrefsPreferencesRepository({
    Future<SharedPreferences> Function()? prefsProvider,
  }) : _prefsProvider = prefsProvider ?? SharedPreferences.getInstance;

  static const String _prefsKey = 'klean_cors_user_preferences';

  final Future<SharedPreferences> Function() _prefsProvider;

  @override
  Future<UserPreferences> load() async {
    final prefs = await _prefsProvider();
    final raw = prefs.getString(_prefsKey);
    if (raw == null || raw.isEmpty) {
      return UserPreferences();
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return UserPreferences.fromJson(decoded);
      }
      if (decoded is Map) {
        return UserPreferences.fromJson(Map<String, dynamic>.from(decoded));
      }
    } on FormatException {
      // Fall back to defaults if stored payload is malformed.
    }
    return UserPreferences();
  }

  @override
  Future<void> save(UserPreferences preferences) async {
    final prefs = await _prefsProvider();
    await prefs.setString(_prefsKey, jsonEncode(preferences.toJson()));
  }

  @override
  Future<void> reset() async {
    final prefs = await _prefsProvider();
    await prefs.remove(_prefsKey);
  }
}
