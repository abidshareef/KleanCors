import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:klean_cors/core/config/app_config.dart';
import 'package:klean_cors/domain/models/schedule_block.dart';
import 'package:klean_cors/domain/models/task_item.dart';
import 'package:klean_cors/domain/models/user_preferences.dart';
import 'package:klean_cors/services/ai/assistant_service.dart';
import 'package:klean_cors/services/ai/gemini_client.dart';

void main() {
  final now = DateTime(2026, 12, 14, 10, 0);
  const unconfigured = ApiConfig(apiKey: '', model: 'gemini-2.5-flash');
  const configured = ApiConfig(
    apiKey: 'AIzaSyAssistantTestKey123456',
    model: 'gemini-2.5-flash',
  );

  final overdueTask = TaskItem(
    id: 'task-overdue',
    title: 'Submit OS lab report',
    deadline: DateTime(2026, 12, 13, 17, 0),
    priority: TaskPriority.high,
    category: TaskCategory.academic,
    estimatedMinutes: 60,
    createdAt: now,
    updatedAt: now,
  );

  final todayTask = TaskItem(
    id: 'task-today',
    title: 'Review database slides',
    deadline: DateTime(2026, 12, 14, 17, 0),
    priority: TaskPriority.high,
    category: TaskCategory.academic,
    estimatedMinutes: 45,
    createdAt: now,
    updatedAt: now,
  );

  final upcomingTask = TaskItem(
    id: 'task-upcoming',
    title: 'Prepare ML presentation',
    deadline: DateTime(2026, 12, 18, 17, 0),
    priority: TaskPriority.medium,
    category: TaskCategory.academic,
    estimatedMinutes: 90,
    createdAt: now,
    updatedAt: now,
  );

  final completedTask = TaskItem(
    id: 'task-done',
    title: 'Email lab TA',
    deadline: DateTime(2026, 12, 14, 9, 0),
    priority: TaskPriority.low,
    category: TaskCategory.academic,
    status: TaskStatus.completed,
    estimatedMinutes: 15,
    createdAt: now,
    updatedAt: now,
    completedAt: now,
  );

  final tasks = [overdueTask, todayTask, upcomingTask, completedTask];

  final todayBlocks = [
    ScheduleBlock(
      id: 'blk-1',
      taskId: todayTask.id,
      title: todayTask.title,
      category: todayTask.category,
      priority: todayTask.priority,
      startTime: DateTime(2026, 12, 14, 10, 30),
      endTime: DateTime(2026, 12, 14, 11, 15),
      score: 91.5,
    ),
  ];

  final prefs = UserPreferences(
    workingStartMinutes: 9 * 60,
    workingEndMinutes: 17 * 60,
    breakMinutes: 15,
    focusSessionMinutes: 25,
  );

  String geminiEnvelope(Object payload) {
    return jsonEncode({
      'candidates': [
        {
          'content': {
            'parts': [
              {'text': jsonEncode(payload)},
            ],
          },
        },
      ],
    });
  }

  group('AssistantService', () {
    test('strips hallucinated citedTaskIds on cloud responses and sends real context',
        () async {
      late Map<String, dynamic> sentBody;
      final mockHttp = MockClient((request) async {
        sentBody = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response(
          geminiEnvelope({
            'answer':
                'Prioritize Submit OS lab report first, then Review database slides.',
            'citedTaskIds': [
              'task-overdue',
              'hallucinated-id-999',
              'fake-task-xyz',
            ],
          }),
          200,
        );
      });

      final service = AssistantService(
        geminiClient: GeminiClient(
          httpClient: mockHttp,
          initialRetryDelay: Duration.zero,
        ),
      );

      final reply = await service.answerQuestion(
        question: 'What should I complete today?',
        tasks: tasks,
        todaySchedule: todayBlocks,
        preferences: prefs,
        now: now,
        config: configured,
      );

      expect(reply.usedCloudAi, isTrue);
      expect(reply.citedTaskIds, contains('task-overdue'));
      expect(reply.citedTaskIds, contains('task-today'));
      expect(reply.citedTaskIds, isNot(contains('hallucinated-id-999')));
      expect(reply.citedTaskIds, isNot(contains('fake-task-xyz')));

      final userPrompt =
          ((sentBody['contents'] as List).first as Map)['parts'][0]['text']
              as String;
      expect(userPrompt, contains('Submit OS lab report'));
      expect(userPrompt, contains('Review database slides'));
    });

    test('falls back to grounded offline responder on network error', () async {
      final mockHttp = MockClient((_) async {
        throw const SocketException('Offline');
      });

      final service = AssistantService(
        geminiClient: GeminiClient(
          httpClient: mockHttp,
          maxRetries: 0,
          initialRetryDelay: Duration.zero,
        ),
      );

      final reply = await service.answerQuestion(
        question: 'What should I complete today?',
        tasks: tasks,
        todaySchedule: todayBlocks,
        preferences: prefs,
        now: now,
        config: configured,
      );

      expect(reply.usedCloudAi, isFalse);
      expect(reply.content, contains('Review database slides'));
      expect(reply.providerNote, contains('grounded offline assistant'));
    });

    test('answers deterministic offline queries strictly from real tasks',
        () async {
      final service = AssistantService(
        geminiClient: GeminiClient(
          httpClient: MockClient((_) async => http.Response('{}', 500)),
        ),
      );

      // 1. "What should I complete today?"
      final todayReply = await service.answerQuestion(
        question: 'What should I complete today?',
        tasks: tasks,
        todaySchedule: todayBlocks,
        preferences: prefs,
        now: now,
        config: unconfigured,
      );
      expect(todayReply.usedCloudAi, isFalse);
      expect(todayReply.content, contains('Review database slides'));
      expect(todayReply.content, contains('Submit OS lab report'));
      expect(todayReply.content, isNot(contains('Email lab TA')));
      expect(
        todayReply.citedTaskIds,
        containsAll(['task-today', 'task-overdue']),
      );

      // 2. "Which deadlines are approaching?"
      final deadlinesReply = await service.answerQuestion(
        question: 'Which deadlines are approaching?',
        tasks: tasks,
        todaySchedule: todayBlocks,
        preferences: prefs,
        now: now,
        config: unconfigured,
      );
      expect(deadlinesReply.content, contains('Submit OS lab report'));
      expect(deadlinesReply.content, contains('Prepare ML presentation'));
      expect(
        deadlinesReply.citedTaskIds,
        containsAll(['task-overdue', 'task-today', 'task-upcoming']),
      );

      // 3. "What am I falling behind on?"
      final behindReply = await service.answerQuestion(
        question: 'What am I falling behind on?',
        tasks: tasks,
        todaySchedule: todayBlocks,
        preferences: prefs,
        now: now,
        config: unconfigured,
      );
      expect(behindReply.content, contains('Overdue tasks (1)'));
      expect(behindReply.content, contains('Submit OS lab report'));
      expect(behindReply.citedTaskIds, ['task-overdue']);

      // 4. "Create a realistic plan for tomorrow"
      final tomorrowReply = await service.answerQuestion(
        question: 'Create a realistic plan for tomorrow',
        tasks: tasks,
        todaySchedule: todayBlocks,
        preferences: prefs,
        now: now,
        config: unconfigured,
      );
      expect(tomorrowReply.content, contains('2026-12-15'));
      expect(tomorrowReply.content, contains('Submit OS lab report'));
      expect(tomorrowReply.content, contains('Review database slides'));
      expect(tomorrowReply.content, contains('Prepare ML presentation'));
      expect(
        tomorrowReply.citedTaskIds,
        containsAll(['task-overdue', 'task-today', 'task-upcoming']),
      );

      // 5. "I have 2 hours"
      final twoHoursReply = await service.answerQuestion(
        question: 'I have 2 hours',
        tasks: tasks,
        todaySchedule: todayBlocks,
        preferences: prefs,
        now: now,
        config: unconfigured,
      );
      // 60m + 45m = 105m <= 120m (90m third task does not fit).
      expect(twoHoursReply.content, contains('120 minutes available'));
      expect(twoHoursReply.content, contains('105 min total'));
      expect(twoHoursReply.content, contains('Submit OS lab report'));
      expect(twoHoursReply.content, contains('Review database slides'));
      expect(twoHoursReply.citedTaskIds, containsAll(['task-overdue', 'task-today']));
      expect(twoHoursReply.citedTaskIds, isNot(contains('task-upcoming')));
    });

    test('handles empty workspace without inventing tasks', () async {
      final service = AssistantService(
        geminiClient: GeminiClient(
          httpClient: MockClient((_) async => http.Response('{}', 500)),
        ),
      );

      final reply = await service.answerQuestion(
        question: 'What should I complete today?',
        tasks: const [],
        todaySchedule: const [],
        preferences: prefs,
        now: now,
        config: unconfigured,
      );

      expect(reply.usedCloudAi, isFalse);
      expect(reply.citedTaskIds, isEmpty);
      expect(reply.content, contains('do not have any saved tasks'));
    });
  });
}
