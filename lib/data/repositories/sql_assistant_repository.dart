import '../../domain/models/assistant_message.dart';
import '../../domain/repositories/assistant_repository.dart';
import '../local/app_database.dart';
import '../local/local_store.dart';

/// Persistent [AssistantRepository] backed by SQLite on native/desktop and
/// [SharedPreferences] on Web via [LocalStore].
class SqlAssistantRepository implements AssistantRepository {
  SqlAssistantRepository({
    LocalStore? store,
    AppDatabase? database,
  }) : _store = store ??
            (database != null
                ? SqliteLocalStore(database)
                : LocalStore.platformDefault());

  final LocalStore _store;

  @override
  Future<List<AssistantMessage>> getMessages({int? limit}) async {
    if (limit != null && limit <= 0) return const [];
    if (limit != null) {
      final rows = await _store.fetchRows(
        AppDatabase.assistantMessagesTable,
        orderByColumn: 'created_at',
        descending: true,
        limit: limit,
      );
      return rows.reversed.map(AssistantMessage.fromMap).toList();
    }
    final rows = await _store.fetchRows(
      AppDatabase.assistantMessagesTable,
      orderByColumn: 'created_at',
    );
    return rows.map(AssistantMessage.fromMap).toList();
  }

  @override
  Future<void> saveMessage(AssistantMessage message) async {
    await _store.runInTransaction(
      (txn) => txn.upsertRow(
        AppDatabase.assistantMessagesTable,
        message.toMap(),
      ),
    );
  }

  @override
  Future<void> clearHistory() async {
    await _store.deleteRows(AppDatabase.assistantMessagesTable);
  }
}
