import '../../domain/models/schedule_block.dart';
import '../../domain/repositories/schedule_repository.dart';
import '../local/app_database.dart';
import '../local/local_store.dart';

/// Persistent [ScheduleRepository] backed by SQLite on native/desktop and
/// [SharedPreferences] on Web via [LocalStore].
class SqlScheduleRepository implements ScheduleRepository {
  SqlScheduleRepository({
    LocalStore? store,
    AppDatabase? database,
  }) : _store = store ??
            (database != null
                ? SqliteLocalStore(database)
                : LocalStore.platformDefault());

  final LocalStore _store;

  @override
  Future<List<ScheduleBlock>> getForDate(DateTime date) async {
    final all = await getAll();
    return all.where((block) => _overlapsDate(block, date)).toList();
  }

  @override
  Future<List<ScheduleBlock>> getAll() async {
    final rows = await _store.fetchRows(
      AppDatabase.scheduleBlocksTable,
      orderByColumn: 'start_time',
    );
    return rows.map(ScheduleBlock.fromMap).toList();
  }

  @override
  Future<ScheduleBlock?> getById(String id) async {
    final row = await _store.fetchById(AppDatabase.scheduleBlocksTable, id);
    return row == null ? null : ScheduleBlock.fromMap(row);
  }

  @override
  Future<void> save(ScheduleBlock block) async {
    await _store.runInTransaction(
      (txn) => txn.upsertRow(AppDatabase.scheduleBlocksTable, block.toMap()),
    );
  }

  @override
  Future<void> saveAll(List<ScheduleBlock> blocks) async {
    if (blocks.isEmpty) return;
    await _store.runInTransaction(
      (txn) => txn.upsertRows(
        AppDatabase.scheduleBlocksTable,
        blocks.map((b) => b.toMap()).toList(),
      ),
    );
  }

  @override
  Future<void> replaceScheduleForDate(
    DateTime date,
    List<ScheduleBlock> blocks, {
    bool preserveLocked = true,
  }) async {
    await _store.runInTransaction((txn) async {
      final rows = await txn.fetchRows(AppDatabase.scheduleBlocksTable);
      final existingForDate = rows
          .map(ScheduleBlock.fromMap)
          .where((block) => _overlapsDate(block, date))
          .toList();

      final preservedLockedIds = <String>{};
      final idsToDelete = <String>[];
      for (final block in existingForDate) {
        if (preserveLocked && block.isLocked) {
          preservedLockedIds.add(block.id);
        } else {
          idsToDelete.add(block.id);
        }
      }

      if (idsToDelete.isNotEmpty) {
        await txn.deleteByIds(AppDatabase.scheduleBlocksTable, idsToDelete);
      }

      final toInsert = preserveLocked
          ? blocks.where((b) => !preservedLockedIds.contains(b.id)).toList()
          : blocks;

      if (toInsert.isNotEmpty) {
        await txn.upsertRows(
          AppDatabase.scheduleBlocksTable,
          toInsert.map((b) => b.toMap()).toList(),
        );
      }
    });
  }

  @override
  Future<void> delete(String id) async {
    await _store.deleteById(AppDatabase.scheduleBlocksTable, id);
  }

  @override
  Future<void> deleteAll() async {
    await _store.deleteRows(AppDatabase.scheduleBlocksTable);
  }

  static bool _overlapsDate(ScheduleBlock block, DateTime date) {
    final localDate = date.toLocal();
    final dayStart = DateTime(localDate.year, localDate.month, localDate.day);
    final dayEnd = dayStart.add(const Duration(days: 1));
    final start = block.startTime.toLocal();
    final end = block.endTime.toLocal();

    if (!end.isAfter(start)) {
      return !start.isBefore(dayStart) && start.isBefore(dayEnd);
    }
    return start.isBefore(dayEnd) && end.isAfter(dayStart);
  }
}
