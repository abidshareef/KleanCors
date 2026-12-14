import 'package:shared_preferences/shared_preferences.dart';

/// Compile-time configuration values injected via `--dart-define`.
class AppConfig {
  const AppConfig._();

  /// Default Gemini model used when no override is configured.
  static const String defaultGeminiModel = 'gemini-2.5-flash';

  /// Compile-time Gemini API key (`--dart-define=GEMINI_API_KEY=...`).
  static const String geminiApiKey = String.fromEnvironment('GEMINI_API_KEY');

  static const String _rawGeminiModel = String.fromEnvironment(
    'GEMINI_MODEL',
    defaultValue: defaultGeminiModel,
  );

  /// Effective compile-time Gemini model with fallback to [defaultGeminiModel].
  static String get geminiModel {
    final trimmed = _rawGeminiModel.trim();
    return trimmed.isEmpty ? defaultGeminiModel : trimmed;
  }

  /// Whether a non-empty compile-time API key was provided.
  static bool get hasCompileTimeApiKey => geminiApiKey.trim().isNotEmpty;
}

/// Resolved runtime Gemini configuration combining user overrides and
/// compile-time `--dart-define` defaults.
class ApiConfig {
  const ApiConfig({
    required this.apiKey,
    required this.model,
    this.isUserOverrideKey = false,
    this.isUserOverrideModel = false,
  });

  final String apiKey;
  final String model;
  final bool isUserOverrideKey;
  final bool isUserOverrideModel;

  /// Whether a usable non-empty API key is currently available.
  bool get isConfigured => apiKey.trim().isNotEmpty;

  /// Masked representation safe for UI display.
  String get maskedApiKey {
    final trimmed = apiKey.trim();
    if (trimmed.isEmpty) return '';
    if (trimmed.length <= 4) return '••••';
    return '••••${trimmed.substring(trimmed.length - 4)}';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is ApiConfig &&
        other.apiKey == apiKey &&
        other.model == model &&
        other.isUserOverrideKey == isUserOverrideKey &&
        other.isUserOverrideModel == isUserOverrideModel;
  }

  @override
  int get hashCode =>
      Object.hash(apiKey, model, isUserOverrideKey, isUserOverrideModel);
}

/// Persists optional user-supplied Gemini API key and model overrides in
/// [SharedPreferences] without hardcoding secrets.
class ApiConfigStore {
  ApiConfigStore({Future<SharedPreferences> Function()? prefsProvider})
      : _prefsProvider = prefsProvider ?? SharedPreferences.getInstance;

  static const String _apiKeyPrefKey = 'klean_cors_gemini_api_key';
  static const String _modelPrefKey = 'klean_cors_gemini_model';

  final Future<SharedPreferences> Function() _prefsProvider;

  /// Loads the effective [ApiConfig], preferring runtime user overrides over
  /// compile-time `--dart-define` values.
  Future<ApiConfig> load() async {
    final prefs = await _prefsProvider();
    final storedKey = prefs.getString(_apiKeyPrefKey)?.trim() ?? '';
    final storedModel = prefs.getString(_modelPrefKey)?.trim() ?? '';

    final hasUserKey = storedKey.isNotEmpty;
    final hasUserModel = storedModel.isNotEmpty;

    return ApiConfig(
      apiKey: hasUserKey ? storedKey : AppConfig.geminiApiKey.trim(),
      model: hasUserModel ? storedModel : AppConfig.geminiModel,
      isUserOverrideKey: hasUserKey,
      isUserOverrideModel: hasUserModel,
    );
  }

  /// Returns the effective API key (runtime override or compile-time fallback).
  Future<String> getApiKey() async => (await load()).apiKey;

  /// Returns the effective Gemini model (runtime override or default).
  Future<String> getModel() async => (await load()).model;

  /// Updates the user-provided API key. Passing `null` or whitespace clears it.
  Future<void> setApiKey(String? apiKey) async {
    final prefs = await _prefsProvider();
    final trimmed = apiKey?.trim() ?? '';
    if (trimmed.isEmpty) {
      await prefs.remove(_apiKeyPrefKey);
    } else {
      await prefs.setString(_apiKeyPrefKey, trimmed);
    }
  }

  /// Updates the user-provided model name. Passing `null` or whitespace clears it.
  Future<void> setModel(String? model) async {
    final prefs = await _prefsProvider();
    final trimmed = model?.trim() ?? '';
    if (trimmed.isEmpty) {
      await prefs.remove(_modelPrefKey);
    } else {
      await prefs.setString(_modelPrefKey, trimmed);
    }
  }

  /// Saves both API key and model overrides in one call.
  Future<void> save({String? apiKey, String? model}) async {
    await setApiKey(apiKey);
    await setModel(model);
  }

  /// Clears all runtime overrides so compile-time defaults apply again.
  Future<void> clear() async {
    final prefs = await _prefsProvider();
    await prefs.remove(_apiKeyPrefKey);
    await prefs.remove(_modelPrefKey);
  }
}
