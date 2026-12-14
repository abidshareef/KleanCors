import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:klean_cors/core/config/app_config.dart';
import 'package:klean_cors/domain/models/task_item.dart';
import 'package:klean_cors/services/ai/gemini_client.dart';
import 'package:klean_cors/services/ai/task_extraction_service.dart';

void main() {
  const secretKey = 'AIzaSyTestSecretKeyValue987654321';
  const configuredApi = ApiConfig(
    apiKey: secretKey,
    model: 'gemini-2.5-flash',
  );
  const unconfiguredApi = ApiConfig(
    apiKey: '',
    model: 'gemini-2.5-flash',
  );
  final anchorNow = DateTime(2026, 12, 14, 10, 0);

  String geminiEnvelope(Object payload) {
    return jsonEncode({
      'candidates': [
        {
          'content': {
            'parts': [
              {'text': payload is String ? payload : jsonEncode(payload)},
            ],
          },
        },
      ],
    });
  }

  group('GeminiClient & TaskExtractionService', () {
    test('extracts valid structured JSON from Gemini and keeps key out of URL',
        () async {
      late http.Request capturedRequest;
      final mockHttp = MockClient((request) async {
        capturedRequest = request;
        return http.Response(
          geminiEnvelope({
            'sourceSummary': 'Two academic tasks extracted.',
            'clarificationsNeeded': <String>[],
            'tasks': [
              {
                'title': 'Submit ML assignment',
                'description': 'Upload PDF to portal',
                'deadlineIso': '2026-12-18T17:00:00',
                'hasExplicitTime': false,
                'deadlineUnclear': false,
                'clarificationQuestion': null,
                'priority': 'high',
                'category': 'academic',
                'estimatedMinutes': 90,
                'nextSteps': ['Review rubric', 'Upload PDF'],
              },
            ],
          }),
          200,
        );
      });

      final client = GeminiClient(
        httpClient: mockHttp,
        initialRetryDelay: Duration.zero,
      );
      final service = TaskExtractionService(geminiClient: client);

      final result = await service.extractTasks(
        inputText: 'Submit ML assignment by Friday',
        now: anchorNow,
        config: configuredApi,
      );

      expect(capturedRequest.headers['x-goog-api-key'], secretKey);
      expect(capturedRequest.url.toString(), isNot(contains(secretKey)));
      expect(result.usedCloudAi, isTrue);
      expect(result.sourceSummary, 'Two academic tasks extracted.');
      expect(result.tasks.length, 1);

      final draft = result.tasks.first;
      expect(draft.title, 'Submit ML assignment');
      expect(draft.description, 'Upload PDF to portal');
      expect(draft.deadline, DateTime(2026, 12, 18, 17, 0));
      expect(draft.priority, TaskPriority.high);
      expect(draft.category, TaskCategory.academic);
      expect(draft.estimatedMinutes, 90);
      expect(draft.nextSteps, ['Review rubric', 'Upload PDF']);
    });

    test('strictly rejects calendar-invalid dates returned by cloud AI',
        () async {
      final mockHttp = MockClient((_) async {
        return http.Response(
          geminiEnvelope('''```json
{
  "sourceSummary": "Extracted 1 task.",
  "clarificationsNeeded": [],
  "tasks": [
    {
      "title": "Finish slides",
      "description": "",
      "deadlineIso": "2026-02-31T17:00:00",
      "hasExplicitTime": true,
      "deadlineUnclear": false,
      "clarificationQuestion": null,
      "priority": "medium",
      "category": "work",
      "estimatedMinutes": 45,
      "nextSteps": []
    }
  ]
}
```'''),
          200,
        );
      });

      final client = GeminiClient(
        httpClient: mockHttp,
        initialRetryDelay: Duration.zero,
      );
      final service = TaskExtractionService(geminiClient: client);

      final result = await service.extractTasks(
        inputText: 'Finish slides',
        now: anchorNow,
        config: configuredApi,
      );

      expect(result.usedCloudAi, isTrue);
      expect(result.tasks.length, 1);
      final draft = result.tasks.first;
      expect(draft.deadline, isNull);
      expect(draft.hasExplicitTime, isFalse);
      expect(draft.deadlineUnclear, isTrue);
      expect(result.clarificationsNeeded, isNotEmpty);
    });

    test('retries on HTTP 429 and HTTP 503 before succeeding', () async {
      var attempts = 0;
      final mockHttp = MockClient((_) async {
        attempts++;
        if (attempts == 1) {
          return http.Response('{"error":{"message":"Rate limit"}}', 429);
        }
        if (attempts == 2) {
          return http.Response('{"error":{"message":"Unavailable"}}', 503);
        }
        return http.Response(
          geminiEnvelope({
            'sourceSummary': 'Recovered after retries.',
            'clarificationsNeeded': <String>[],
            'tasks': [
              {
                'title': 'Prepare database viva',
                'description': '',
                'deadlineIso': '2026-12-21',
                'hasExplicitTime': false,
                'deadlineUnclear': false,
                'clarificationQuestion': null,
                'priority': 'high',
                'category': 'academic',
                'estimatedMinutes': 60,
                'nextSteps': ['Review normalization'],
              },
            ],
          }),
          200,
        );
      });

      final client = GeminiClient(
        httpClient: mockHttp,
        maxRetries: 2,
        initialRetryDelay: Duration.zero,
      );
      final service = TaskExtractionService(geminiClient: client);

      final result = await service.extractTasks(
        inputText: 'Prepare database viva next Monday',
        now: anchorNow,
        config: configuredApi,
      );

      expect(attempts, 3);
      expect(result.usedCloudAi, isTrue);
      expect(result.tasks.single.title, 'Prepare database viva');
      expect(result.tasks.single.deadline, DateTime(2026, 12, 21, 17, 0));
    });

    test('falls back gracefully to offline parser on network failure',
        () async {
      final mockHttp = MockClient((_) async {
        throw const SocketException('No internet connection');
      });

      final client = GeminiClient(
        httpClient: mockHttp,
        maxRetries: 1,
        initialRetryDelay: Duration.zero,
      );
      final service = TaskExtractionService(geminiClient: client);

      final result = await service.extractTasks(
        inputText: 'Submit assignment tomorrow',
        now: anchorNow,
        config: configuredApi,
      );

      expect(result.usedCloudAi, isFalse);
      expect(result.tasks.length, 1);
      expect(result.tasks.first.title, 'Submit assignment');
      expect(result.tasks.first.deadline, DateTime(2026, 12, 15, 17, 0));
      expect(result.providerNote, contains('Fell back to deterministic offline'));
    });

    test('uses offline extraction immediately when API key is missing',
        () async {
      var httpCalled = false;
      final mockHttp = MockClient((_) async {
        httpCalled = true;
        return http.Response('{}', 200);
      });

      final client = GeminiClient(httpClient: mockHttp);
      final service = TaskExtractionService(geminiClient: client);

      final result = await service.extractTasks(
        inputText: 'Finish slides soon',
        now: anchorNow,
        config: unconfiguredApi,
      );

      expect(httpCalled, isFalse);
      expect(result.usedCloudAi, isFalse);
      expect(result.tasks.single.deadline, isNull);
      expect(result.clarificationsNeeded, isNotEmpty);
    });

    test('never leaks raw API keys in thrown GeminiClient exceptions or fallback notes',
        () async {
      // Case 1: HTTP 400 error body echoes the API key.
      final badRequestClient = GeminiClient(
        httpClient: MockClient((_) async {
          return http.Response(
            jsonEncode({
              'error': {'message': 'Invalid request for key $secretKey'},
            }),
            400,
          );
        }),
        maxRetries: 0,
      );

      await expectLater(
        badRequestClient.generateContent(
          config: configuredApi,
          prompt: 'Hello',
        ),
        throwsA(
          isA<AiNetworkException>().having(
            (e) => e.message,
            'message',
            allOf(contains('[REDACTED]'), isNot(contains(secretKey))),
          ),
        ),
      );

      // Case 2: HTTP 401/403 unauthorized.
      final unauthorizedClient = GeminiClient(
        httpClient: MockClient((_) async {
          return http.Response('API key $secretKey invalid', 403);
        }),
        maxRetries: 0,
      );
      await expectLater(
        unauthorizedClient.generateContent(
          config: configuredApi,
          prompt: 'Hello',
        ),
        throwsA(
          isA<AiNetworkException>().having(
            (e) => e.message,
            'message',
            isNot(contains(secretKey)),
          ),
        ),
      );

      // Case 3: SocketException or ClientException containing the API key.
      final socketClient = GeminiClient(
        httpClient: MockClient((_) async {
          throw http.ClientException(
            'Handshake failed with $secretKey',
          );
        }),
        maxRetries: 0,
      );
      await expectLater(
        socketClient.generateContent(
          config: configuredApi,
          prompt: 'Hello',
        ),
        throwsA(
          isA<AiNetworkException>().having(
            (e) => e.message,
            'message',
            allOf(contains('[REDACTED]'), isNot(contains(secretKey))),
          ),
        ),
      );

      // Case 4: Fallback providerNote from TaskExtractionService never leaks key.
      final service = TaskExtractionService(geminiClient: badRequestClient);
      final fallback = await service.extractTasks(
        inputText: 'Review notes tomorrow',
        now: anchorNow,
        config: configuredApi,
      );
      expect(fallback.usedCloudAi, isFalse);
      expect(fallback.providerNote, isNotNull);
      expect(fallback.providerNote!, isNot(contains(secretKey)));
    });

    test('throws ArgumentError when both text and imageBytes are empty',
        () async {
      final service = TaskExtractionService(
        geminiClient: GeminiClient(
          httpClient: MockClient((_) async => http.Response('{}', 200)),
        ),
      );

      await expectLater(
        service.extractTasks(
          inputText: '   ',
          now: anchorNow,
          config: unconfiguredApi,
        ),
        throwsArgumentError,
      );
    });

    test('rejects malformed Gemini model names before network requests',
        () async {
      var httpCalled = false;
      final client = GeminiClient(
        httpClient: MockClient((_) async {
          httpCalled = true;
          return http.Response('{}', 200);
        }),
      );

      await expectLater(
        client.generateContent(
          config: const ApiConfig(
            apiKey: 'AIzaSyFakeSecretKeyValue1234567890',
            model: 'gemini-2.5-flash/../../bad?x=1',
          ),
          prompt: 'Hello',
        ),
        throwsA(isA<AiParseException>()),
      );
      expect(httpCalled, isFalse);
    });
  });
}
