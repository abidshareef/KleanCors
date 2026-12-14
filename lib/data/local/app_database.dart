import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// SQLite database manager for Klean Cors offline-first persistence.
///
/// On Flutter Web (`kIsWeb`), `sqflite` is unavailable; use `LocalStore`
/// (`local_store.dart`) to automatically route to `SharedPreferences` on Web
/// and [AppDatabase] on native/desktop/test targets.
class AppDatabase {
  AppDatabase({
    this.dbPath,
    this.databaseFactory,
  });

  static const String databaseName = 'klean_cors.db';
  static const int databaseVersion = 1;

  static const String tasksTable = 'tasks';
  static const String capturesTable = 'captures';
  static const String scheduleBlocksTable = 'schedule_blocks';
  static const String assistantMessagesTable = 'assistant_messages';

  final String? dbPath;
  final DatabaseFactory? databaseFactory;

  Database? _database;
  Future<Database>? _opening;

  /// Opens (if needed) and returns the initialized SQLite [Database].
  Future<Database> get database {
    final existing = _database;
    if (existing != null && existing.isOpen) {
      return Future.value(existing);
    }
    return _opening ??= _open().whenComplete(() => _opening = null);
  }

  Future<Database> _open() async {
    final resolvedPath = dbPath ?? p.join(await getDatabasesPath(), databaseName);
    final customFactory = databaseFactory;
    final db = customFactory != null
        ? await customFactory.openDatabase(
            resolvedPath,
            options: OpenDatabaseOptions(
              version: databaseVersion,
              onCreate: _onCreate,
              onUpgrade: _onUpgrade,
            ),
          )
        : await openDatabase(
            resolvedPath,
            version: databaseVersion,
            onCreate: _onCreate,
            onUpgrade: _onUpgrade,
          );
    _database = db;
    return db;
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE $tasksTable (
        id TEXT PRIMARY KEY,
        title TEXT NOT NULL,
        description TEXT NOT NULL DEFAULT '',
        deadline TEXT,
        priority TEXT NOT NULL,
        category TEXT NOT NULL,
        status TEXT NOT NULL,
        estimated_minutes INTEGER NOT NULL,
        next_steps TEXT NOT NULL DEFAULT '[]',
        source_capture_id TEXT,
        reminder_minutes_before INTEGER,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        completed_at TEXT
      )
    ''');
    await db.execute(
      'CREATE INDEX idx_tasks_deadline ON $tasksTable (deadline)',
    );
    await db.execute(
      'CREATE INDEX idx_tasks_status ON $tasksTable (status)',
    );
    await db.execute(
      'CREATE INDEX idx_tasks_source_capture_id ON $tasksTable (source_capture_id)',
    );

    await db.execute('''
      CREATE TABLE $capturesTable (
        id TEXT PRIMARY KEY,
        capture_type TEXT NOT NULL,
        raw_content TEXT NOT NULL,
        image_path TEXT,
        extracted_text TEXT,
        processing_status TEXT NOT NULL,
        error_message TEXT,
        created_at TEXT NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX idx_captures_processing_status ON $capturesTable (processing_status)',
    );
    await db.execute(
      'CREATE INDEX idx_captures_created_at ON $capturesTable (created_at)',
    );

    await db.execute('''
      CREATE TABLE $scheduleBlocksTable (
        id TEXT PRIMARY KEY,
        task_id TEXT NOT NULL,
        title TEXT NOT NULL,
        category TEXT NOT NULL,
        priority TEXT NOT NULL,
        start_time TEXT NOT NULL,
        end_time TEXT NOT NULL,
        score REAL NOT NULL,
        is_completed INTEGER NOT NULL DEFAULT 0,
        is_locked INTEGER NOT NULL DEFAULT 0
      )
    ''');
    await db.execute(
      'CREATE INDEX idx_schedule_blocks_start_time ON $scheduleBlocksTable (start_time)',
    );
    await db.execute(
      'CREATE INDEX idx_schedule_blocks_task_id ON $scheduleBlocksTable (task_id)',
    );

    await db.execute('''
      CREATE TABLE $assistantMessagesTable (
        id TEXT PRIMARY KEY,
        role TEXT NOT NULL,
        content TEXT NOT NULL,
        cited_task_ids TEXT NOT NULL DEFAULT '[]',
        created_at TEXT NOT NULL,
        is_error INTEGER NOT NULL DEFAULT 0
      )
    ''');
    await db.execute(
      'CREATE INDEX idx_assistant_messages_created_at ON $assistantMessagesTable (created_at)',
    );
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    // Version 1 is the initial schema; future migrations go here.
  }

  /// Executes [action] inside an atomic SQLite transaction.
  Future<T> transaction<T>(Future<T> Function(Transaction txn) action) async {
    final db = await database;
    return db.transaction(action);
  }

  /// Closes the underlying SQLite database connection if open.
  Future<void> close() async {
    final db = _database;
    _database = null;
    if (db != null && db.isOpen) {
      await db.close();
    }
  }
}
