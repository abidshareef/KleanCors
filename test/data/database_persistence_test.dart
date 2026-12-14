import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:klean_cors/data/local/app_database.dart';
import 'package:klean_cors/data/local/local_store.dart';
import 'package:klean_cors/data/repositories/prefs_preferences_repository.dart';
import 'package:klean_cors/data/repositories/sql_assistant_repository.dart';
import 'package:klean_cors/data/repositories/sql_capture_repository.dart';
import 'package:klean_cors/data/repositories/sql_schedule_repository.dart';
import 'package:klean_cors/data/repositories/sql_task_repository.dart';
import 'package:klean_cors/domain/models/assistant_message.dart';
import 'package:klean_cors/domain/models/capture_record.dart';
import 'package:klean_cors/domain/models/schedule_block.dart';
import 'package:klean_cors/domain/models/task_item.dart';
import 'package:klean_cors/domain/models/user_preferences.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  late Directory tempDir;
  late String dbPath;
  late AppDatabase appDatabase;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('klean_cors_db_test_');
    dbPath = p.join(tempDir.path, 'klean_cors_test.db');
    appDatabase = AppDatabase(dbPath: dbPath, databaseFactory: databaseFactoryFfi);
  });

  tearDown(() async {
    await appDatabase.close();
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  group('TaskItem & CaptureRecord copyWith null-clearing', () {
    test('TaskItem.copyWith clears nullable fields when passed null', () {
      final now = DateTime(2026, 12, 14, 10, 0);
      final task = TaskItem(
        id: 't1',
        title: 'Write report',
        description: 'Draft section 1',
        deadline: DateTime(2026, 12, 15, 17, 0),
        priority: TaskPriority.high,
        category: TaskCategory.work,
        status: TaskStatus.completed,
        estimatedMinutes: 45,
        nextSteps: const ['Outline', 'Write'],
        sourceCaptureId: 'cap-1',
        reminderMinutesBefore: 30,
        createdAt: now,
        updatedAt: now,
        completedAt: now,
      );

      final cleared = task.copyWith(
        deadline: null,
        sourceCaptureId: null,
        reminderMinutesBefore: null,
        completedAt: null,
      );

      expect(cleared.deadline, isNull);
      expect(cleared.sourceCaptureId, isNull);
      expect(cleared.reminderMinutesBefore, isNull);
      expect(cleared.completedAt, isNull);
      expect(cleared.title, 'Write report');
      expect(cleared.nextSteps, ['Outline', 'Write']);
    });

    test('CaptureRecord.copyWith clears nullable fields when passed null', () {
      final now = DateTime(2026, 12, 14, 10, 0);
      final capture = CaptureRecord(
        id: 'c1',
        captureType: CaptureType.image,
        rawContent: 'Raw',
        imagePath: '/tmp/img.png',
        extractedText: 'OCR text',
        processingStatus: CaptureProcessingStatus.failed,
        errorMessage: 'Network error',
        createdAt: now,
      );

      final cleared = capture.copyWith(
        imagePath: null,
        extractedText: null,
        errorMessage: null,
        processingStatus: CaptureProcessingStatus.parsed,
      );

      expect(cleared.imagePath, isNull);
      expect(cleared.extractedText, isNull);
      expect(cleared.errorMessage, isNull);
      expect(cleared.processingStatus, CaptureProcessingStatus.parsed);
    });
  });

  group('AppDatabase & SQLite repositories persistence', () {
    test('creates expected schema tables and indexes', () async {
      final db = await appDatabase.database;
      final tables = await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'table'",
      );
      final tableNames = tables.map((r) => r['name'] as String).toSet();

      expect(
        tableNames,
        containsAll([
          AppDatabase.tasksTable,
          AppDatabase.capturesTable,
          AppDatabase.scheduleBlocksTable,
          AppDatabase.assistantMessagesTable,
        ]),
      );

      final indexes = await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'index'",
      );
      final indexNames = indexes.map((r) => r['name'] as String).toSet();
      expect(
        indexNames,
        containsAll([
          'idx_tasks_deadline',
          'idx_tasks_status',
          'idx_tasks_source_capture_id',
          'idx_captures_processing_status',
          'idx_captures_created_at',
          'idx_schedule_blocks_start_time',
          'idx_schedule_blocks_task_id',
          'idx_assistant_messages_created_at',
        ]),
      );
    });

    test('SqlTaskRepository CRUD, batch save, status toggle, and restart persistence',
        () async {
      final repo = SqlTaskRepository(database: appDatabase);
      final base = DateTime(2026, 12, 14, 9, 0);

      final t1 = TaskItem(
        id: 'task-1',
        title: 'ML Assignment',
        description: 'Submit PDF',
        deadline: DateTime(2026, 12, 18, 17, 0),
        priority: TaskPriority.high,
        category: TaskCategory.academic,
        estimatedMinutes: 90,
        nextSteps: const ['Train model', 'Export report'],
        sourceCaptureId: 'cap-1',
        reminderMinutesBefore: 60,
        createdAt: base,
        updatedAt: base,
      );
      final t2 = TaskItem(
        id: 'task-2',
        title: 'Buy groceries',
        priority: TaskPriority.low,
        category: TaskCategory.personal,
        estimatedMinutes: 30,
        createdAt: base.add(const Duration(minutes: 5)),
        updatedAt: base.add(const Duration(minutes: 5)),
      );
      final t3 = TaskItem(
        id: 'task-3',
        title: 'Sprint review',
        deadline: DateTime(2026, 12, 15, 11, 0),
        priority: TaskPriority.medium,
        category: TaskCategory.work,
        estimatedMinutes: 45,
        sourceCaptureId: 'cap-1',
        createdAt: base.add(const Duration(minutes: 10)),
        updatedAt: base.add(const Duration(minutes: 10)),
      );

      await repo.saveAll([t1, t2]);
      await repo.save(t3);

      // Ordered by deadline asc (nulls last): t3 (Dec 15), t1 (Dec 18), t2 (null)
      final all = await repo.getAll();
      expect(all.map((t) => t.id), ['task-3', 'task-1', 'task-2']);
      expect(
        (await repo.getAll(category: TaskCategory.academic))
            .map((t) => t.id),
        ['task-1'],
      );
      expect(
        (await repo.getByCaptureId('cap-1')).map((t) => t.id),
        ['task-1', 'task-3'],
      );

      // Update status to completed, then back to pending (clears completedAt).
      final doneAt = DateTime(2026, 12, 14, 12, 0);
      await repo.updateStatus('task-1', TaskStatus.completed, completedAt: doneAt);
      final completedTask = await repo.getById('task-1');
      expect(completedTask, isNotNull);
      expect(completedTask!.status, TaskStatus.completed);
      expect(completedTask.completedAt, doneAt);

      await repo.updateStatus('task-1', TaskStatus.pending);
      final reopened = await repo.getById('task-1');
      expect(reopened!.status, TaskStatus.pending);
      expect(reopened.completedAt, isNull);

      // Close DB and re-open at the same path to prove persistence across restarts.
      await appDatabase.close();
      final reopenedDb =
          AppDatabase(dbPath: dbPath, databaseFactory: databaseFactoryFfi);
      final reopenedRepo = SqlTaskRepository(database: reopenedDb);
      try {
        final persisted = await reopenedRepo.getAll();
        expect(persisted.length, 3);
        final persistedT1 = await reopenedRepo.getById('task-1');
        expect(persistedT1, isNotNull);
        expect(persistedT1!.nextSteps, ['Train model', 'Export report']);
        expect(persistedT1.reminderMinutesBefore, 60);

        await reopenedRepo.delete('task-2');
        expect(await reopenedRepo.getById('task-2'), isNull);
        await reopenedRepo.deleteAll();
        expect(await reopenedRepo.getAll(), isEmpty);
      } finally {
        await reopenedDb.close();
      }
    });

    test('SqlCaptureRepository CRUD, status update, and persistence across restart',
        () async {
      final repo = SqlCaptureRepository(database: appDatabase);
      final now = DateTime(2026, 12, 14, 9, 30);

      final c1 = CaptureRecord(
        id: 'cap-1',
        captureType: CaptureType.text,
        rawContent: 'Submit lab report Friday',
        processingStatus: CaptureProcessingStatus.pending,
        createdAt: now,
      );
      final c2 = CaptureRecord(
        id: 'cap-2',
        captureType: CaptureType.image,
        rawContent: 'Whiteboard photo',
        imagePath: '/cache/img.jpg',
        processingStatus: CaptureProcessingStatus.failed,
        errorMessage: 'OCR timeout',
        createdAt: now.add(const Duration(minutes: 2)),
      );

      await repo.save(c1);
      await repo.save(c2);

      await repo.updateStatus(
        'cap-2',
        CaptureProcessingStatus.parsed,
        extractedText: 'Read chapter 4',
        errorMessage: null,
      );

      await appDatabase.close();
      final reopenedDb =
          AppDatabase(dbPath: dbPath, databaseFactory: databaseFactoryFfi);
      final reopenedRepo = SqlCaptureRepository(database: reopenedDb);
      try {
        final all = await reopenedRepo.getAll();
        expect(all.map((c) => c.id), ['cap-2', 'cap-1']); // descending createdAt
        final updated = await reopenedRepo.getById('cap-2');
        expect(updated!.processingStatus, CaptureProcessingStatus.parsed);
        expect(updated.extractedText, 'Read chapter 4');
        expect(updated.errorMessage, isNull);

        expect(
          (await reopenedRepo.getAll(status: CaptureProcessingStatus.pending))
              .map((c) => c.id),
          ['cap-1'],
        );

        await reopenedRepo.delete('cap-1');
        expect((await reopenedRepo.getAll()).length, 1);
        await reopenedRepo.deleteAll();
        expect(await reopenedRepo.getAll(), isEmpty);
      } finally {
        await reopenedDb.close();
      }
    });

    test('SqlScheduleRepository replaceScheduleForDate preserves locked blocks and persists',
        () async {
      final repo = SqlScheduleRepository(database: appDatabase);
      final day = DateTime(2026, 12, 15);
      final otherDay = DateTime(2026, 12, 16);

      final lockedBlock = ScheduleBlock(
        id: 'blk-locked',
        taskId: 't-locked',
        title: 'Locked Meeting Prep',
        category: TaskCategory.work,
        priority: TaskPriority.high,
        startTime: DateTime(2026, 12, 15, 9, 0),
        endTime: DateTime(2026, 12, 15, 10, 0),
        score: 90,
        isLocked: true,
      );
      final unlockedBlock = ScheduleBlock(
        id: 'blk-old',
        taskId: 't-old',
        title: 'Old Block',
        startTime: DateTime(2026, 12, 15, 11, 0),
        endTime: DateTime(2026, 12, 15, 11, 45),
        score: 50,
        isLocked: false,
      );
      final otherDayBlock = ScheduleBlock(
        id: 'blk-other',
        taskId: 't-other',
        title: 'Next Day Task',
        startTime: DateTime(2026, 12, 16, 9, 0),
        endTime: DateTime(2026, 12, 16, 9, 30),
      );

      await repo.saveAll([lockedBlock, unlockedBlock, otherDayBlock]);

      final newBlock = ScheduleBlock(
        id: 'blk-new',
        taskId: 't-new',
        title: 'New Focus Block',
        startTime: DateTime(2026, 12, 15, 10, 15),
        endTime: DateTime(2026, 12, 15, 11, 0),
        score: 85,
      );

      // Even if incoming list also mentions lockedBlock id, preserveLocked keeps
      // existing locked row and replaces unlocked row without touching otherDay.
      await repo.replaceScheduleForDate(
        day,
        [lockedBlock.copyWith(title: 'Should Not Overwrite'), newBlock],
        preserveLocked: true,
      );

      await appDatabase.close();
      final reopenedDb =
          AppDatabase(dbPath: dbPath, databaseFactory: databaseFactoryFfi);
      final reopenedRepo = SqlScheduleRepository(database: reopenedDb);
      try {
        final dayBlocks = await reopenedRepo.getForDate(day);
        expect(dayBlocks.map((b) => b.id), ['blk-locked', 'blk-new']);
        expect(dayBlocks.first.title, 'Locked Meeting Prep');

        final nextDayBlocks = await reopenedRepo.getForDate(otherDay);
        expect(nextDayBlocks.map((b) => b.id), ['blk-other']);

        // Clearing with preserveLocked: false removes locked blocks too.
        await reopenedRepo.replaceScheduleForDate(
          day,
          const [],
          preserveLocked: false,
        );
        expect(await reopenedRepo.getForDate(day), isEmpty);
        expect((await reopenedRepo.getForDate(otherDay)).length, 1);
      } finally {
        await reopenedDb.close();
      }
    });

    test('SqlAssistantRepository saves, limits chronologically, persists, and clears',
        () async {
      final repo = SqlAssistantRepository(database: appDatabase);
      final base = DateTime(2026, 12, 14, 14, 0);

      for (var i = 0; i < 4; i++) {
        await repo.saveMessage(
          AssistantMessage(
            id: 'msg-$i',
            role: i.isEven ? MessageRole.user : MessageRole.assistant,
            content: 'Message $i',
            citedTaskIds: i.isOdd ? ['task-$i'] : const [],
            createdAt: base.add(Duration(minutes: i)),
          ),
        );
      }

      await appDatabase.close();
      final reopenedDb =
          AppDatabase(dbPath: dbPath, databaseFactory: databaseFactoryFfi);
      final reopenedRepo = SqlAssistantRepository(database: reopenedDb);
      try {
        final all = await reopenedRepo.getMessages();
        expect(all.map((m) => m.id), ['msg-0', 'msg-1', 'msg-2', 'msg-3']);
        expect(all[1].citedTaskIds, ['task-1']);

        final lastTwo = await reopenedRepo.getMessages(limit: 2);
        expect(lastTwo.map((m) => m.id), ['msg-2', 'msg-3']);
        expect(await reopenedRepo.getMessages(limit: 0), isEmpty);

        await reopenedRepo.clearHistory();
        expect(await reopenedRepo.getMessages(), isEmpty);
      } finally {
        await reopenedDb.close();
      }
    });

    test('SqliteLocalStore rejects invalid SQL table/column identifiers', () async {
      final store = SqliteLocalStore(appDatabase);
      await expectLater(
        store.fetchRows('tasks; DROP TABLE tasks;'),
        throwsArgumentError,
      );
      await expectLater(
        store.fetchRows('tasks', orderByColumn: 'created_at; --'),
        throwsArgumentError,
      );
    });
  });

  group('PrefsPreferencesRepository', () {
    test('loads defaults, persists updates, handles malformed JSON, and resets',
        () async {
      SharedPreferences.setMockInitialValues({});
      final repo = PrefsPreferencesRepository(
        prefsProvider: SharedPreferences.getInstance,
      );

      final initial = await repo.load();
      expect(initial.displayName, 'Alex');
      expect(initial.themePreference, AppThemePreference.system);
      expect(initial.workingStartMinutes, 540);
      expect(initial.workingEndMinutes, 1080);

      final updated = initial.copyWith(
        displayName: 'Sam',
        themePreference: AppThemePreference.dark,
        workingStartMinutes: 480,
        workingEndMinutes: 1020,
        breakMinutes: 10,
        focusSessionMinutes: 45,
        remindersEnabled: false,
        defaultReminderMinutesBefore: 30,
        preferredCategories: const [TaskCategory.academic, TaskCategory.work],
      );
      await repo.save(updated);

      final reloaded = await repo.load();
      expect(reloaded, updated);

      await repo.reset();
      final afterReset = await repo.load();
      expect(afterReset, UserPreferences());

      // Malformed JSON should fall back to defaults rather than crashing.
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('klean_cors_user_preferences', '{broken json');
      final fallback = await repo.load();
      expect(fallback, UserPreferences());
    });
  });
}
