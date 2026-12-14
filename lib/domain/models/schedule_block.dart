import '_codec.dart';
import 'task_item.dart';

/// Immutable scheduled focus block placing a [TaskItem] into a calendar slot.
class ScheduleBlock {
  const ScheduleBlock({
    required this.id,
    required this.taskId,
    required this.title,
    this.category = TaskCategory.other,
    this.priority = TaskPriority.medium,
    required this.startTime,
    required this.endTime,
    this.score = 0.0,
    this.isCompleted = false,
    this.isLocked = false,
  });

  final String id;
  final String taskId;
  final String title;
  final TaskCategory category;
  final TaskPriority priority;
  final DateTime startTime;
  final DateTime endTime;
  final double score;
  final bool isCompleted;
  final bool isLocked;

  /// Scheduled block duration in minutes.
  int get durationMinutes => endTime.difference(startTime).inMinutes;

  /// Returns a copy with specified fields replaced.
  ScheduleBlock copyWith({
    String? id,
    String? taskId,
    String? title,
    TaskCategory? category,
    TaskPriority? priority,
    DateTime? startTime,
    DateTime? endTime,
    double? score,
    bool? isCompleted,
    bool? isLocked,
  }) {
    return ScheduleBlock(
      id: id ?? this.id,
      taskId: taskId ?? this.taskId,
      title: title ?? this.title,
      category: category ?? this.category,
      priority: priority ?? this.priority,
      startTime: startTime ?? this.startTime,
      endTime: endTime ?? this.endTime,
      score: score ?? this.score,
      isCompleted: isCompleted ?? this.isCompleted,
      isLocked: isLocked ?? this.isLocked,
    );
  }

  /// Serializes this block into a SQLite/JSON-compatible map.
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'task_id': taskId,
      'title': title,
      'category': category.name,
      'priority': priority.name,
      'start_time': encodeIsoDateTime(startTime),
      'end_time': encodeIsoDateTime(endTime),
      'score': score,
      'is_completed': encodeBool(isCompleted),
      'is_locked': encodeBool(isLocked),
    };
  }

  /// Hydrates a [ScheduleBlock] from a SQLite row or JSON map.
  factory ScheduleBlock.fromMap(Map<String, dynamic> map) {
    return ScheduleBlock(
      id: map['id'] as String,
      taskId: (map['task_id'] ?? map['taskId']) as String,
      title: map['title'] as String,
      category: decodeEnum(
        TaskCategory.values,
        map['category'],
        TaskCategory.other,
      ),
      priority: decodeEnum(
        TaskPriority.values,
        map['priority'],
        TaskPriority.medium,
      ),
      startTime: decodeIsoDateTime(map['start_time'] ?? map['startTime']),
      endTime: decodeIsoDateTime(map['end_time'] ?? map['endTime']),
      score: (map['score'] as num?)?.toDouble() ?? 0.0,
      isCompleted: decodeBool(map['is_completed'] ?? map['isCompleted']),
      isLocked: decodeBool(map['is_locked'] ?? map['isLocked']),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is ScheduleBlock &&
        other.id == id &&
        other.taskId == taskId &&
        other.title == title &&
        other.category == category &&
        other.priority == priority &&
        other.startTime == startTime &&
        other.endTime == endTime &&
        other.score == score &&
        other.isCompleted == isCompleted &&
        other.isLocked == isLocked;
  }

  @override
  int get hashCode => Object.hash(
        id,
        taskId,
        title,
        category,
        priority,
        startTime,
        endTime,
        score,
        isCompleted,
        isLocked,
      );

  @override
  String toString() =>
      'ScheduleBlock(id: $id, taskId: $taskId, start: $startTime, end: $endTime)';
}
