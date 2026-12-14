import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../../domain/models/task_item.dart';
import '../../domain/models/user_preferences.dart';

/// Local notification scheduling wrapper for task deadline reminders.
class NotificationService {
  NotificationService({FlutterLocalNotificationsPlugin? plugin})
      : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  static const String _channelId = 'klean_cors_task_reminders';
  static const String _channelName = 'Task Reminders';
  static const String _channelDescription =
      'Upcoming deadline and scheduled focus reminders for Klean Cors.';

  final FlutterLocalNotificationsPlugin _plugin;
  bool _initialized = false;
  bool _timeZonesInitialized = false;

  /// Whether the notification plugin has been initialized successfully.
  bool get isInitialized => _initialized;

  /// Whether scheduled local notifications are supported on the current host.
  bool get isSupportedPlatform =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.macOS);

  /// Initializes timezone data and the underlying notification plugin.
  ///
  /// Gracefully returns `false` on Web or unsupported test environments.
  Future<bool> initialize({
    void Function(String? payload)? onNotificationTap,
  }) async {
    _ensureTimeZonesInitialized();

    if (kIsWeb) {
      _initialized = false;
      return false;
    }

    const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
    const darwinSettings = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );
    const linuxSettings = LinuxInitializationSettings(
      defaultActionName: 'Open Klean Cors',
    );
    const windowsSettings = WindowsInitializationSettings(
      appName: 'Klean Cors',
      appUserModelId: 'com.voiddeamon.klean_cors',
      guid: 'b9d0c8c4-5d3b-4c5c-9b70-3b1d7f3e4a12',
    );

    const initSettings = InitializationSettings(
      android: androidSettings,
      iOS: darwinSettings,
      macOS: darwinSettings,
      linux: linuxSettings,
      windows: windowsSettings,
    );

    final result = await _guard<bool>(
      () async =>
          (await _plugin.initialize(
            settings: initSettings,
            onDidReceiveNotificationResponse: (NotificationResponse response) {
              onNotificationTap?.call(response.payload);
            },
          )) ??
          false,
      false,
    );
    _initialized = result;
    return _initialized;
  }

  /// Requests runtime notification permissions on Android 13+ and iOS/macOS.
  Future<bool> requestPermissions() async {
    if (kIsWeb) return false;

    return _guard<bool>(() async {
      if (defaultTargetPlatform == TargetPlatform.android) {
        final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
        return (await androidPlugin?.requestNotificationsPermission()) ?? false;
      }

      if (defaultTargetPlatform == TargetPlatform.iOS) {
        final iosPlugin = _plugin.resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin>();
        return (await iosPlugin?.requestPermissions(
              alert: true,
              badge: true,
              sound: true,
            )) ??
            false;
      }

      if (defaultTargetPlatform == TargetPlatform.macOS) {
        final macPlugin = _plugin.resolvePlatformSpecificImplementation<
            MacOSFlutterLocalNotificationsPlugin>();
        return (await macPlugin?.requestPermissions(
              alert: true,
              badge: true,
              sound: true,
            )) ??
            false;
      }
      return false;
    }, false);
  }

  /// Schedules a reminder notification [minutesBefore] the deadline of [task].
  ///
  /// Returns `false` if the task is completed, lacks a deadline, the reminder
  /// timestamp is already in the past, or the platform does not support
  /// scheduled notifications.
  Future<bool> scheduleTaskReminder(TaskItem task, int minutesBefore) async {
    if (!isSupportedPlatform) return false;

    final deadline = task.deadline;
    if (task.status == TaskStatus.completed || deadline == null) {
      return false;
    }

    final safeMinutes = minutesBefore < 0 ? 0 : minutesBefore;
    final triggerLocal =
        deadline.toLocal().subtract(Duration(minutes: safeMinutes));
    if (!triggerLocal.isAfter(DateTime.now())) {
      return false;
    }

    if (!_initialized) {
      final ok = await initialize();
      if (!ok) return false;
    }
    _ensureTimeZonesInitialized();

    final scheduledDate = tz.TZDateTime.fromMillisecondsSinceEpoch(
      tz.UTC,
      triggerLocal.millisecondsSinceEpoch,
    );

    final notificationId = notificationIdForTask(task.id);
    final timingLabel = safeMinutes == 0
        ? 'Due now'
        : safeMinutes >= 60 && safeMinutes % 60 == 0
            ? 'Due in ${safeMinutes ~/ 60}h'
            : 'Due in $safeMinutes min';

    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        _channelId,
        _channelName,
        channelDescription: _channelDescription,
        importance: Importance.high,
        priority: Priority.high,
      ),
      iOS: const DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      ),
      macOS: const DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      ),
    );

    return _guard<bool>(() async {
      await _plugin.zonedSchedule(
        id: notificationId,
        title: task.title,
        body: timingLabel,
        scheduledDate: scheduledDate,
        notificationDetails: details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        payload: task.id,
      );
      return true;
    }, false);
  }

  /// Cancels any scheduled reminder associated with [taskId].
  Future<void> cancelTaskReminder(String taskId) async {
    if (kIsWeb) return;
    await _guard<void>(
      () => _plugin.cancel(id: notificationIdForTask(taskId)),
      null,
    );
  }

  /// Cancels all scheduled and active notifications.
  Future<void> cancelAll() async {
    if (kIsWeb) return;
    await _guard<void>(() => _plugin.cancelAll(), null);
  }

  /// Reconciles all task reminders against [tasks] and [prefs].
  ///
  /// Clears previously scheduled notifications and re-schedules reminders for
  /// active tasks with upcoming deadlines when [UserPreferences.remindersEnabled]
  /// is `true`.
  Future<void> rescheduleAll(
    List<TaskItem> tasks,
    UserPreferences prefs,
  ) async {
    if (!isSupportedPlatform) return;

    await cancelAll();
    if (!prefs.remindersEnabled) return;

    for (final task in tasks) {
      if (task.status == TaskStatus.completed || task.deadline == null) {
        continue;
      }
      final minutesBefore =
          task.reminderMinutesBefore ?? prefs.defaultReminderMinutesBefore;
      await scheduleTaskReminder(task, minutesBefore);
    }
  }

  /// Deterministic positive 31-bit notification ID derived from a task's UUID.
  static int notificationIdForTask(String taskId) {
    var hash = 0x811c9dc5;
    for (final unit in taskId.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0x7fffffff;
    }
    return hash == 0 ? 1 : hash;
  }

  void _ensureTimeZonesInitialized() {
    if (_timeZonesInitialized) return;
    tz_data.initializeTimeZones();
    _timeZonesInitialized = true;
  }

  Future<T> _guard<T>(Future<T> Function() action, T fallback) async {
    try {
      return await action();
    } on MissingPluginException {
      return fallback;
    } on UnimplementedError {
      return fallback;
    } on PlatformException {
      return fallback;
    } on Error {
      // Covers LateInitializationError when FlutterLocalNotificationsPlatform.instance
      // is uninitialized (e.g. headless widget tests).
      return fallback;
    }
  }
}
