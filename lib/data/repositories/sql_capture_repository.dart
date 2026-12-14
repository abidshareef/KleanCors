import '../../domain/models/capture_record.dart';
import '../../domain/repositories/capture_repository.dart';
import '../local/app_database.dart';
import '../local/local_store.dart';

/// Persistent [CaptureRepository] backed by SQLite on native/desktop and
/// [SharedPreferences] on Web via [LocalStore].
class SqlCaptureRepository implements CaptureRepository {
  SqlCaptureRepository({
    LocalStore? store,
    AppDatabase? database,
  }) : _store = store ??
            (database != null
                ? SqliteLocalStore(database)
                : LocalStore.platformDefault());

  final LocalStore _store;

  @override
  Future<List<CaptureRecord>> getAll({CaptureProcessingStatus? status}) async {
    final rows = await _store.fetchRows(
      AppDatabase.capturesTable,
      equals: {
        if (status != null) 'processing_status': status.name,
      },
      orderByColumn: 'created_at',
      descending: true,
    );
    return rows.map(CaptureRecord.fromMap).toList();
  }

  @override
  Future<CaptureRecord?> getById(String id) async {
    final row = await _store.fetchById(AppDatabase.capturesTable, id);
    return row == null ? null : CaptureRecord.fromMap(row);
  }

  @override
  Future<void> save(CaptureRecord record) async {
    await _store.runInTransaction(
      (txn) => txn.upsertRow(AppDatabase.capturesTable, record.toMap()),
    );
  }

  @override
  Future<void> updateStatus(
    String id,
    CaptureProcessingStatus status, {
    String? extractedText,
    String? errorMessage,
  }) async {
    await _store.runInTransaction((txn) async {
      final row = await txn.fetchById(AppDatabase.capturesTable, id);
      if (row == null) return;
      final existing = CaptureRecord.fromMap(row);
      final updated = existing.copyWith(
        processingStatus: status,
        extractedText: extractedText ?? existing.extractedText,
        errorMessage: status == CaptureProcessingStatus.failed
            ? (errorMessage ?? existing.errorMessage)
            : errorMessage,
      );
      await txn.upsertRow(AppDatabase.capturesTable, updated.toMap());
    });
  }

  @override
  Future<void> delete(String id) async {
    await _store.deleteById(AppDatabase.capturesTable, id);
  }

  @override
  Future<void> deleteAll() async {
    await _store.deleteRows(AppDatabase.capturesTable);
  }
}
