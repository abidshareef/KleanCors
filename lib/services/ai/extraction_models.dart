import '../../domain/models/task_item.dart';

/// Draft representation of a task extracted from text, OCR, voice, or image
/// capture prior to user confirmation and persistence as a [TaskItem].
class ExtractedTaskDraft {
  ExtractedTaskDraft({
    required this.id,
    required this.title,
    this.description = '',
    this.deadline,
    this.hasExplicitTime = false,
    this.deadlineUnclear = false,
    this.clarificationQuestion,
    this.priority = TaskPriority.medium,
    this.category = TaskCategory.other,
    this.estimatedMinutes = 30,
    List<String> nextSteps = const [],
  }) : nextSteps = List<String>.unmodifiable(nextSteps);

  final String id;
  final String title;
  final String description;
  final DateTime? deadline;
  final bool hasExplicitTime;
  final bool deadlineUnclear;
  final String? clarificationQuestion;
  final TaskPriority priority;
  final TaskCategory category;
  final int estimatedMinutes;
  final List<String> nextSteps;

  /// Converts this reviewed draft into a persisted [TaskItem].
  TaskItem toTaskItem({
    required String id,
    String? sourceCaptureId,
    int? reminderMinutesBefore,
    DateTime? now,
  }) {
    final timestamp = now ?? DateTime.now();
    return TaskItem(
      id: id,
      title: title.trim(),
      description: description.trim(),
      deadline: deadline,
      priority: priority,
      category: category,
      status: TaskStatus.pending,
      estimatedMinutes: estimatedMinutes < 5 ? 5 : estimatedMinutes,
      nextSteps: nextSteps,
      sourceCaptureId: sourceCaptureId,
      reminderMinutesBefore: reminderMinutesBefore,
      createdAt: timestamp,
      updatedAt: timestamp,
    );
  }

  /// Returns a copy with specified fields replaced.
  ExtractedTaskDraft copyWith({
    String? id,
    String? title,
    String? description,
    Object? deadline = _unset,
    bool? hasExplicitTime,
    bool? deadlineUnclear,
    Object? clarificationQuestion = _unset,
    TaskPriority? priority,
    TaskCategory? category,
    int? estimatedMinutes,
    List<String>? nextSteps,
  }) {
    return ExtractedTaskDraft(
      id: id ?? this.id,
      title: title ?? this.title,
      description: description ?? this.description,
      deadline: identical(deadline, _unset)
          ? this.deadline
          : deadline as DateTime?,
      hasExplicitTime: hasExplicitTime ?? this.hasExplicitTime,
      deadlineUnclear: deadlineUnclear ?? this.deadlineUnclear,
      clarificationQuestion: identical(clarificationQuestion, _unset)
          ? this.clarificationQuestion
          : clarificationQuestion as String?,
      priority: priority ?? this.priority,
      category: category ?? this.category,
      estimatedMinutes: estimatedMinutes ?? this.estimatedMinutes,
      nextSteps: nextSteps ?? this.nextSteps,
    );
  }
}

const Object _unset = Object();

/// Complete output from a task extraction run, including ambiguity prompts and
/// whether cloud AI or deterministic offline parsing produced the result.
class ExtractionResult {
  ExtractionResult({
    List<ExtractedTaskDraft> tasks = const [],
    List<String> clarificationsNeeded = const [],
    required this.sourceSummary,
    required this.usedCloudAi,
    this.providerNote,
  })  : tasks = List<ExtractedTaskDraft>.unmodifiable(tasks),
        clarificationsNeeded =
            List<String>.unmodifiable(clarificationsNeeded);

  final List<ExtractedTaskDraft> tasks;
  final List<String> clarificationsNeeded;
  final String sourceSummary;
  final bool usedCloudAi;
  final String? providerNote;
}
