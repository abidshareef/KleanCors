import '../models/user_preferences.dart';

/// Persistence contract for [UserPreferences].
abstract interface class PreferencesRepository {
  /// Loads persisted preferences or returns default [UserPreferences].
  Future<UserPreferences> load();

  /// Persists [preferences].
  Future<void> save(UserPreferences preferences);

  /// Clears stored preferences back to defaults.
  Future<void> reset();
}
