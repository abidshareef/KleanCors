import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import 'app_database.dart';

/// Platform-agnostic collection persistence abstraction used by data
/// repositories.
///
/// Uses SQLite ([SqliteLocalStore]) on native/desktop/test platforms and
/// [SharedPreferences] JSON persistence ([WebLocalStore]) on Flutter Web where
/// `sqflite` is unavailable.
abstract interface class LocalStore {
  /// Returns the default [LocalStore] for the current platform.
  static LocalStore platformDefault({
    AppDatabase? database,
    Future<SharedPreferences> Function()? prefsProvider,
  }) {
    if (kIsWeb) {
      return WebLocalStore(prefsProvider: prefsProvider);
    }
    return SqliteLocalStore(database ?? AppDatabase());
  }

  /// Queries rows in [table] matching all [equals] column predicates.
  Future<List<Map<String, dynamic>>> fetchRows(
    String table, {
    Map<String, Object?> equals = const {},
    String? orderByColumn,
    bool descending = false,
    int? limit,
  });

  /// Returns a single row from [table] matching `id`, or `null`.
  Future<Map<String, dynamic>?> fetchById(String table, String id);

  /// Inserts or replaces a single row in [table].
  Future<void> upsertRow(String table, Map<String, dynamic> row);

  /// Inserts or replaces all [rows] in [table] atomically.
  Future<void> upsertRows(String table, List<Map<String, dynamic>> rows);

  /// Deletes the row in [table] matching `id`.
  Future<void> deleteById(String table, String id);

  /// Deletes all rows in [table] whose `id` is in [ids].
  Future<void> deleteByIds(String table, List<String> ids);

  /// Deletes rows in [table] matching [equals] (or all rows if empty).
  Future<void> deleteRows(
    String table, {
    Map<String, Object?> equals = const {},
  });

  /// Executes [action] inside an atomic transaction.
  Future<T> runInTransaction<T>(Future<T> Function(LocalStore txn) action);
}

final RegExp _identifierPattern = RegExp(r'^[a-z_][a-z0-9_]*$');

String _requireIdentifier(String value) {
  if (!_identifierPattern.hasMatch(value)) {
    throw ArgumentError.value(value, 'identifier', 'Invalid SQL identifier');
  }
  return value;
}

/// Shared SQLite query/write logic operating against any [DatabaseExecutor]
/// ([Database] or [Transaction]).
abstract class _BaseSqliteStore implements LocalStore {
  Future<DatabaseExecutor> get _executor;

  @override
  Future<List<Map<String, dynamic>>> fetchRows(
    String table, {
    Map<String, Object?> equals = const {},
    String? orderByColumn,
    bool descending = false,
    int? limit,
  }) async {
    final safeTable = _requireIdentifier(table);
    final executor = await _executor;

    final whereClauses = <String>[];
    final whereArgs = <Object?>[];
    for (final entry in equals.entries) {
      final col = _requireIdentifier(entry.key);
      if (entry.value == null) {
        whereClauses.add('$col IS NULL');
      } else {
        whereClauses.add('$col = ?');
        whereArgs.add(entry.value);
      }
    }

    final orderBy = orderByColumn == null
        ? null
        : '${_requireIdentifier(orderByColumn)} ${descending ? 'DESC' : 'ASC'}';

    final rows = await executor.query(
      safeTable,
      where: whereClauses.isEmpty ? null : whereClauses.join(' AND '),
      whereArgs: whereArgs.isEmpty ? null : whereArgs,
      orderBy: orderBy,
      limit: limit,
    );
    return rows.map((r) => Map<String, dynamic>.from(r)).toList();
  }

  @override
  Future<Map<String, dynamic>?> fetchById(String table, String id) async {
    final rows = await fetchRows(table, equals: {'id': id}, limit: 1);
    return rows.isEmpty ? null : rows.first;
  }

  @override
  Future<void> upsertRow(String table, Map<String, dynamic> row) async {
    final safeTable = _requireIdentifier(table);
    final executor = await _executor;
    await executor.insert(
      safeTable,
      row,
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<void> upsertRows(
    String table,
    List<Map<String, dynamic>> rows,
  ) async {
    if (rows.isEmpty) return;
    final safeTable = _requireIdentifier(table);
    await _withBatch((batch) {
      for (final row in rows) {
        batch.insert(
          safeTable,
          row,
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }

  @override
  Future<void> deleteById(String table, String id) async {
    await deleteRows(table, equals: {'id': id});
  }

  @override
  Future<void> deleteByIds(String table, List<String> ids) async {
    if (ids.isEmpty) return;
    final safeTable = _requireIdentifier(table);
    await _withBatch((batch) {
      for (final id in ids) {
        batch.delete(safeTable, where: 'id = ?', whereArgs: [id]);
      }
    });
  }

  @override
  Future<void> deleteRows(
    String table, {
    Map<String, Object?> equals = const {},
  }) async {
    final safeTable = _requireIdentifier(table);
    final executor = await _executor;
    if (equals.isEmpty) {
      await executor.delete(safeTable);
      return;
    }

    final whereClauses = <String>[];
    final whereArgs = <Object?>[];
    for (final entry in equals.entries) {
      final col = _requireIdentifier(entry.key);
      if (entry.value == null) {
        whereClauses.add('$col IS NULL');
      } else {
        whereClauses.add('$col = ?');
        whereArgs.add(entry.value);
      }
    }

    await executor.delete(
      safeTable,
      where: whereClauses.join(' AND '),
      whereArgs: whereArgs,
    );
  }

  Future<void> _withBatch(void Function(Batch batch) populate);
}

/// [LocalStore] backed by [AppDatabase] (`sqflite`).
class SqliteLocalStore extends _BaseSqliteStore {
  SqliteLocalStore(this._database);

  final AppDatabase _database;

  @override
  Future<DatabaseExecutor> get _executor => _database.database;

  @override
  Future<void> _withBatch(void Function(Batch batch) populate) async {
    await _database.transaction((txn) async {
      final batch = txn.batch();
      populate(batch);
      await batch.commit(noResult: true);
    });
  }

  @override
  Future<T> runInTransaction<T>(
    Future<T> Function(LocalStore txn) action,
  ) {
    return _database.transaction((txn) => action(_SqliteTxnStore(txn)));
  }
}

class _SqliteTxnStore extends _BaseSqliteStore {
  _SqliteTxnStore(this._txn);

  final Transaction _txn;

  @override
  Future<DatabaseExecutor> get _executor => Future.value(_txn);

  @override
  Future<void> _withBatch(void Function(Batch batch) populate) async {
    final batch = _txn.batch();
    populate(batch);
    await batch.commit(noResult: true);
  }

  @override
  Future<T> runInTransaction<T>(Future<T> Function(LocalStore txn) action) {
    // Already inside a SQLite transaction.
    return action(this);
  }
}

/// [LocalStore] backed by [SharedPreferences] JSON arrays for Flutter Web.
class WebLocalStore implements LocalStore {
  WebLocalStore({Future<SharedPreferences> Function()? prefsProvider})
      : _prefsProvider = prefsProvider ?? SharedPreferences.getInstance;

  static const String _keyPrefix = 'klean_cors_table_';

  final Future<SharedPreferences> Function() _prefsProvider;
  Future<void> _writeLock = Future<void>.value();

  Future<T> _synchronized<T>(Future<T> Function() fn) {
    final previous = _writeLock;
    final completer = Completer<void>();
    _writeLock = completer.future;
    return previous.then((_) => fn()).whenComplete(completer.complete);
  }

  Future<List<Map<String, dynamic>>> _readTable(
    SharedPreferences prefs,
    String table,
  ) async {
    final raw = prefs.getString('$_keyPrefix$table');
    if (raw == null || raw.isEmpty) return [];
    final decoded = jsonDecode(raw);
    if (decoded is! List) return [];
    return decoded
        .whereType<Map>()
        .map((row) => Map<String, dynamic>.from(row))
        .toList();
  }

  Future<void> _writeTable(
    SharedPreferences prefs,
    String table,
    List<Map<String, dynamic>> rows,
  ) async {
    await prefs.setString('$_keyPrefix$table', jsonEncode(rows));
  }

  @override
  Future<List<Map<String, dynamic>>> fetchRows(
    String table, {
    Map<String, Object?> equals = const {},
    String? orderByColumn,
    bool descending = false,
    int? limit,
  }) async {
    final prefs = await _prefsProvider();
    final rows = await _readTable(prefs, table);
    return _queryInMemory(
      rows,
      equals: equals,
      orderByColumn: orderByColumn,
      descending: descending,
      limit: limit,
    );
  }

  @override
  Future<Map<String, dynamic>?> fetchById(String table, String id) async {
    final rows = await fetchRows(table, equals: {'id': id}, limit: 1);
    return rows.isEmpty ? null : rows.first;
  }

  @override
  Future<void> upsertRow(String table, Map<String, dynamic> row) =>
      upsertRows(table, [row]);

  @override
  Future<void> upsertRows(
    String table,
    List<Map<String, dynamic>> rows,
  ) async {
    if (rows.isEmpty) return;
    await _synchronized(() async {
      final prefs = await _prefsProvider();
      final existing = await _readTable(prefs, table);
      final updated = _applyUpserts(existing, rows);
      await _writeTable(prefs, table, updated);
    });
  }

  @override
  Future<void> deleteById(String table, String id) => deleteByIds(table, [id]);

  @override
  Future<void> deleteByIds(String table, List<String> ids) async {
    if (ids.isEmpty) return;
    await _synchronized(() async {
      final prefs = await _prefsProvider();
      final idSet = ids.toSet();
      final existing = await _readTable(prefs, table);
      existing.removeWhere((row) => idSet.contains(row['id']));
      await _writeTable(prefs, table, existing);
    });
  }

  @override
  Future<void> deleteRows(
    String table, {
    Map<String, Object?> equals = const {},
  }) async {
    await _synchronized(() async {
      final prefs = await _prefsProvider();
      if (equals.isEmpty) {
        await _writeTable(prefs, table, const []);
        return;
      }
      final existing = await _readTable(prefs, table);
      existing.removeWhere((row) => _matches(row, equals));
      await _writeTable(prefs, table, existing);
    });
  }

  @override
  Future<T> runInTransaction<T>(Future<T> Function(LocalStore txn) action) {
    return _synchronized(() async {
      final prefs = await _prefsProvider();
      final txnStore = _WebTxnStore(this, prefs);
      final result = await action(txnStore);
      await txnStore.commit();
      return result;
    });
  }

  static bool _matches(Map<String, dynamic> row, Map<String, Object?> equals) {
    for (final entry in equals.entries) {
      if (row[entry.key] != entry.value) return false;
    }
    return true;
  }

  static List<Map<String, dynamic>> _applyUpserts(
    List<Map<String, dynamic>> existing,
    List<Map<String, dynamic>> incoming,
  ) {
    final byId = <Object?, Map<String, dynamic>>{
      for (final row in existing) row['id']: Map<String, dynamic>.from(row),
    };
    for (final row in incoming) {
      byId[row['id']] = Map<String, dynamic>.from(row);
    }
    return byId.values.toList();
  }

  static List<Map<String, dynamic>> _queryInMemory(
    List<Map<String, dynamic>> rows, {
    Map<String, Object?> equals = const {},
    String? orderByColumn,
    bool descending = false,
    int? limit,
  }) {
    final filtered = rows
        .where((row) => _matches(row, equals))
        .map((row) => Map<String, dynamic>.from(row))
        .toList();

    if (orderByColumn != null) {
      filtered.sort((a, b) {
        final cmp = _compareValues(a[orderByColumn], b[orderByColumn]);
        return descending ? -cmp : cmp;
      });
    }

    if (limit != null && filtered.length > limit) {
      return filtered.sublist(0, limit);
    }
    return filtered;
  }

  static int _compareValues(Object? a, Object? b) {
    if (a == null && b == null) return 0;
    if (a == null) return -1;
    if (b == null) return 1;
    if (a is Comparable && b is Comparable && a.runtimeType == b.runtimeType) {
      return a.compareTo(b);
    }
    return a.toString().compareTo(b.toString());
  }
}

class _WebTxnStore implements LocalStore {
  _WebTxnStore(this._parent, this._prefs);

  final WebLocalStore _parent;
  final SharedPreferences _prefs;
  final Map<String, List<Map<String, dynamic>>> _staged = {};
  final Set<String> _dirtyTables = {};

  Future<List<Map<String, dynamic>>> _table(String table) async {
    final cached = _staged[table];
    if (cached != null) return cached;
    final loaded = await _parent._readTable(_prefs, table);
    _staged[table] = loaded;
    return loaded;
  }

  Future<void> commit() async {
    for (final table in _dirtyTables) {
      await _parent._writeTable(_prefs, table, _staged[table] ?? const []);
    }
  }

  @override
  Future<List<Map<String, dynamic>>> fetchRows(
    String table, {
    Map<String, Object?> equals = const {},
    String? orderByColumn,
    bool descending = false,
    int? limit,
  }) async {
    final rows = await _table(table);
    return WebLocalStore._queryInMemory(
      rows,
      equals: equals,
      orderByColumn: orderByColumn,
      descending: descending,
      limit: limit,
    );
  }

  @override
  Future<Map<String, dynamic>?> fetchById(String table, String id) async {
    final rows = await fetchRows(table, equals: {'id': id}, limit: 1);
    return rows.isEmpty ? null : rows.first;
  }

  @override
  Future<void> upsertRow(String table, Map<String, dynamic> row) =>
      upsertRows(table, [row]);

  @override
  Future<void> upsertRows(
    String table,
    List<Map<String, dynamic>> rows,
  ) async {
    if (rows.isEmpty) return;
    final existing = await _table(table);
    _staged[table] = WebLocalStore._applyUpserts(existing, rows);
    _dirtyTables.add(table);
  }

  @override
  Future<void> deleteById(String table, String id) => deleteByIds(table, [id]);

  @override
  Future<void> deleteByIds(String table, List<String> ids) async {
    if (ids.isEmpty) return;
    final idSet = ids.toSet();
    final existing = await _table(table);
    existing.removeWhere((row) => idSet.contains(row['id']));
    _dirtyTables.add(table);
  }

  @override
  Future<void> deleteRows(
    String table, {
    Map<String, Object?> equals = const {},
  }) async {
    if (equals.isEmpty) {
      _staged[table] = [];
      _dirtyTables.add(table);
      return;
    }
    final existing = await _table(table);
    existing.removeWhere((row) => WebLocalStore._matches(row, equals));
    _dirtyTables.add(table);
  }

  @override
  Future<T> runInTransaction<T>(Future<T> Function(LocalStore txn) action) {
    return action(this);
  }
}
