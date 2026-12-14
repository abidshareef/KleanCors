import 'dart:convert';

import '_codec.dart';

/// Urgency level assigned to a [TaskItem].
enum TaskPriority { high, medium, low }

/// Life or productivity domain of a [TaskItem].
enum TaskCategory { academic, work, personal, health, other }

/// Execution lifecycle state of a [TaskItem].
enum TaskStatus { pending, inProgress, completed }

/// Immutable domain entity representing an actionable task.
class TaskItem {
  TaskItem({
    required this.id,
    required this.title,
    this.description = '',
    this.deadline,
    this.priority = TaskPriority.medium,
    this.category = TaskCategory.other,
    this.status = TaskStatus.pending,
    this.estimatedMinutes = 30,
    List<String> nextSteps = const [],
    this.sourceCaptureId,
    this.reminderMinutesBefore,
    required this.createdAt,
    required this.updatedAt,
    this.completedAt,
  }) : nextSteps = List<String>.unmodifiable(nextSteps);

  final String id;
  final String title;
  final String description;
  final DateTime? deadline;
  final TaskPriority priority;
  final TaskCategory category;
  final TaskStatus status;
  final int estimatedMinutes;
  final List<String> nextSteps;
  final String? sourceCaptureId;
  final int? reminderMinutesBefore;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? completedAt;

  /// Whether this task has an uncompleted deadline in the past.
  bool get isOverdue {
    if (status == TaskStatus.completed || deadline == null) return false;
    return deadline!.toLocal().isBefore(DateTime.now());
  }

  /// Whether this task's [deadline] falls on the current local calendar date.
  bool get isDueToday {
    if (deadline == null) return false;
    final local = deadline!.toLocal();
    final now = DateTime.now();
    return local.year == now.year &&
        local.month == now.month &&
        local.day == now.day;
  }

  /// Returns a copy with specified fields replaced. Pass `null` explicitly
  /// for nullable fields (`deadline`, `sourceCaptureId`, `reminderMinutesBefore`,
  /// `completedAt`) to clear them.
  TaskItem copyWith({
    String? id,
    String? title,
    String? description,
    Object? deadline = unsetCopyValue,
    TaskPriority? priority,
    TaskCategory? category,
    TaskStatus? status,
    int? estimatedMinutes,
    List<String>? nextSteps,
    Object? sourceCaptureId = unsetCopyValue,
    Object? reminderMinutesBefore = unsetCopyValue,
    DateTime? createdAt,
    DateTime? updatedAt,
    Object? completedAt = unsetCopyValue,
  }) {
    return TaskItem(
      id: id ?? this.id,
      title: title ?? this.title,
      description: description ?? this.description,
      deadline: identical(deadline, unsetCopyValue)
          ? this.deadline
          : deadline as DateTime?,
      priority: priority ?? this.priority,
      category: category ?? this.category,
      status: status ?? this.status,
      estimatedMinutes: estimatedMinutes ?? this.estimatedMinutes,
      nextSteps: nextSteps ?? this.nextSteps,
      sourceCaptureId: identical(sourceCaptureId, unsetCopyValue)
          ? this.sourceCaptureId
          : sourceCaptureId as String?,
      reminderMinutesBefore: identical(reminderMinutesBefore, unsetCopyValue)
          ? this.reminderMinutesBefore
          : reminderMinutesBefore as int?,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      completedAt: identical(completedAt, unsetCopyValue)
          ? this.completedAt
          : completedAt as DateTime?,
    );
  }

  /// Serializes this task into a SQLite/JSON-compatible map using UTC ISO-8601
  /// timestamps.
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'description': description,
      'deadline': encodeNullableIsoDateTime(deadline),
      'priority': priority.name,
      'category': category.name,
      'status': status.name,
      'estimated_minutes': estimatedMinutes,
      'next_steps': jsonEncode(nextSteps),
      'source_capture_id': sourceCaptureId,
      'reminder_minutes_before': reminderMinutesBefore,
      'created_at': encodeIsoDateTime(createdAt),
      'updated_at': encodeIsoDateTime(updatedAt),
      'completed_at': encodeNullableIsoDateTime(completedAt),
    };
  }

  /// Hydrates a [TaskItem] from a SQLite row or JSON map.
  factory TaskItem.fromMap(Map<String, dynamic> map) {
    final createdAt = decodeIsoDateTime(
      map['created_at'] ?? map['createdAt'],
    );
    final updatedAt = decodeIsoDateTime(
      map['updated_at'] ?? map['updatedAt'],
      fallback: createdAt,
    );
    return TaskItem(
      id: map['id'] as String,
      title: map['title'] as String,
      description: (map['description'] as String?) ?? '',
      deadline: decodeNullableIsoDateTime(map['deadline']),
      priority: decodeEnum(
        TaskPriority.values,
        map['priority'],
        TaskPriority.medium,
      ),
      category: decodeEnum(
        TaskCategory.values,
        map['category'],
        TaskCategory.other,
      ),
      status: decodeEnum(
        TaskStatus.values,
        map['status'],
        TaskStatus.pending,
      ),
      estimatedMinutes:
          ((map['estimated_minutes'] ?? map['estimatedMinutes']) as num?)
              ?.toInt() ??
          30,
      nextSteps: decodeStringList(map['next_steps'] ?? map['nextSteps']),
      sourceCaptureId:
          (map['source_capture_id'] ?? map['sourceCaptureId']) as String?,
      reminderMinutesBefore:
          ((map['reminder_minutes_before'] ?? map['reminderMinutesBefore'])
                  as num?)
              ?.toInt(),
      createdAt: createdAt,
      updatedAt: updatedAt,
      completedAt: decodeNullableIsoDateTime(
        map['completed_at'] ?? map['completedAt'],
      ),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is TaskItem &&
        other.id == id &&
        other.title == title &&
        other.description == description &&
        other.deadline == deadline &&
        other.priority == priority &&
        other.category == category &&
        other.status == status &&
        other.estimatedMinutes == estimatedMinutes &&
        listEquals(other.nextSteps, nextSteps) &&
        other.sourceCaptureId == sourceCaptureId &&
        other.reminderMinutesBefore == reminderMinutesBefore &&
        other.createdAt == createdAt &&
        other.updatedAt == updatedAt &&
        other.completedAt == completedAt;
  }

  @override
  int get hashCode => Object.hash(
        id,
        title,
        description,
        deadline,
        priority,
        category,
        status,
        estimatedMinutes,
        Object.hashAll(nextSteps),
        sourceCaptureId,
        reminderMinutesBefore,
        createdAt,
        updatedAt,
        completedAt,
      );

  @override
  String toString() =>
      'TaskItem(id: $id, title: $title, status: ${status.name}, priority: ${priority.name})';
}
