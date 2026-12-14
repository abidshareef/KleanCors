import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../app/klean_formatters.dart';
import '../core/config/app_config.dart';
import '../data/local/local_store.dart';
import '../data/repositories/prefs_preferences_repository.dart';
import '../data/repositories/sql_assistant_repository.dart';
import '../data/repositories/sql_capture_repository.dart';
import '../data/repositories/sql_schedule_repository.dart';
import '../data/repositories/sql_task_repository.dart';
import '../domain/models/assistant_message.dart';
import '../domain/models/capture_record.dart';
import '../domain/models/schedule_block.dart';
import '../domain/models/task_item.dart';
import '../domain/models/user_preferences.dart';
import '../domain/repositories/assistant_repository.dart';
import '../domain/repositories/capture_repository.dart';
import '../domain/repositories/preferences_repository.dart';
import '../domain/repositories/schedule_repository.dart';
import '../domain/repositories/task_repository.dart';
import '../services/ai/assistant_service.dart';
import '../services/ai/gemini_client.dart';
import '../services/ai/smart_planner_engine.dart';
import '../services/ai/task_extraction_service.dart';
import '../services/device/image_capture_service.dart';
import '../services/device/notification_service.dart';
import '../services/device/ocr_service.dart';
import '../services/device/share_intent_service.dart';
import '../services/device/voice_capture_service.dart';

const Uuid _uuid = Uuid();

// ---------------------------------------------------------------------------
// Core Storage & Repository Providers
// ---------------------------------------------------------------------------

final sharedPreferencesProvider = Provider<SharedPreferences>((ref) {
  throw UnimplementedError(
    'sharedPreferencesProvider must be overridden in ProviderScope.',
  );
});

final localStoreProvider = Provider<LocalStore>((ref) {
  final prefs = ref.watch(sharedPreferencesProvider);
  return LocalStore.platformDefault(prefsProvider: () async => prefs);
});

final taskRepositoryProvider = Provider<TaskRepository>((ref) {
  return SqlTaskRepository(store: ref.watch(localStoreProvider));
});

final captureRepositoryProvider = Provider<CaptureRepository>((ref) {
  return SqlCaptureRepository(store: ref.watch(localStoreProvider));
});

final scheduleRepositoryProvider = Provider<ScheduleRepository>((ref) {
  return SqlScheduleRepository(store: ref.watch(localStoreProvider));
});

final preferencesRepositoryProvider = Provider<PreferencesRepository>((ref) {
  final prefs = ref.watch(sharedPreferencesProvider);
  return PrefsPreferencesRepository(prefsProvider: () async => prefs);
});

final assistantRepositoryProvider = Provider<AssistantRepository>((ref) {
  return SqlAssistantRepository(store: ref.watch(localStoreProvider));
});

// ---------------------------------------------------------------------------
// Config & AI Services
// ---------------------------------------------------------------------------

final apiConfigStoreProvider = Provider<ApiConfigStore>((ref) {
  final prefs = ref.watch(sharedPreferencesProvider);
  return ApiConfigStore(prefsProvider: () async => prefs);
});

final apiConfigProvider =
    AsyncNotifierProvider<ApiConfigNotifier, ApiConfig>(ApiConfigNotifier.new);

class ApiConfigNotifier extends AsyncNotifier<ApiConfig> {
  @override
  Future<ApiConfig> build() {
    return ref.read(apiConfigStoreProvider).load();
  }

  Future<void> reload() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(
      () => ref.read(apiConfigStoreProvider).load(),
    );
  }

  Future<void> save({String? apiKey, String? model}) async {
    final store = ref.read(apiConfigStoreProvider);
    await store.save(apiKey: apiKey, model: model);
    final updated = await store.load();
    if (ref.mounted) {
      state = AsyncData(updated);
    }
  }

  Future<void> clear() async {
    final store = ref.read(apiConfigStoreProvider);
    await store.clear();
    final updated = await store.load();
    if (ref.mounted) {
      state = AsyncData(updated);
    }
  }
}

final geminiClientProvider = Provider<GeminiClient>((ref) {
  final client = GeminiClient();
  ref.onDispose(client.dispose);
  return client;
});

final taskExtractionServiceProvider = Provider<TaskExtractionService>((ref) {
  return TaskExtractionService(
    geminiClient: ref.watch(geminiClientProvider),
  );
});

final smartPlannerEngineProvider = Provider<SmartPlannerEngine>((ref) {
  return const SmartPlannerEngine();
});

final assistantServiceProvider = Provider<AssistantService>((ref) {
  return AssistantService(
    geminiClient: ref.watch(geminiClientProvider),
    plannerEngine: ref.watch(smartPlannerEngineProvider),
  );
});

// ---------------------------------------------------------------------------
// Device Capability Services
// ---------------------------------------------------------------------------

final imageCaptureServiceProvider = Provider<ImageCaptureService>((ref) {
  return ImageCaptureService();
});

final ocrServiceProvider = Provider<OcrService>((ref) {
  final service = OcrService();
  ref.onDispose(() {
    service.dispose();
  });
  return service;
});

final voiceCaptureServiceProvider = Provider<VoiceCaptureService>((ref) {
  return VoiceCaptureService();
});

final notificationServiceProvider = Provider<NotificationService>((ref) {
  return NotificationService();
});

final shareIntentServiceProvider = Provider<ShareIntentService>((ref) {
  final service = ShareIntentService();
  ref.onDispose(() {
    service.dispose();
  });
  return service;
});

// ---------------------------------------------------------------------------
// Preferences
// ---------------------------------------------------------------------------

final preferencesProvider =
    AsyncNotifierProvider<PreferencesNotifier, UserPreferences>(
  PreferencesNotifier.new,
);

class PreferencesNotifier extends AsyncNotifier<UserPreferences> {
  @override
  Future<UserPreferences> build() {
    return ref.read(preferencesRepositoryProvider).load();
  }

  Future<void> updatePreferences(UserPreferences updated) async {
    await ref.read(preferencesRepositoryProvider).save(updated);
    if (!ref.mounted) return;
    state = AsyncData(updated);

    final tasks = ref.read(tasksProvider).value ??
        await ref.read(taskRepositoryProvider).getAll();
    await ref
        .read(notificationServiceProvider)
        .rescheduleAll(tasks, updated);
  }

  Future<void> reset() async {
    final repo = ref.read(preferencesRepositoryProvider);
    await repo.reset();
    final defaults = await repo.load();
    if (!ref.mounted) return;
    state = AsyncData(defaults);

    final tasks = ref.read(tasksProvider).value ??
        await ref.read(taskRepositoryProvider).getAll();
    await ref
        .read(notificationServiceProvider)
        .rescheduleAll(tasks, defaults);
  }
}

// ---------------------------------------------------------------------------
// Tasks
// ---------------------------------------------------------------------------

final tasksProvider =
    AsyncNotifierProvider<TasksNotifier, List<TaskItem>>(TasksNotifier.new);

class TasksNotifier extends AsyncNotifier<List<TaskItem>> {
  @override
  Future<List<TaskItem>> build() {
    return ref.read(taskRepositoryProvider).getAll();
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(
      () => ref.read(taskRepositoryProvider).getAll(),
    );
  }

  Future<void> addTask(TaskItem task) async {
    await ref.read(taskRepositoryProvider).save(task);
    await _syncNotification(task);
    await _reloadSilently();
  }

  Future<void> addTasks(List<TaskItem> tasks) async {
    if (tasks.isEmpty) return;
    await ref.read(taskRepositoryProvider).saveAll(tasks);
    for (final task in tasks) {
      await _syncNotification(task);
    }
    await _reloadSilently();
  }

  Future<void> updateTask(TaskItem task) async {
    await ref.read(taskRepositoryProvider).save(task);
    await _syncNotification(task);
    await _reloadSilently();
  }

  Future<void> toggleComplete(String taskId) async {
    final current = state.value ?? await ref.read(taskRepositoryProvider).getAll();
    final index = current.indexWhere((t) => t.id == taskId);
    if (index < 0) return;

    final existing = current[index];
    final now = DateTime.now();
    final nextStatus = existing.status == TaskStatus.completed
        ? TaskStatus.pending
        : TaskStatus.completed;
    final updated = existing.copyWith(
      status: nextStatus,
      updatedAt: now,
      completedAt: nextStatus == TaskStatus.completed ? now : null,
    );

    await ref.read(taskRepositoryProvider).save(updated);
    await _syncNotification(updated);
    await _reloadSilently();
  }

  Future<void> deleteTask(String taskId) async {
    await ref.read(taskRepositoryProvider).delete(taskId);
    await ref.read(notificationServiceProvider).cancelTaskReminder(taskId);
    await _reloadSilently();
  }

  Future<void> clearCompleted() async {
    final current = state.value ?? await ref.read(taskRepositoryProvider).getAll();
    final completed =
        current.where((t) => t.status == TaskStatus.completed).toList();
    for (final task in completed) {
      await ref.read(taskRepositoryProvider).delete(task.id);
      await ref.read(notificationServiceProvider).cancelTaskReminder(task.id);
    }
    await _reloadSilently();
  }

  Future<void> clearAll() async {
    await ref.read(taskRepositoryProvider).deleteAll();
    await ref.read(notificationServiceProvider).cancelAll();
    if (ref.mounted) {
      state = const AsyncData(<TaskItem>[]);
    }
  }

  Future<void> _reloadSilently() async {
    final fresh = await ref.read(taskRepositoryProvider).getAll();
    if (ref.mounted) {
      state = AsyncData(fresh);
    }
  }

  Future<void> _syncNotification(TaskItem task) async {
    final prefs = ref.read(preferencesProvider).value ??
        await ref.read(preferencesRepositoryProvider).load();
    final notifications = ref.read(notificationServiceProvider);
    if (!prefs.remindersEnabled ||
        task.status == TaskStatus.completed ||
        task.deadline == null) {
      await notifications.cancelTaskReminder(task.id);
      return;
    }
    final minutesBefore =
        task.reminderMinutesBefore ?? prefs.defaultReminderMinutesBefore;
    await notifications.scheduleTaskReminder(task, minutesBefore);
  }
}

// ---------------------------------------------------------------------------
// Captures
// ---------------------------------------------------------------------------

final capturesProvider =
    AsyncNotifierProvider<CapturesNotifier, List<CaptureRecord>>(
  CapturesNotifier.new,
);

class CapturesNotifier extends AsyncNotifier<List<CaptureRecord>> {
  @override
  Future<List<CaptureRecord>> build() {
    return ref.read(captureRepositoryProvider).getAll();
  }

  Future<void> saveCapture(CaptureRecord record) async {
    await ref.read(captureRepositoryProvider).save(record);
    final fresh = await ref.read(captureRepositoryProvider).getAll();
    if (ref.mounted) {
      state = AsyncData(fresh);
    }
  }

  Future<void> deleteCapture(String id) async {
    await ref.read(captureRepositoryProvider).delete(id);
    final fresh = await ref.read(captureRepositoryProvider).getAll();
    if (ref.mounted) {
      state = AsyncData(fresh);
    }
  }

  Future<void> clearAll() async {
    await ref.read(captureRepositoryProvider).deleteAll();
    if (ref.mounted) {
      state = const AsyncData(<CaptureRecord>[]);
    }
  }
}

// ---------------------------------------------------------------------------
// Planner
// ---------------------------------------------------------------------------

@immutable
class PlannerState {
  PlannerState({
    required this.targetDate,
    List<ScheduleBlock> blocks = const [],
    List<TaskItem> unscheduledTasks = const [],
    this.summary = '',
    this.isGenerating = false,
  })  : blocks = List<ScheduleBlock>.unmodifiable(blocks),
        unscheduledTasks = List<TaskItem>.unmodifiable(unscheduledTasks);

  final DateTime targetDate;
  final List<ScheduleBlock> blocks;
  final List<TaskItem> unscheduledTasks;
  final String summary;
  final bool isGenerating;

  PlannerState copyWith({
    DateTime? targetDate,
    List<ScheduleBlock>? blocks,
    List<TaskItem>? unscheduledTasks,
    String? summary,
    bool? isGenerating,
  }) {
    return PlannerState(
      targetDate: targetDate ?? this.targetDate,
      blocks: blocks ?? this.blocks,
      unscheduledTasks: unscheduledTasks ?? this.unscheduledTasks,
      summary: summary ?? this.summary,
      isGenerating: isGenerating ?? this.isGenerating,
    );
  }
}

final plannerProvider =
    AsyncNotifierProvider<PlannerNotifier, PlannerState>(PlannerNotifier.new);

class PlannerNotifier extends AsyncNotifier<PlannerState> {
  static DateTime _normalizeDate(DateTime date) {
    final local = date.toLocal();
    return DateTime(local.year, local.month, local.day);
  }

  @override
  Future<PlannerState> build() async {
    final today = _normalizeDate(DateTime.now());
    final blocks = await ref.read(scheduleRepositoryProvider).getForDate(today);
    return PlannerState(targetDate: today, blocks: blocks);
  }

  Future<void> setTargetDate(DateTime date) async {
    final normalized = _normalizeDate(date);
    final blocks =
        await ref.read(scheduleRepositoryProvider).getForDate(normalized);
    if (!ref.mounted) return;
    state = AsyncData(
      PlannerState(
        targetDate: normalized,
        blocks: blocks,
        unscheduledTasks: const [],
        summary: blocks.isEmpty
            ? ''
            : 'Loaded ${blocks.length} scheduled ${blocks.length == 1 ? 'block' : 'blocks'}.',
      ),
    );
  }

  Future<void> generatePlan() async {
    final current = state.value ??
        PlannerState(targetDate: _normalizeDate(DateTime.now()));
    state = AsyncData(current.copyWith(isGenerating: true));

    try {
      final tasks = ref.read(tasksProvider).value ??
          await ref.read(taskRepositoryProvider).getAll();
      final prefs = ref.read(preferencesProvider).value ??
          await ref.read(preferencesRepositoryProvider).load();
      final scheduleRepo = ref.read(scheduleRepositoryProvider);
      final existing = await scheduleRepo.getForDate(current.targetDate);
      final locked = existing.where((b) => b.isLocked).toList();

      final result = ref.read(smartPlannerEngineProvider).generateDailySchedule(
            tasks: tasks,
            preferences: prefs,
            targetDate: current.targetDate,
            now: DateTime.now(),
            existingLockedBlocks: locked,
          );

      await scheduleRepo.replaceScheduleForDate(
        current.targetDate,
        result.blocks,
        preserveLocked: true,
      );
      final savedBlocks = await scheduleRepo.getForDate(current.targetDate);

      if (!ref.mounted) return;
      state = AsyncData(
        PlannerState(
          targetDate: current.targetDate,
          blocks: savedBlocks,
          unscheduledTasks: result.unscheduledTasks,
          summary: result.summary,
          isGenerating: false,
        ),
      );
    } catch (error, stackTrace) {
      if (ref.mounted) {
        state = AsyncError(error, stackTrace);
      }
    }
  }

  Future<void> toggleBlockComplete(String blockId) async {
    final current = state.value;
    if (current == null) return;
    final index = current.blocks.indexWhere((b) => b.id == blockId);
    if (index < 0) return;

    final updated = current.blocks[index].copyWith(
      isCompleted: !current.blocks[index].isCompleted,
    );
    await ref.read(scheduleRepositoryProvider).save(updated);
    final fresh =
        await ref.read(scheduleRepositoryProvider).getForDate(current.targetDate);
    if (ref.mounted) {
      state = AsyncData(current.copyWith(blocks: fresh));
    }
  }

  Future<void> toggleBlockLock(String blockId) async {
    final current = state.value;
    if (current == null) return;
    final index = current.blocks.indexWhere((b) => b.id == blockId);
    if (index < 0) return;

    final updated = current.blocks[index].copyWith(
      isLocked: !current.blocks[index].isLocked,
    );
    await ref.read(scheduleRepositoryProvider).save(updated);
    final fresh =
        await ref.read(scheduleRepositoryProvider).getForDate(current.targetDate);
    if (ref.mounted) {
      state = AsyncData(current.copyWith(blocks: fresh));
    }
  }

  Future<void> rescheduleBlockTime(
    String blockId,
    TimeOfDay newStartTime,
  ) async {
    final current = state.value;
    if (current == null) return;
    final index = current.blocks.indexWhere((b) => b.id == blockId);
    if (index < 0) return;

    final block = current.blocks[index];
    final duration = block.endTime.difference(block.startTime);
    final d = current.targetDate;
    final updatedStart = DateTime(
      d.year,
      d.month,
      d.day,
      newStartTime.hour,
      newStartTime.minute,
    );
    final updatedEnd = updatedStart.add(
      duration.inMinutes >= 5 ? duration : const Duration(minutes: 30),
    );

    final updated = block.copyWith(
      startTime: updatedStart,
      endTime: updatedEnd,
      isLocked: true,
    );
    await ref.read(scheduleRepositoryProvider).save(updated);
    final fresh =
        await ref.read(scheduleRepositoryProvider).getForDate(current.targetDate);
    if (ref.mounted) {
      state = AsyncData(current.copyWith(blocks: fresh));
    }
  }

  Future<void> clearDate() async {
    final current = state.value;
    if (current == null) return;
    await ref.read(scheduleRepositoryProvider).replaceScheduleForDate(
          current.targetDate,
          const [],
          preserveLocked: false,
        );
    if (ref.mounted) {
      state = AsyncData(
        PlannerState(
          targetDate: current.targetDate,
          blocks: const [],
          unscheduledTasks: const [],
          summary: '',
        ),
      );
    }
  }

  Future<void> clearAll() async {
    final current = state.value ??
        PlannerState(targetDate: _normalizeDate(DateTime.now()));
    await ref.read(scheduleRepositoryProvider).deleteAll();
    if (ref.mounted) {
      state = AsyncData(
        PlannerState(
          targetDate: current.targetDate,
          blocks: const [],
          unscheduledTasks: const [],
          summary: '',
        ),
      );
    }
  }
}

// ---------------------------------------------------------------------------
// Assistant
// ---------------------------------------------------------------------------

@immutable
class AssistantState {
  AssistantState({
    List<AssistantMessage> messages = const [],
    this.isSending = false,
    this.lastProviderNote,
  }) : messages = List<AssistantMessage>.unmodifiable(messages);

  final List<AssistantMessage> messages;
  final bool isSending;
  final String? lastProviderNote;

  AssistantState copyWith({
    List<AssistantMessage>? messages,
    bool? isSending,
    String? lastProviderNote,
    bool clearProviderNote = false,
  }) {
    return AssistantState(
      messages: messages ?? this.messages,
      isSending: isSending ?? this.isSending,
      lastProviderNote: clearProviderNote
          ? null
          : (lastProviderNote ?? this.lastProviderNote),
    );
  }
}

final assistantProvider =
    AsyncNotifierProvider<AssistantNotifier, AssistantState>(
  AssistantNotifier.new,
);

class AssistantNotifier extends AsyncNotifier<AssistantState> {
  @override
  Future<AssistantState> build() async {
    final messages = await ref.read(assistantRepositoryProvider).getMessages();
    return AssistantState(messages: messages);
  }

  Future<void> sendMessage(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;

    final current = state.value ?? AssistantState();
    final userMsg = AssistantMessage(
      id: _uuid.v4(),
      role: MessageRole.user,
      content: trimmed,
      createdAt: DateTime.now(),
    );

    final repo = ref.read(assistantRepositoryProvider);
    await repo.saveMessage(userMsg);

    final withUser = [...current.messages, userMsg];
    if (!ref.mounted) return;
    state = AsyncData(
      current.copyWith(messages: withUser, isSending: true),
    );

    try {
      final tasks = ref.read(tasksProvider).value ??
          await ref.read(taskRepositoryProvider).getAll();
      final todaySchedule =
          await ref.read(scheduleRepositoryProvider).getForDate(DateTime.now());
      final prefs = ref.read(preferencesProvider).value ??
          await ref.read(preferencesRepositoryProvider).load();
      final config = ref.read(apiConfigProvider).value ??
          await ref.read(apiConfigStoreProvider).load();

      final reply = await ref.read(assistantServiceProvider).answerQuestion(
            question: trimmed,
            tasks: tasks,
            todaySchedule: todaySchedule,
            preferences: prefs,
            now: DateTime.now(),
            config: config,
          );

      final assistantMsg = AssistantMessage(
        id: _uuid.v4(),
        role: MessageRole.assistant,
        content: reply.content,
        citedTaskIds: reply.citedTaskIds,
        createdAt: DateTime.now(),
      );
      await repo.saveMessage(assistantMsg);

      if (!ref.mounted) return;
      state = AsyncData(
        AssistantState(
          messages: [...withUser, assistantMsg],
          isSending: false,
          lastProviderNote: reply.providerNote,
        ),
      );
    } catch (error) {
      final errorMsg = AssistantMessage(
        id: _uuid.v4(),
        role: MessageRole.assistant,
        content: KleanFormatters.friendlyError(error),
        createdAt: DateTime.now(),
        isError: true,
      );
      await repo.saveMessage(errorMsg);
      if (!ref.mounted) return;
      state = AsyncData(
        AssistantState(
          messages: [...withUser, errorMsg],
          isSending: false,
        ),
      );
    }
  }

  Future<void> clearHistory() async {
    await ref.read(assistantRepositoryProvider).clearHistory();
    if (ref.mounted) {
      state = AsyncData(AssistantState());
    }
  }
}

// ---------------------------------------------------------------------------
// Cross-Screen Navigation & Share Intents
// ---------------------------------------------------------------------------

/// Task list tab filters shared between Dashboard stat chips and TasksScreen.
enum TaskFilterTab { today, upcoming, overdue, completed, all }

final tasksFilterProvider =
    NotifierProvider<TasksFilterNotifier, TaskFilterTab>(
  TasksFilterNotifier.new,
);

class TasksFilterNotifier extends Notifier<TaskFilterTab> {
  @override
  TaskFilterTab build() => TaskFilterTab.today;

  void setTab(TaskFilterTab tab) {
    state = tab;
  }
}

/// Optional task ID queued for an immediate Focus Session on PlannerScreen.
final plannerFocusRequestProvider =
    NotifierProvider<PlannerFocusRequestNotifier, String?>(
  PlannerFocusRequestNotifier.new,
);

class PlannerFocusRequestNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  void requestFocusForTask(String taskId) {
    state = taskId;
  }

  void clear() {
    state = null;
  }
}

/// Pending Android share payload routed into CaptureScreen.
final pendingShareProvider =
    NotifierProvider<PendingShareNotifier, SharedPayload?>(
  PendingShareNotifier.new,
);

class PendingShareNotifier extends Notifier<SharedPayload?> {
  @override
  SharedPayload? build() => null;

  void setPendingShare(SharedPayload payload) {
    if (payload.isEmpty) return;
    state = payload;
  }

  void clear() {
    state = null;
  }
}
