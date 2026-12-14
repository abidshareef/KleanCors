import 'dart:convert';
import 'dart:typed_data';

import '../../core/config/app_config.dart';
import '../../domain/models/task_item.dart';
import 'extraction_models.dart';
import 'gemini_client.dart';
import 'offline_task_parser.dart';

/// Orchestrates structured task extraction from text, OCR transcripts, voice
/// transcripts, or images using Gemini with deterministic offline fallback.
class TaskExtractionService {
  TaskExtractionService({
    GeminiClient? geminiClient,
    OfflineTaskParser? offlineParser,
  })  : _geminiClient = geminiClient ?? GeminiClient(),
        _offlineParser = offlineParser ?? const OfflineTaskParser();

  final GeminiClient _geminiClient;
  final OfflineTaskParser _offlineParser;

  /// Extracts structured [ExtractedTaskDraft] items from [inputText] and/or
  /// [imageBytes].
  ///
  /// Throws [ArgumentError] if both [inputText] (trimmed) and [imageBytes] are
  /// empty. Never invents missing or ambiguous deadlines, and falls back to
  /// [OfflineTaskParser] when Gemini is unconfigured or unavailable.
  Future<ExtractionResult> extractTasks({
    required String inputText,
    Uint8List? imageBytes,
    String? imageMimeType,
    required DateTime now,
    required ApiConfig config,
  }) async {
    final trimmedText = inputText.trim();
    final hasImage = imageBytes != null && imageBytes.isNotEmpty;

    if (trimmedText.isEmpty && !hasImage) {
      throw ArgumentError.value(
        inputText,
        'inputText',
        'Provide non-empty text or image bytes to extract tasks.',
      );
    }

    final localNow = now.toLocal();

    if (!config.isConfigured) {
      return _fallbackOrImageNotice(
        trimmedText: trimmedText,
        hasImage: hasImage,
        now: localNow,
        providerNote:
            'Gemini API key is not configured. Using deterministic offline extraction.',
      );
    }

    try {
      final prompt = _buildPrompt(
        inputText: trimmedText,
        hasImage: hasImage,
        now: localNow,
      );
      final rawResponse = await _geminiClient.generateContent(
        config: config,
        systemInstruction: _systemInstruction,
        prompt: prompt,
        imageBytes: imageBytes,
        mimeType: imageMimeType ?? 'image/jpeg',
        expectJson: true,
        temperature: 0.1,
      );

      return _parseAndValidateGeminiJson(rawResponse);
    } on MissingApiKeyException {
      return _fallbackOrImageNotice(
        trimmedText: trimmedText,
        hasImage: hasImage,
        now: localNow,
        providerNote:
            'Gemini API key is not configured. Using deterministic offline extraction.',
      );
    } on AiRateLimitException {
      return _fallbackOrImageNotice(
        trimmedText: trimmedText,
        hasImage: hasImage,
        now: localNow,
        providerNote:
            'Gemini rate limit reached. Fell back to deterministic offline extraction.',
      );
    } on AiNetworkException catch (error) {
      return _fallbackOrImageNotice(
        trimmedText: trimmedText,
        hasImage: hasImage,
        now: localNow,
        providerNote:
            'Cloud AI unavailable (${error.message}). Fell back to deterministic offline extraction.',
      );
    } on AiParseException catch (error) {
      return _fallbackOrImageNotice(
        trimmedText: trimmedText,
        hasImage: hasImage,
        now: localNow,
        providerNote:
            'Cloud AI returned an invalid schema (${error.message}). Fell back to deterministic offline extraction.',
      );
    }
  }

  ExtractionResult _fallbackOrImageNotice({
    required String trimmedText,
    required bool hasImage,
    required DateTime now,
    required String providerNote,
  }) {
    if (trimmedText.isNotEmpty) {
      return _offlineParser.parse(
        inputText: trimmedText,
        now: now,
        providerNote: providerNote,
      );
    }

    return ExtractionResult(
      tasks: const [],
      clarificationsNeeded: [
        'Image could not be analyzed without cloud AI or OCR text. Add a Gemini API key in Settings or paste text manually.',
      ],
      sourceSummary: hasImage
          ? 'Image capture requires cloud AI or extracted OCR text.'
          : 'No input available.',
      usedCloudAi: false,
      providerNote: providerNote,
    );
  }

  static const String _systemInstruction = '''
You are a strict, accurate task-extraction engine for a personal productivity app called Klean Cors.
Extract every distinct actionable task from the user's text and/or image.
Return ONLY valid JSON matching the requested schema. Do not wrap output in markdown fences.
Rules:
1. Resolve relative dates strictly against the provided local date, weekday, and timezone offset.
2. NEVER guess or invent a deadline when the input has no date or uses ambiguous phrases like "soon", "later", "sometime next week", "eventually", or "ASAP". Instead set "deadlineIso": null, "deadlineUnclear": true, and provide a concise "clarificationQuestion".
3. When a date is known without an explicit clock time, set "hasExplicitTime": false and use 17:00:00 in local time.
4. Priority must be one of: "high", "medium", "low".
5. Category must be one of: "academic", "work", "personal", "health", "other".
6. Estimated minutes must be a realistic integer between 5 and 480.
''';

  String _buildPrompt({
    required String inputText,
    required bool hasImage,
    required DateTime now,
  }) {
    final offset = _formatTimezoneOffset(now.timeZoneOffset);
    final weekday = _weekdayName(now.weekday);
    final localIso = '${now.year.toString().padLeft(4, '0')}-'
        '${now.month.toString().padLeft(2, '0')}-'
        '${now.day.toString().padLeft(2, '0')}T'
        '${now.hour.toString().padLeft(2, '0')}:'
        '${now.minute.toString().padLeft(2, '0')}:'
        '${now.second.toString().padLeft(2, '0')}$offset';

    return '''
Current local date/time: $localIso ($weekday, timezone UTC$offset)
Input modality: ${hasImage ? (inputText.isEmpty ? 'image' : 'image + text') : 'text'}

Expected JSON schema:
{
  "sourceSummary": "Short 1-sentence summary of what was captured",
  "clarificationsNeeded": ["Any overall or per-task deadline/ambiguity questions"],
  "tasks": [
    {
      "title": "Concise actionable task title",
      "description": "Additional details or context (empty string if none)",
      "deadlineIso": "YYYY-MM-DDTHH:MM:SS$offset or null",
      "hasExplicitTime": false,
      "deadlineUnclear": false,
      "clarificationQuestion": "Question if deadline or scope is ambiguous, else null",
      "priority": "high|medium|low",
      "category": "academic|work|personal|health|other",
      "estimatedMinutes": 30,
      "nextSteps": ["Concrete step 1", "Concrete step 2"]
    }
  ]
}

User input:
${inputText.isEmpty ? '(See attached image.)' : inputText}
''';
  }

  ExtractionResult _parseAndValidateGeminiJson(String rawResponse) {
    final cleaned = _stripCodeFences(rawResponse);
    final Object? decoded;
    try {
      decoded = jsonDecode(cleaned);
    } catch (error) {
      throw AiParseException('Malformed JSON payload: $error');
    }

    if (decoded is! Map<String, dynamic>) {
      throw const AiParseException('Root JSON value must be an object.');
    }

    final rawTasks = decoded['tasks'];
    if (rawTasks is! List) {
      throw const AiParseException('Missing required "tasks" array.');
    }

    final tasks = <ExtractedTaskDraft>[];
    final clarifications = <String>[];

    final topClarifications = decoded['clarificationsNeeded'];
    if (topClarifications is List) {
      for (final item in topClarifications) {
        if (item is String && item.trim().isNotEmpty) {
          _addUnique(clarifications, item.trim());
        }
      }
    }

    for (var i = 0; i < rawTasks.length; i++) {
      final entry = rawTasks[i];
      if (entry is! Map<String, dynamic>) {
        throw AiParseException('Task entry at index $i is not an object.');
      }

      final rawTitle = entry['title'];
      if (rawTitle is! String || rawTitle.trim().isEmpty) {
        throw AiParseException('Task entry at index $i has an empty title.');
      }
      final title = rawTitle.trim();

      final rawDescription = entry['description'];
      final description =
          rawDescription is String ? rawDescription.trim() : '';

      final rawDeadline = entry['deadlineIso'] ?? entry['deadline'];
      DateTime? deadline;
      var deadlineUnclear = entry['deadlineUnclear'] == true;
      var hasExplicitTime = entry['hasExplicitTime'] == true;
      String? clarificationQuestion =
          entry['clarificationQuestion'] is String &&
                  (entry['clarificationQuestion'] as String).trim().isNotEmpty
              ? (entry['clarificationQuestion'] as String).trim()
              : null;

      if (rawDeadline != null) {
        if (rawDeadline is! String) {
          deadlineUnclear = true;
          hasExplicitTime = false;
          clarificationQuestion ??=
              'Could not verify deadline format for "$title". Please confirm the due date.';
        } else if (rawDeadline.trim().isNotEmpty) {
          final parsedDeadline = _strictParseIsoDate(rawDeadline.trim());
          if (parsedDeadline == null) {
            deadlineUnclear = true;
            hasExplicitTime = false;
            clarificationQuestion ??=
                'Suggested deadline "$rawDeadline" for "$title" was invalid. Please pick a date.';
          } else {
            deadline = parsedDeadline;
          }
        }
      }

      if (deadline == null) {
        hasExplicitTime = false;
        if (clarificationQuestion != null) {
          deadlineUnclear = true;
        }
      }

      if (clarificationQuestion != null) {
        _addUnique(clarifications, clarificationQuestion);
      }

      final priority = _parseEnumStrict(
        TaskPriority.values,
        entry['priority'],
        TaskPriority.medium,
      );
      final category = _parseEnumStrict(
        TaskCategory.values,
        entry['category'],
        TaskCategory.other,
      );

      final rawMinutes = entry['estimatedMinutes'];
      final estimatedMinutes = rawMinutes is num
          ? rawMinutes.round().clamp(5, 480)
          : 30;

      final nextSteps = <String>[];
      final rawSteps = entry['nextSteps'];
      if (rawSteps is List) {
        for (final step in rawSteps) {
          if (step is String && step.trim().isNotEmpty) {
            nextSteps.add(step.trim());
            if (nextSteps.length >= 5) break;
          }
        }
      }

      tasks.add(
        ExtractedTaskDraft(
          id: 'cloud_draft_${i + 1}',
          title: title,
          description: description,
          deadline: deadline,
          hasExplicitTime: hasExplicitTime,
          deadlineUnclear: deadlineUnclear,
          clarificationQuestion: clarificationQuestion,
          priority: priority,
          category: category,
          estimatedMinutes: estimatedMinutes,
          nextSteps: nextSteps,
        ),
      );
    }

    final rawSummary = decoded['sourceSummary'];
    final sourceSummary = rawSummary is String && rawSummary.trim().isNotEmpty
        ? rawSummary.trim()
        : 'Extracted ${tasks.length} ${tasks.length == 1 ? 'task' : 'tasks'} with Gemini.';

    return ExtractionResult(
      tasks: tasks,
      clarificationsNeeded: clarifications,
      sourceSummary: sourceSummary,
      usedCloudAi: true,
    );
  }

  DateTime? _strictParseIsoDate(String raw) {
    final isoPattern = RegExp(
      r'^(\d{4})-(\d{2})-(\d{2})(?:[T ](\d{2}):(\d{2})(?::(\d{2})(?:\.\d+)?)?(?:Z|[+-]\d{2}:?\d{2})?)?$',
    );
    final match = isoPattern.firstMatch(raw);
    if (match == null) return null;

    final year = int.parse(match.group(1)!);
    final month = int.parse(match.group(2)!);
    final day = int.parse(match.group(3)!);
    if (year < 2000 || year > 2100 || month < 1 || month > 12 || day < 1 || day > 31) {
      return null;
    }

    // Verify calendar date doesn't silently roll over (e.g. 2026-02-31).
    final dateCheck = DateTime(year, month, day);
    if (dateCheck.year != year || dateCheck.month != month || dateCheck.day != day) {
      return null;
    }

    final parsed = DateTime.tryParse(raw);
    if (parsed == null) return null;

    // If only YYYY-MM-DD was provided, anchor to 17:00 local time.
    if (match.group(4) == null) {
      return DateTime(year, month, day, 17, 0);
    }

    final hasOffset = raw.endsWith('Z') ||
        RegExp(r'[+-]\d{2}:?\d{2}$').hasMatch(raw);
    return hasOffset ? parsed.toLocal() : parsed;
  }

  T _parseEnumStrict<T extends Enum>(
    List<T> values,
    Object? raw,
    T fallback,
  ) {
    if (raw is! String) return fallback;
    final normalized = raw.trim().toLowerCase();
    for (final value in values) {
      if (value.name.toLowerCase() == normalized) {
        return value;
      }
    }
    return fallback;
  }

  String _stripCodeFences(String raw) {
    var text = raw.trim();
    if (text.startsWith('```')) {
      text = text.replaceFirst(RegExp(r'^```(?:json)?\s*', caseSensitive: false), '');
      text = text.replaceFirst(RegExp(r'\s*```$'), '');
    }
    return text.trim();
  }

  void _addUnique(List<String> list, String value) {
    if (!list.contains(value)) {
      list.add(value);
    }
  }

  String _formatTimezoneOffset(Duration offset) {
    final sign = offset.isNegative ? '-' : '+';
    final absMinutes = offset.inMinutes.abs();
    final hours = (absMinutes ~/ 60).toString().padLeft(2, '0');
    final mins = (absMinutes % 60).toString().padLeft(2, '0');
    return '$sign$hours:$mins';
  }

  String _weekdayName(int weekday) {
    return switch (weekday) {
      DateTime.monday => 'Monday',
      DateTime.tuesday => 'Tuesday',
      DateTime.wednesday => 'Wednesday',
      DateTime.thursday => 'Thursday',
      DateTime.friday => 'Friday',
      DateTime.saturday => 'Saturday',
      DateTime.sunday => 'Sunday',
      _ => '',
    };
  }
}
