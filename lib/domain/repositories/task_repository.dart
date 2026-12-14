import '../models/task_item.dart';

/// Persistence contract for [TaskItem] entities.
abstract interface class TaskRepository {
  /// Returns tasks optionally filtered by [status] and/or [category],
  /// ordered by deadline (soonest first, nulls last) then creation time.
  Future<List<TaskItem>> getAll({
    TaskStatus? status,
    TaskCategory? category,
  });

  /// Returns the task with [id], or `null` if not found.
  Future<TaskItem?> getById(String id);

  /// Returns all tasks extracted from the capture identified by [captureId].
  Future<List<TaskItem>> getByCaptureId(String captureId);

  /// Creates or updates [task] transactionally.
  Future<void> save(TaskItem task);

  /// Creates or updates all [tasks] in a single transaction.
  Future<void> saveAll(List<TaskItem> tasks);

  /// Updates the status (and optional [completedAt]) of task [id].
  Future<void> updateStatus(
    String id,
    TaskStatus status, {
    DateTime? completedAt,
  });

  /// Deletes the task with [id].
  Future<void> delete(String id);

  /// Deletes all persisted tasks.
  Future<void> deleteAll();
}
