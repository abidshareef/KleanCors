import '_codec.dart';
import 'task_item.dart';

/// User-selected application color theme mode.
enum AppThemePreference { system, light, dark }

/// Immutable user profile, planning window, and notification preferences.
class UserPreferences {
  UserPreferences({
    this.displayName = 'Alex',
    this.themePreference = AppThemePreference.system,
    this.workingStartMinutes = 540,
    this.workingEndMinutes = 1080,
    this.breakMinutes = 15,
    this.focusSessionMinutes = 25,
    this.remindersEnabled = true,
    this.defaultReminderMinutesBefore = 60,
    List<TaskCategory> preferredCategories = const [],
  }) : preferredCategories = List<TaskCategory>.unmodifiable(preferredCategories);

  final String displayName;
  final AppThemePreference themePreference;
  final int workingStartMinutes;
  final int workingEndMinutes;
  final int breakMinutes;
  final int focusSessionMinutes;
  final bool remindersEnabled;
  final int defaultReminderMinutesBefore;
  final List<TaskCategory> preferredCategories;

  /// Returns a copy with specified fields replaced.
  UserPreferences copyWith({
    String? displayName,
    AppThemePreference? themePreference,
    int? workingStartMinutes,
    int? workingEndMinutes,
    int? breakMinutes,
    int? focusSessionMinutes,
    bool? remindersEnabled,
    int? defaultReminderMinutesBefore,
    List<TaskCategory>? preferredCategories,
  }) {
    return UserPreferences(
      displayName: displayName ?? this.displayName,
      themePreference: themePreference ?? this.themePreference,
      workingStartMinutes: workingStartMinutes ?? this.workingStartMinutes,
      workingEndMinutes: workingEndMinutes ?? this.workingEndMinutes,
      breakMinutes: breakMinutes ?? this.breakMinutes,
      focusSessionMinutes: focusSessionMinutes ?? this.focusSessionMinutes,
      remindersEnabled: remindersEnabled ?? this.remindersEnabled,
      defaultReminderMinutesBefore:
          defaultReminderMinutesBefore ?? this.defaultReminderMinutesBefore,
      preferredCategories: preferredCategories ?? this.preferredCategories,
    );
  }

  /// Serializes preferences to a JSON-compatible map.
  Map<String, dynamic> toJson() {
    return {
      'displayName': displayName,
      'themePreference': themePreference.name,
      'workingStartMinutes': workingStartMinutes,
      'workingEndMinutes': workingEndMinutes,
      'breakMinutes': breakMinutes,
      'focusSessionMinutes': focusSessionMinutes,
      'remindersEnabled': remindersEnabled,
      'defaultReminderMinutesBefore': defaultReminderMinutesBefore,
      'preferredCategories': preferredCategories.map((c) => c.name).toList(),
    };
  }

  /// Hydrates [UserPreferences] from a JSON map, applying defaults for missing
  /// or unknown fields.
  factory UserPreferences.fromJson(Map<String, dynamic> json) {
    final rawCategories = json['preferredCategories'];
    final categories = <TaskCategory>[];
    if (rawCategories is List) {
      for (final item in rawCategories) {
        final decoded = decodeEnum(
          TaskCategory.values,
          item,
          TaskCategory.other,
        );
        if (!categories.contains(decoded)) {
          categories.add(decoded);
        }
      }
    }

    final rawName = (json['displayName'] as String?)?.trim();
    return UserPreferences(
      displayName: (rawName == null || rawName.isEmpty) ? 'Alex' : rawName,
      themePreference: decodeEnum(
        AppThemePreference.values,
        json['themePreference'],
        AppThemePreference.system,
      ),
      workingStartMinutes:
          (json['workingStartMinutes'] as num?)?.toInt() ?? 540,
      workingEndMinutes: (json['workingEndMinutes'] as num?)?.toInt() ?? 1080,
      breakMinutes: (json['breakMinutes'] as num?)?.toInt() ?? 15,
      focusSessionMinutes:
          (json['focusSessionMinutes'] as num?)?.toInt() ?? 25,
      remindersEnabled: decodeBool(json['remindersEnabled'], fallback: true),
      defaultReminderMinutesBefore:
          (json['defaultReminderMinutesBefore'] as num?)?.toInt() ?? 60,
      preferredCategories: categories,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is UserPreferences &&
        other.displayName == displayName &&
        other.themePreference == themePreference &&
        other.workingStartMinutes == workingStartMinutes &&
        other.workingEndMinutes == workingEndMinutes &&
        other.breakMinutes == breakMinutes &&
        other.focusSessionMinutes == focusSessionMinutes &&
        other.remindersEnabled == remindersEnabled &&
        other.defaultReminderMinutesBefore == defaultReminderMinutesBefore &&
        listEquals(other.preferredCategories, preferredCategories);
  }

  @override
  int get hashCode => Object.hash(
        displayName,
        themePreference,
        workingStartMinutes,
        workingEndMinutes,
        breakMinutes,
        focusSessionMinutes,
        remindersEnabled,
        defaultReminderMinutesBefore,
        Object.hashAll(preferredCategories),
      );

  @override
  String toString() =>
      'UserPreferences(displayName: $displayName, theme: ${themePreference.name})';
}
