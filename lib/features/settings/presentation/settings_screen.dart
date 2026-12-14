import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/klean_formatters.dart';
import '../../../app/providers.dart';
import '../../../core/config/app_config.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/klean_badge.dart';
import '../../../core/widgets/klean_button.dart';
import '../../../core/widgets/klean_card.dart';
import '../../../core/widgets/klean_section_header.dart';
import '../../../core/widgets/klean_status_banner.dart';
import '../../../core/widgets/klean_text_field.dart';
import '../../../domain/models/task_item.dart';
import '../../../domain/models/user_preferences.dart';

/// User preferences, Gemini API configuration, notification permissions,
/// and local data management screen.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  final _profileFormKey = GlobalKey<FormState>();
  final _apiFormKey = GlobalKey<FormState>();

  late final TextEditingController _nameController;
  late final TextEditingController _breakController;
  late final TextEditingController _focusController;
  late final TextEditingController _apiKeyController;
  late final TextEditingController _modelController;

  bool _hydratedPrefs = false;
  bool _hydratedApi = false;
  bool _obscureApiKey = true;
  bool _savingProfile = false;
  bool _testingApi = false;
  bool _requestingPerm = false;

  String? _statusMessage;
  KleanBannerSeverity _statusSeverity = KleanBannerSeverity.info;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController();
    _breakController = TextEditingController();
    _focusController = TextEditingController();
    _apiKeyController = TextEditingController();
    _modelController = TextEditingController();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _breakController.dispose();
    _focusController.dispose();
    _apiKeyController.dispose();
    _modelController.dispose();
    super.dispose();
  }

  void _syncPrefsControllers(UserPreferences prefs) {
    if (_hydratedPrefs) return;
    _hydratedPrefs = true;
    _nameController.text = prefs.displayName;
    _breakController.text = prefs.breakMinutes.toString();
    _focusController.text = prefs.focusSessionMinutes.toString();
  }

  void _syncApiControllers(ApiConfig config) {
    if (_hydratedApi) return;
    _hydratedApi = true;
    _modelController.text = config.model;
  }

  Future<void> _saveProfileAndSchedule(UserPreferences current) async {
    if (!(_profileFormKey.currentState?.validate() ?? false)) return;

    setState(() {
      _savingProfile = true;
      _statusMessage = null;
    });
    try {
      final breakMins =
          (int.tryParse(_breakController.text.trim()) ?? current.breakMinutes)
              .clamp(0, 60);
      final focusMins = (int.tryParse(_focusController.text.trim()) ??
              current.focusSessionMinutes)
          .clamp(15, 120);

      final updated = current.copyWith(
        displayName: _nameController.text.trim(),
        breakMinutes: breakMins,
        focusSessionMinutes: focusMins,
      );
      await ref.read(preferencesProvider.notifier).updatePreferences(updated);
      if (!mounted) return;
      setState(() {
        _statusMessage = 'Profile and schedule preferences saved.';
        _statusSeverity = KleanBannerSeverity.success;
      });
    } finally {
      if (mounted) setState(() => _savingProfile = false);
    }
  }

  Future<void> _pickWorkingTime(
    UserPreferences current, {
    required bool isStart,
  }) async {
    final totalMinutes =
        isStart ? current.workingStartMinutes : current.workingEndMinutes;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: (totalMinutes ~/ 60).clamp(0, 23),
        minute: totalMinutes % 60,
      ),
    );
    if (picked == null || !mounted) return;

    final pickedMinutes = picked.hour * 60 + picked.minute;
    final nextStart = isStart ? pickedMinutes : current.workingStartMinutes;
    final nextEnd = isStart ? current.workingEndMinutes : pickedMinutes;

    if (nextEnd <= nextStart) {
      setState(() {
        _statusMessage = 'Working end time must be after working start time.';
        _statusSeverity = KleanBannerSeverity.warning;
      });
      return;
    }

    await ref.read(preferencesProvider.notifier).updatePreferences(
          current.copyWith(
            workingStartMinutes: nextStart,
            workingEndMinutes: nextEnd,
          ),
        );
  }

  Future<void> _requestNotificationPermission() async {
    setState(() => _requestingPerm = true);
    try {
      final granted =
          await ref.read(notificationServiceProvider).requestPermissions();
      if (!mounted) return;
      setState(() {
        _statusMessage = granted
            ? 'Notification permission granted.'
            : 'Notification permission was not granted or is unavailable on this platform.';
        _statusSeverity =
            granted ? KleanBannerSeverity.success : KleanBannerSeverity.warning;
      });
    } finally {
      if (mounted) setState(() => _requestingPerm = false);
    }
  }

  Future<void> _saveAndTestApi(ApiConfig current) async {
    if (!(_apiFormKey.currentState?.validate() ?? false)) return;

    setState(() {
      _testingApi = true;
      _statusMessage = null;
    });

    try {
      final enteredKey = _apiKeyController.text.trim();
      final effectiveKey = enteredKey.isNotEmpty ? enteredKey : current.apiKey;
      final model = _modelController.text.trim().isEmpty
          ? AppConfig.defaultGeminiModel
          : _modelController.text.trim();

      await ref.read(apiConfigProvider.notifier).save(
            apiKey: enteredKey.isNotEmpty ? enteredKey : null,
            model: model,
          );

      if (enteredKey.isNotEmpty) {
        _apiKeyController.clear();
      }

      if (effectiveKey.trim().isEmpty) {
        if (!mounted) return;
        setState(() {
          _statusMessage =
              'Saved model "$model". Enter an API key to test Gemini connection.';
          _statusSeverity = KleanBannerSeverity.info;
        });
        return;
      }

      final testConfig = ApiConfig(apiKey: effectiveKey, model: model);
      final ok =
          await ref.read(geminiClientProvider).testConnection(testConfig);
      if (!mounted) return;
      setState(() {
        _statusMessage = ok
            ? 'Gemini connection succeeded with model "$model".'
            : 'Saved settings, but Gemini connection failed. Check your API key, model name, or network.';
        _statusSeverity =
            ok ? KleanBannerSeverity.success : KleanBannerSeverity.error;
      });
    } finally {
      if (mounted) setState(() => _testingApi = false);
    }
  }

  Future<void> _clearApiKey() async {
    await ref.read(apiConfigProvider.notifier).clear();
    _apiKeyController.clear();
    final fresh = ref.read(apiConfigProvider).value;
    if (fresh != null) {
      _modelController.text = fresh.model;
    }
    if (!mounted) return;
    setState(() {
      _statusMessage =
          'Cleared custom Gemini API key. Offline deterministic mode remains ready.';
      _statusSeverity = KleanBannerSeverity.info;
    });
  }

  Future<void> _confirmAction({
    required String title,
    required String message,
    required String confirmLabel,
    required Future<void> Function() action,
  }) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(
              confirmLabel,
              style: TextStyle(color: ctx.colors.danger),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await action();
    if (!mounted) return;
    setState(() {
      _statusMessage = '$title completed.';
      _statusSeverity = KleanBannerSeverity.success;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final prefsAsync = ref.watch(preferencesProvider);
    final apiAsync = ref.watch(apiConfigProvider);

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        title: const Text('Settings'),
      ),
      body: prefsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Padding(
          padding: const EdgeInsets.all(KleanSpacing.lg),
          child: Center(
            child: KleanStatusBanner(
              severity: KleanBannerSeverity.error,
              title: 'Could not load settings',
              message: KleanFormatters.friendlyError(error),
              actionLabel: 'Retry',
              onAction: () => ref.invalidate(preferencesProvider),
            ),
          ),
        ),
        data: (prefs) {
          _syncPrefsControllers(prefs);
          final apiConfig = apiAsync.value ??
              const ApiConfig(
                apiKey: AppConfig.geminiApiKey,
                model: AppConfig.defaultGeminiModel,
              );
          _syncApiControllers(apiConfig);

          return ListView(
            padding: const EdgeInsets.all(KleanSpacing.lg),
            children: <Widget>[
              if (_statusMessage != null) ...<Widget>[
                KleanStatusBanner(
                  severity: _statusSeverity,
                  message: _statusMessage!,
                  onDismiss: () => setState(() => _statusMessage = null),
                ),
                const SizedBox(height: KleanSpacing.lg),
              ],

              // Profile & Appearance
              const KleanSectionHeader(
                title: 'Profile & Appearance',
                subtitle: 'Personalize greeting and editorial theme',
              ),
              const SizedBox(height: KleanSpacing.md),
              Form(
                key: _profileFormKey,
                child: KleanCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      KleanTextField(
                        controller: _nameController,
                        label: 'Display Name',
                        hint: 'Alex',
                        validator: (v) {
                          if (v == null || v.trim().isEmpty) {
                            return 'Display name cannot be empty.';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: KleanSpacing.lg),
                      Text('Theme Mode', style: context.text.labelLarge),
                      const SizedBox(height: KleanSpacing.sm),
                      SegmentedButton<AppThemePreference>(
                        segments: const <ButtonSegment<AppThemePreference>>[
                          ButtonSegment(
                            value: AppThemePreference.system,
                            label: Text('System'),
                            icon: Icon(Icons.brightness_auto_outlined, size: 16),
                          ),
                          ButtonSegment(
                            value: AppThemePreference.light,
                            label: Text('Light'),
                            icon: Icon(Icons.light_mode_outlined, size: 16),
                          ),
                          ButtonSegment(
                            value: AppThemePreference.dark,
                            label: Text('Dark'),
                            icon: Icon(Icons.dark_mode_outlined, size: 16),
                          ),
                        ],
                        selected: <AppThemePreference>{prefs.themePreference},
                        onSelectionChanged: (sel) {
                          ref
                              .read(preferencesProvider.notifier)
                              .updatePreferences(
                                prefs.copyWith(themePreference: sel.first),
                              );
                        },
                      ),
                      const SizedBox(height: KleanSpacing.lg),
                      Text('Working Hours', style: context.text.labelLarge),
                      const SizedBox(height: KleanSpacing.sm),
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: _TimePickerTile(
                              label: 'Start',
                              value: KleanFormatters.formatMinutesOfDay(
                                prefs.workingStartMinutes,
                              ),
                              onTap: () =>
                                  _pickWorkingTime(prefs, isStart: true),
                            ),
                          ),
                          const SizedBox(width: KleanSpacing.sm),
                          Expanded(
                            child: _TimePickerTile(
                              label: 'End',
                              value: KleanFormatters.formatMinutesOfDay(
                                prefs.workingEndMinutes,
                              ),
                              onTap: () =>
                                  _pickWorkingTime(prefs, isStart: false),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: KleanSpacing.lg),
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: KleanTextField(
                              controller: _breakController,
                              label: 'Break (min)',
                              keyboardType: TextInputType.number,
                              inputFormatters: <TextInputFormatter>[
                                FilteringTextInputFormatter.digitsOnly,
                              ],
                              validator: (v) {
                                final n = int.tryParse(v?.trim() ?? '');
                                if (n == null || n < 0 || n > 60) {
                                  return '0–60 min';
                                }
                                return null;
                              },
                            ),
                          ),
                          const SizedBox(width: KleanSpacing.sm),
                          Expanded(
                            child: KleanTextField(
                              controller: _focusController,
                              label: 'Focus Session (min)',
                              keyboardType: TextInputType.number,
                              inputFormatters: <TextInputFormatter>[
                                FilteringTextInputFormatter.digitsOnly,
                              ],
                              validator: (v) {
                                final n = int.tryParse(v?.trim() ?? '');
                                if (n == null || n < 15 || n > 120) {
                                  return '15–120 min';
                                }
                                return null;
                              },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: KleanSpacing.lg),
                      Text(
                        'Priority Focus Categories',
                        style: context.text.labelLarge,
                      ),
                      const SizedBox(height: KleanSpacing.xs),
                      Text(
                        'Selected categories receive an alignment boost in Smart Planner.',
                        style: context.text.bodyMedium,
                      ),
                      const SizedBox(height: KleanSpacing.sm),
                      Wrap(
                        spacing: KleanSpacing.sm,
                        runSpacing: KleanSpacing.sm,
                        children: <Widget>[
                          for (final category in TaskCategory.values)
                            FilterChip(
                              avatar: Icon(
                                KleanFormatters.categoryIcon(category),
                                size: 16,
                              ),
                              label: Text(
                                KleanFormatters.categoryLabel(category),
                              ),
                              selected:
                                  prefs.preferredCategories.contains(category),
                              onSelected: (selected) {
                                final next = List<TaskCategory>.from(
                                  prefs.preferredCategories,
                                );
                                if (selected && !next.contains(category)) {
                                  next.add(category);
                                } else if (!selected) {
                                  next.remove(category);
                                }
                                ref
                                    .read(preferencesProvider.notifier)
                                    .updatePreferences(
                                      prefs.copyWith(preferredCategories: next),
                                    );
                              },
                            ),
                        ],
                      ),
                      const SizedBox(height: KleanSpacing.lg),
                      KleanPrimaryButton(
                        label: 'Save Preferences',
                        icon: Icons.check_rounded,
                        isLoading: _savingProfile,
                        expand: true,
                        onPressed: () => _saveProfileAndSchedule(prefs),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: KleanSpacing.xl),

              // Reminders & Notifications
              const KleanSectionHeader(
                title: 'Notifications',
                subtitle: 'Deadline reminders scheduled locally on device',
              ),
              const SizedBox(height: KleanSpacing.md),
              KleanCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        'Enable deadline reminders',
                        style: context.text.titleSmall,
                      ),
                      subtitle: Text(
                        'Schedule local alerts before task deadlines',
                        style: context.text.bodyMedium,
                      ),
                      value: prefs.remindersEnabled,
                      onChanged: (enabled) {
                        ref
                            .read(preferencesProvider.notifier)
                            .updatePreferences(
                              prefs.copyWith(remindersEnabled: enabled),
                            );
                      },
                    ),
                    const SizedBox(height: KleanSpacing.sm),
                    DropdownButtonFormField<int>(
                      initialValue: const [0, 15, 30, 60, 120, 1440].contains(
                        prefs.defaultReminderMinutesBefore,
                      )
                          ? prefs.defaultReminderMinutesBefore
                          : 60,
                      decoration: const InputDecoration(
                        labelText: 'Default Reminder Lead Time',
                      ),
                      items: const <DropdownMenuItem<int>>[
                        DropdownMenuItem(value: 0, child: Text('At deadline')),
                        DropdownMenuItem(
                            value: 15, child: Text('15 minutes before')),
                        DropdownMenuItem(
                            value: 30, child: Text('30 minutes before')),
                        DropdownMenuItem(
                            value: 60, child: Text('1 hour before')),
                        DropdownMenuItem(
                            value: 120, child: Text('2 hours before')),
                        DropdownMenuItem(
                            value: 1440, child: Text('1 day before')),
                      ],
                      onChanged: (val) {
                        if (val == null) return;
                        ref
                            .read(preferencesProvider.notifier)
                            .updatePreferences(
                              prefs.copyWith(
                                defaultReminderMinutesBefore: val,
                              ),
                            );
                      },
                    ),
                    const SizedBox(height: KleanSpacing.md),
                    KleanSecondaryButton(
                      label: 'Request Notification Permission',
                      icon: Icons.notifications_active_outlined,
                      isLoading: _requestingPerm,
                      expand: true,
                      onPressed: _requestNotificationPermission,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: KleanSpacing.xl),

              // Gemini AI Configuration
              const KleanSectionHeader(
                title: 'Gemini AI Configuration',
                subtitle: 'Optional cloud extraction & grounded assistant',
              ),
              const SizedBox(height: KleanSpacing.md),
              Form(
                key: _apiFormKey,
                child: KleanCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Text('Key Status', style: context.text.labelLarge),
                          const Spacer(),
                          KleanBadge.status(
                            label: apiConfig.isConfigured
                                ? 'Configured (${apiConfig.maskedApiKey})'
                                : 'Offline fallback mode',
                            tone: apiConfig.isConfigured
                                ? KleanBadgeTone.sage
                                : KleanBadgeTone.neutral,
                            compact: true,
                          ),
                        ],
                      ),
                      const SizedBox(height: KleanSpacing.md),
                      KleanTextField(
                        controller: _apiKeyController,
                        label: 'Gemini API Key',
                        hint: apiConfig.isConfigured
                            ? 'Enter new key to replace current key'
                            : 'Paste AIza… key from Google AI Studio',
                        obscureText: _obscureApiKey,
                        textCapitalization: TextCapitalization.none,
                        suffixIcon: IconButton(
                          onPressed: () {
                            setState(() => _obscureApiKey = !_obscureApiKey);
                          },
                          tooltip:
                              _obscureApiKey ? 'Show API key' : 'Hide API key',
                          icon: Icon(
                            _obscureApiKey
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                        ),
                      ),
                      const SizedBox(height: KleanSpacing.md),
                      KleanTextField(
                        controller: _modelController,
                        label: 'Model Name',
                        hint: AppConfig.defaultGeminiModel,
                        textCapitalization: TextCapitalization.none,
                        validator: (v) {
                          final trimmed = v?.trim() ?? '';
                          if (trimmed.isEmpty) {
                            return 'Model name cannot be empty.';
                          }
                          if (!RegExp(r'^[a-zA-Z0-9._-]+$').hasMatch(trimmed)) {
                            return 'Use only letters, numbers, dots, underscores, or hyphens.';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: KleanSpacing.lg),
                      Row(
                        children: <Widget>[
                          Expanded(
                            flex: 2,
                            child: KleanPrimaryButton(
                              label: 'Save & Test Connection',
                              icon: Icons.wifi_tethering_rounded,
                              isLoading: _testingApi,
                              onPressed: () => _saveAndTestApi(apiConfig),
                            ),
                          ),
                          if (apiConfig.isUserOverrideKey) ...<Widget>[
                            const SizedBox(width: KleanSpacing.sm),
                            Expanded(
                              child: KleanSecondaryButton(
                                label: 'Clear Key',
                                onPressed: _testingApi ? null : _clearApiKey,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: KleanSpacing.xl),

              // Data Management
              const KleanSectionHeader(
                title: 'Data Management',
                subtitle: 'Local storage cleanup options',
              ),
              const SizedBox(height: KleanSpacing.md),
              KleanCard(
                child: Column(
                  children: <Widget>[
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.history_toggle_off_rounded),
                      title: const Text('Clear Capture History'),
                      subtitle: const Text('Removes raw text and OCR logs'),
                      onTap: () => _confirmAction(
                        title: 'Clear Capture History',
                        message:
                            'Delete all saved capture records? Existing tasks will remain.',
                        confirmLabel: 'Clear Captures',
                        action: () =>
                            ref.read(capturesProvider.notifier).clearAll(),
                      ),
                    ),
                    Divider(color: colors.border),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.done_all_rounded),
                      title: const Text('Clear Completed Tasks'),
                      subtitle: const Text('Removes tasks already marked done'),
                      onTap: () => _confirmAction(
                        title: 'Clear Completed Tasks',
                        message:
                            'Permanently delete all completed tasks from local storage?',
                        confirmLabel: 'Clear Completed',
                        action: () =>
                            ref.read(tasksProvider.notifier).clearCompleted(),
                      ),
                    ),
                    Divider(color: colors.border),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        Icons.delete_forever_outlined,
                        color: colors.danger,
                      ),
                      title: Text(
                        'Clear All Local Data',
                        style: TextStyle(color: colors.danger),
                      ),
                      subtitle: const Text(
                        'Deletes all tasks, captures, schedules, chat history, and resets preferences',
                      ),
                      onTap: () => _confirmAction(
                        title: 'Clear All Local Data',
                        message:
                            'This will permanently erase all local tasks, captures, schedules, assistant history, and reset preferences.',
                        confirmLabel: 'Erase Everything',
                        action: () async {
                          await ref.read(tasksProvider.notifier).clearAll();
                          await ref.read(capturesProvider.notifier).clearAll();
                          await ref.read(plannerProvider.notifier).clearAll();
                          await ref
                              .read(assistantProvider.notifier)
                              .clearHistory();
                          await ref.read(preferencesProvider.notifier).reset();
                          await ref.read(apiConfigProvider.notifier).clear();
                          _apiKeyController.clear();
                          _modelController.text = AppConfig.defaultGeminiModel;
                          _hydratedPrefs = false;
                          _hydratedApi = false;
                        },
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: KleanSpacing.xl),
            ],
          );
        },
      ),
    );
  }
}

class _TimePickerTile extends StatelessWidget {
  const _TimePickerTile({
    required this.label,
    required this.value,
    required this.onTap,
  });

  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(KleanRadii.md),
      child: Container(
        constraints: const BoxConstraints(minHeight: 56),
        padding: const EdgeInsets.symmetric(
          horizontal: KleanSpacing.md,
          vertical: KleanSpacing.sm,
        ),
        decoration: BoxDecoration(
          color: colors.surfaceSubtle,
          borderRadius: BorderRadius.circular(KleanRadii.md),
          border: Border.all(color: colors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(label, style: context.text.labelSmall),
            const SizedBox(height: 2),
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    value,
                    style: context.text.titleSmall?.tabular,
                  ),
                ),
                Icon(
                  Icons.access_time_rounded,
                  size: 16,
                  color: colors.inkSecondary,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
