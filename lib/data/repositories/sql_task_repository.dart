import '../../domain/models/task_item.dart';
import '../../domain/repositories/task_repository.dart';
import '../local/app_database.dart';
import '../local/local_store.dart';

/// Persistent [TaskRepository] backed by SQLite on native/desktop and
/// [SharedPreferences] on Web via [LocalStore].
class SqlTaskRepository implements TaskRepository {
  SqlTaskRepository({
    LocalStore? store,
    AppDatabase? database,
  }) : _store = store ??
            (database != null
                ? SqliteLocalStore(database)
                : LocalStore.platformDefault());

  final LocalStore _store;

  @override
  Future<List<TaskItem>> getAll({
    TaskStatus? status,
    TaskCategory? category,
  }) async {
    final equals = <String, Object?>{
      if (status != null) 'status': status.name,
      if (category != null) 'category': category.name,
    };
    final rows = await _store.fetchRows(
      AppDatabase.tasksTable,
      equals: equals,
      orderByColumn: 'created_at',
    );
    final tasks = rows.map(TaskItem.fromMap).toList();
    tasks.sort(_compareTasks);
    return tasks;
  }

  @override
  Future<TaskItem?> getById(String id) async {
    final row = await _store.fetchById(AppDatabase.tasksTable, id);
    return row == null ? null : TaskItem.fromMap(row);
  }

  @override
  Future<List<TaskItem>> getByCaptureId(String captureId) async {
    final rows = await _store.fetchRows(
      AppDatabase.tasksTable,
      equals: {'source_capture_id': captureId},
      orderByColumn: 'created_at',
    );
    return rows.map(TaskItem.fromMap).toList();
  }

  @override
  Future<void> save(TaskItem task) async {
    await _store.runInTransaction(
      (txn) => txn.upsertRow(AppDatabase.tasksTable, task.toMap()),
    );
  }

  @override
  Future<void> saveAll(List<TaskItem> tasks) async {
    if (tasks.isEmpty) return;
    await _store.runInTransaction(
      (txn) => txn.upsertRows(
        AppDatabase.tasksTable,
        tasks.map((t) => t.toMap()).toList(),
      ),
    );
  }

  @override
  Future<void> updateStatus(
    String id,
    TaskStatus status, {
    DateTime? completedAt,
  }) async {
    await _store.runInTransaction((txn) async {
      final row = await txn.fetchById(AppDatabase.tasksTable, id);
      if (row == null) return;
      final existing = TaskItem.fromMap(row);
      final now = DateTime.now();
      final resolvedCompletedAt = status == TaskStatus.completed
          ? (completedAt ?? existing.completedAt ?? now)
          : null;
      final updated = existing.copyWith(
        status: status,
        updatedAt: now,
        completedAt: resolvedCompletedAt,
      );
      await txn.upsertRow(AppDatabase.tasksTable, updated.toMap());
    });
  }

  @override
  Future<void> delete(String id) async {
    await _store.deleteById(AppDatabase.tasksTable, id);
  }

  @override
  Future<void> deleteAll() async {
    await _store.deleteRows(AppDatabase.tasksTable);
  }

  static int _compareTasks(TaskItem a, TaskItem b) {
    final aDeadline = a.deadline;
    final bDeadline = b.deadline;
    if (aDeadline != null && bDeadline != null) {
      final cmp = aDeadline.compareTo(bDeadline);
      if (cmp != 0) return cmp;
    } else if (aDeadline != null) {
      return -1;
    } else if (bDeadline != null) {
      return 1;
    }
    return a.createdAt.compareTo(b.createdAt);
  }
}
