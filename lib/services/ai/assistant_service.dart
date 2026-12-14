import 'dart:convert';

import '../../core/config/app_config.dart';
import '../../domain/models/schedule_block.dart';
import '../../domain/models/task_item.dart';
import '../../domain/models/user_preferences.dart';
import 'gemini_client.dart';
import 'smart_planner_engine.dart';

/// Grounded response produced by [AssistantService].
class AssistantReply {
  AssistantReply({
    required this.content,
    List<String> citedTaskIds = const [],
    required this.usedCloudAi,
    this.providerNote,
  }) : citedTaskIds = List<String>.unmodifiable(citedTaskIds);

  final String content;
  final List<String> citedTaskIds;
  final bool usedCloudAi;
  final String? providerNote;
}

/// Grounded AI productivity assistant backed by Gemini when configured and a
/// deterministic grounded responder when offline or unconfigured.
class AssistantService {
  AssistantService({
    GeminiClient? geminiClient,
    SmartPlannerEngine? plannerEngine,
  })  : _geminiClient = geminiClient ?? GeminiClient(),
        _plannerEngine = plannerEngine ?? const SmartPlannerEngine();

  final GeminiClient _geminiClient;
  final SmartPlannerEngine _plannerEngine;

  /// Answers [question] using ONLY the provided [tasks], [todaySchedule], and
  /// [preferences] anchored at [now].
  Future<AssistantReply> answerQuestion({
    required String question,
    required List<TaskItem> tasks,
    required List<ScheduleBlock> todaySchedule,
    required UserPreferences preferences,
    required DateTime now,
    required ApiConfig config,
  }) async {
    final trimmedQuestion = question.trim();
    final localNow = now.toLocal();

    if (trimmedQuestion.isEmpty) {
      return AssistantReply(
        content:
            'Ask me about what to focus on today, approaching deadlines, overdue items, or a plan for tomorrow.',
        citedTaskIds: const [],
        usedCloudAi: false,
      );
    }

    if (!config.isConfigured) {
      return _answerOffline(
        question: trimmedQuestion,
        tasks: tasks,
        todaySchedule: todaySchedule,
        preferences: preferences,
        now: localNow,
        providerNote:
            'Gemini API key is not configured. Using grounded offline assistant.',
      );
    }

    try {
      final prompt = _buildGroundedPrompt(
        question: trimmedQuestion,
        tasks: tasks,
        todaySchedule: todaySchedule,
        preferences: preferences,
        now: localNow,
      );
      final raw = await _geminiClient.generateContent(
        config: config,
        systemInstruction: _systemInstruction,
        prompt: prompt,
        expectJson: true,
        temperature: 0.2,
      );

      return _parseCloudReply(raw, tasks: tasks);
    } on MissingApiKeyException {
      return _answerOffline(
        question: trimmedQuestion,
        tasks: tasks,
        todaySchedule: todaySchedule,
        preferences: preferences,
        now: localNow,
        providerNote:
            'Gemini API key is not configured. Using grounded offline assistant.',
      );
    } on AiRateLimitException {
      return _answerOffline(
        question: trimmedQuestion,
        tasks: tasks,
        todaySchedule: todaySchedule,
        preferences: preferences,
        now: localNow,
        providerNote:
            'Gemini rate limit reached. Using grounded offline assistant.',
      );
    } on AiNetworkException catch (error) {
      return _answerOffline(
        question: trimmedQuestion,
        tasks: tasks,
        todaySchedule: todaySchedule,
        preferences: preferences,
        now: localNow,
        providerNote:
            'Cloud AI unavailable (${error.message}). Using grounded offline assistant.',
      );
    } on AiParseException catch (error) {
      return _answerOffline(
        question: trimmedQuestion,
        tasks: tasks,
        todaySchedule: todaySchedule,
        preferences: preferences,
        now: localNow,
        providerNote:
            'Cloud AI response was invalid (${error.message}). Using grounded offline assistant.',
      );
    }
  }

  static const String _systemInstruction = '''
You are the grounded productivity assistant inside Klean Cors.
STRICT GROUNDING RULES:
1. Base EVERY statement strictly on the JSON context provided (tasks, todaySchedule, preferences, and current local timestamp).
2. NEVER fabricate, assume, or extrapolate tasks, deadlines, meetings, or personal details that are not explicitly in the provided JSON.
3. If there are no tasks or schedule blocks matching the user's question, state that clearly.
4. Cite only exact task "id" strings from the provided tasks array inside "citedTaskIds".
5. Return ONLY valid JSON with shape: {"answer": "string", "citedTaskIds": ["task-id"]}.
''';

  String _buildGroundedPrompt({
    required String question,
    required List<TaskItem> tasks,
    required List<ScheduleBlock> todaySchedule,
    required UserPreferences preferences,
    required DateTime now,
  }) {
    final contextMap = <String, dynamic>{
      'currentLocalTime': _formatLocalIso(now),
      'weekday': _weekdayName(now.weekday),
      'preferences': {
        'displayName': preferences.displayName,
        'workingStart': _formatMinutesOfDay(preferences.workingStartMinutes),
        'workingEnd': _formatMinutesOfDay(preferences.workingEndMinutes),
        'breakMinutes': preferences.breakMinutes,
        'focusSessionMinutes': preferences.focusSessionMinutes,
        'preferredCategories':
            preferences.preferredCategories.map((c) => c.name).toList(),
      },
      'tasks': tasks
          .map(
            (t) => {
              'id': t.id,
              'title': t.title,
              'description': t.description,
              'status': t.status.name,
              'priority': t.priority.name,
              'category': t.category.name,
              'deadline': t.deadline == null
                  ? null
                  : _formatLocalIso(t.deadline!.toLocal()),
              'estimatedMinutes': t.estimatedMinutes,
              'nextSteps': t.nextSteps,
              'isOverdue': _isOverdueAt(t, now),
              'isDueToday': _isDueOnDate(t, now),
            },
          )
          .toList(),
      'todaySchedule': todaySchedule
          .map(
            (b) => {
              'id': b.id,
              'taskId': b.taskId,
              'title': b.title,
              'start': _formatClock(b.startTime.toLocal()),
              'end': _formatClock(b.endTime.toLocal()),
              'durationMinutes': b.durationMinutes,
              'isCompleted': b.isCompleted,
              'isLocked': b.isLocked,
            },
          )
          .toList(),
    };

    return '''
Grounded Context JSON:
${jsonEncode(contextMap)}

User Question:
$question
''';
  }

  AssistantReply _parseCloudReply(
    String rawResponse, {
    required List<TaskItem> tasks,
  }) {
    final cleaned = _stripCodeFences(rawResponse);
    final Object? decoded;
    try {
      decoded = jsonDecode(cleaned);
    } catch (error) {
      throw AiParseException('Malformed assistant JSON: $error');
    }

    if (decoded is! Map<String, dynamic>) {
      throw const AiParseException('Assistant JSON root must be an object.');
    }

    final rawAnswer = decoded['answer'];
    if (rawAnswer is! String || rawAnswer.trim().isEmpty) {
      throw const AiParseException('Assistant reply is missing "answer".');
    }
    final answer = rawAnswer.trim();

    final validIds = {for (final t in tasks) t.id};
    final cited = <String>[];

    final rawCited = decoded['citedTaskIds'];
    if (rawCited is List) {
      for (final item in rawCited) {
        if (item is String && validIds.contains(item) && !cited.contains(item)) {
          cited.add(item);
        }
      }
    }

    // Also include any real task explicitly referenced by title in the answer
    // so UI citations remain complete without adding unrelated IDs.
    final lowerAnswer = answer.toLowerCase();
    for (final task in tasks) {
      if (cited.contains(task.id)) continue;
      final normalizedTitle = task.title.trim().toLowerCase();
      if (normalizedTitle.length >= 4 && lowerAnswer.contains(normalizedTitle)) {
        cited.add(task.id);
      }
    }

    return AssistantReply(
      content: answer,
      citedTaskIds: cited,
      usedCloudAi: true,
    );
  }

  AssistantReply _answerOffline({
    required String question,
    required List<TaskItem> tasks,
    required List<ScheduleBlock> todaySchedule,
    required UserPreferences preferences,
    required DateTime now,
    required String providerNote,
  }) {
    final lower = question.toLowerCase();
    final activeTasks =
        tasks.where((t) => t.status != TaskStatus.completed).toList();

    if (tasks.isEmpty && todaySchedule.isEmpty) {
      return AssistantReply(
        content:
            'You do not have any saved tasks or scheduled blocks yet. Capture or add a task first so I can help plan your day.',
        citedTaskIds: const [],
        usedCloudAi: false,
        providerNote: providerNote,
      );
    }

    // 1. Tomorrow / plan for tomorrow
    if (lower.contains('tomorrow')) {
      return _respondTomorrowPlan(
        tasks: activeTasks,
        preferences: preferences,
        now: now,
        providerNote: providerNote,
      );
    }

    // 2. Time-boxed availability ("I have N hours / N minutes")
    final availableMinutes = _extractAvailableMinutes(lower);
    if (availableMinutes != null) {
      return _respondTimeBoxed(
        availableMinutes: availableMinutes,
        activeTasks: activeTasks,
        preferences: preferences,
        now: now,
        providerNote: providerNote,
      );
    }

    // 3. Falling behind / overdue
    if (RegExp(r'\b(behind|overdue|missed|late|slipping)\b').hasMatch(lower)) {
      return _respondOverdue(
        activeTasks: activeTasks,
        todaySchedule: todaySchedule,
        now: now,
        providerNote: providerNote,
      );
    }

    // 4. Approaching deadlines
    if (RegExp(r'\b(deadline|deadlines|approaching|due soon|upcoming|due)\b')
        .hasMatch(lower)) {
      return _respondApproachingDeadlines(
        activeTasks: activeTasks,
        now: now,
        providerNote: providerNote,
      );
    }

    // 5. Category filter
    final requestedCategory = _extractCategoryFilter(lower);
    if (requestedCategory != null) {
      return _respondCategory(
        category: requestedCategory,
        activeTasks: activeTasks,
        preferences: preferences,
        now: now,
        providerNote: providerNote,
      );
    }

    // 6. Today focus / what should I complete today
    if (RegExp(r'\b(today|focus|complete|next|priority|prioritize|schedule|plan)\b')
        .hasMatch(lower)) {
      return _respondTodayFocus(
        activeTasks: activeTasks,
        todaySchedule: todaySchedule,
        preferences: preferences,
        now: now,
        providerNote: providerNote,
      );
    }

    // 7. Grounded general summary
    return _respondGeneralSummary(
      tasks: tasks,
      activeTasks: activeTasks,
      todaySchedule: todaySchedule,
      preferences: preferences,
      now: now,
      providerNote: providerNote,
    );
  }

  AssistantReply _respondTomorrowPlan({
    required List<TaskItem> tasks,
    required UserPreferences preferences,
    required DateTime now,
    required String providerNote,
  }) {
    if (tasks.isEmpty) {
      return AssistantReply(
        content:
            'You have no active uncompleted tasks to schedule for tomorrow.',
        citedTaskIds: const [],
        usedCloudAi: false,
        providerNote: providerNote,
      );
    }

    final tomorrow = DateTime(now.year, now.month, now.day)
        .add(const Duration(days: 1));
    final plan = _plannerEngine.generateDailySchedule(
      tasks: tasks,
      preferences: preferences,
      targetDate: tomorrow,
      now: now,
    );

    if (plan.blocks.isEmpty) {
      return AssistantReply(
        content:
            'Could not fit your active tasks into tomorrow\'s working window (${_formatMinutesOfDay(preferences.workingStartMinutes)}–${_formatMinutesOfDay(preferences.workingEndMinutes)}). ${plan.summary}',
        citedTaskIds: const [],
        usedCloudAi: false,
        providerNote: providerNote,
      );
    }

    final cited = <String>[];
    final buffer = StringBuffer()
      ..writeln(
        'Here is a realistic plan for tomorrow (${_formatDate(tomorrow)}) within your ${_formatMinutesOfDay(preferences.workingStartMinutes)}–${_formatMinutesOfDay(preferences.workingEndMinutes)} working hours with ${preferences.breakMinutes}-minute breaks:',
      );

    for (final block in plan.blocks) {
      if (!cited.contains(block.taskId)) cited.add(block.taskId);
      buffer.writeln(
        '- ${_formatClock(block.startTime)}–${_formatClock(block.endTime)}: ${block.title} (${block.durationMinutes} min, ${block.priority.name})',
      );
    }

    if (plan.unscheduledTasks.isNotEmpty) {
      buffer.writeln(
        '\nLeft unscheduled due to capacity (${plan.unscheduledTasks.length}): ${plan.unscheduledTasks.map((t) => t.title).join(', ')}.',
      );
    }

    return AssistantReply(
      content: buffer.toString().trim(),
      citedTaskIds: cited,
      usedCloudAi: false,
      providerNote: providerNote,
    );
  }

  AssistantReply _respondTimeBoxed({
    required int availableMinutes,
    required List<TaskItem> activeTasks,
    required UserPreferences preferences,
    required DateTime now,
    required String providerNote,
  }) {
    if (activeTasks.isEmpty) {
      return AssistantReply(
        content: 'You currently have no pending tasks to fit into $availableMinutes minutes.',
        citedTaskIds: const [],
        usedCloudAi: false,
        providerNote: providerNote,
      );
    }

    final scored = _sortBySmartScore(activeTasks, preferences, now);
    var remaining = availableMinutes;
    final selected = <TaskItem>[];
    final cited = <String>[];

    for (final task in scored) {
      final est = task.estimatedMinutes.clamp(5, 480);
      if (est <= remaining) {
        selected.add(task);
        cited.add(task.id);
        remaining -= est;
        if (remaining <= 0) break;
      }
    }

    if (selected.isEmpty) {
      final shortest = scored.reduce(
        (a, b) => a.estimatedMinutes <= b.estimatedMinutes ? a : b,
      );
      return AssistantReply(
        content:
            'None of your active tasks are estimated at or under $availableMinutes min. The shortest option is "${shortest.title}" (~${shortest.estimatedMinutes} min), which you can start as a partial focus sprint.',
        citedTaskIds: [shortest.id],
        usedCloudAi: false,
        providerNote: providerNote,
      );
    }

    final usedMinutes = availableMinutes - remaining;
    final buffer = StringBuffer()
      ..writeln(
        'With $availableMinutes minutes available, here are the highest-priority tasks that fit ($usedMinutes min total):',
      );
    for (final task in selected) {
      buffer.writeln(
        '- ${task.title} (${task.estimatedMinutes} min, ${task.priority.name}${_deadlineSuffix(task, now)})',
      );
    }

    return AssistantReply(
      content: buffer.toString().trim(),
      citedTaskIds: cited,
      usedCloudAi: false,
      providerNote: providerNote,
    );
  }

  AssistantReply _respondOverdue({
    required List<TaskItem> activeTasks,
    required List<ScheduleBlock> todaySchedule,
    required DateTime now,
    required String providerNote,
  }) {
    final overdueTasks = activeTasks
        .where((t) => _isOverdueAt(t, now))
        .toList()
      ..sort((a, b) => a.deadline!.compareTo(b.deadline!));

    final missedBlocks = todaySchedule
        .where((b) => !b.isCompleted && b.endTime.toLocal().isBefore(now))
        .toList();

    if (overdueTasks.isEmpty && missedBlocks.isEmpty) {
      return AssistantReply(
        content: 'Good news: you have no overdue tasks or missed focus blocks right now.',
        citedTaskIds: const [],
        usedCloudAi: false,
        providerNote: providerNote,
      );
    }

    final cited = <String>[];
    final buffer = StringBuffer();

    if (overdueTasks.isNotEmpty) {
      buffer.writeln('Overdue tasks (${overdueTasks.length}):');
      for (final task in overdueTasks) {
        cited.add(task.id);
        buffer.writeln(
          '- ${task.title} (was due ${_formatDateTimeShort(task.deadline!.toLocal())}, ${task.priority.name}, ~${task.estimatedMinutes} min)',
        );
      }
    }

    if (missedBlocks.isNotEmpty) {
      if (buffer.isNotEmpty) buffer.writeln();
      buffer.writeln('Incomplete earlier blocks today (${missedBlocks.length}):');
      for (final block in missedBlocks) {
        if (!cited.contains(block.taskId) &&
            activeTasks.any((t) => t.id == block.taskId)) {
          cited.add(block.taskId);
        }
        buffer.writeln(
          '- ${block.title} (${_formatClock(block.startTime.toLocal())}–${_formatClock(block.endTime.toLocal())})',
        );
      }
    }

    return AssistantReply(
      content: buffer.toString().trim(),
      citedTaskIds: cited,
      usedCloudAi: false,
      providerNote: providerNote,
    );
  }

  AssistantReply _respondApproachingDeadlines({
    required List<TaskItem> activeTasks,
    required DateTime now,
    required String providerNote,
  }) {
    final withDeadlines = activeTasks.where((t) => t.deadline != null).toList()
      ..sort((a, b) => a.deadline!.compareTo(b.deadline!));

    if (withDeadlines.isEmpty) {
      return AssistantReply(
        content:
            'None of your ${activeTasks.length} active tasks currently have a deadline assigned.',
        citedTaskIds: const [],
        usedCloudAi: false,
        providerNote: providerNote,
      );
    }

    final cited = <String>[];
    final buffer = StringBuffer()
      ..writeln('Active tasks ordered by deadline:');
    for (final task in withDeadlines.take(8)) {
      cited.add(task.id);
      final dl = task.deadline!.toLocal();
      final statusTag = dl.isBefore(now) ? 'OVERDUE' : _relativeDayTag(dl, now);
      buffer.writeln(
        '- ${task.title}: ${_formatDateTimeShort(dl)} ($statusTag, ${task.priority.name})',
      );
    }

    final undatedCount = activeTasks.length - withDeadlines.length;
    if (undatedCount > 0) {
      buffer.writeln(
        '\n$undatedCount additional active ${undatedCount == 1 ? 'task has' : 'tasks have'} no deadline set.',
      );
    }

    return AssistantReply(
      content: buffer.toString().trim(),
      citedTaskIds: cited,
      usedCloudAi: false,
      providerNote: providerNote,
    );
  }

  AssistantReply _respondCategory({
    required TaskCategory category,
    required List<TaskItem> activeTasks,
    required UserPreferences preferences,
    required DateTime now,
    required String providerNote,
  }) {
    final matching = _sortBySmartScore(
      activeTasks.where((t) => t.category == category).toList(),
      preferences,
      now,
    );

    if (matching.isEmpty) {
      return AssistantReply(
        content: 'You have no active tasks in the ${category.name} category.',
        citedTaskIds: const [],
        usedCloudAi: false,
        providerNote: providerNote,
      );
    }

    final cited = <String>[];
    final buffer = StringBuffer()
      ..writeln('Active ${category.name} tasks (${matching.length}):');
    for (final task in matching) {
      cited.add(task.id);
      buffer.writeln(
        '- ${task.title} (${task.priority.name}, ~${task.estimatedMinutes} min${_deadlineSuffix(task, now)})',
      );
    }

    return AssistantReply(
      content: buffer.toString().trim(),
      citedTaskIds: cited,
      usedCloudAi: false,
      providerNote: providerNote,
    );
  }

  AssistantReply _respondTodayFocus({
    required List<TaskItem> activeTasks,
    required List<ScheduleBlock> todaySchedule,
    required UserPreferences preferences,
    required DateTime now,
    required String providerNote,
  }) {
    final cited = <String>[];
    final taskIds = {for (final t in activeTasks) t.id};
    final buffer = StringBuffer();

    final remainingBlocks = todaySchedule
        .where((b) => !b.isCompleted)
        .toList()
      ..sort((a, b) => a.startTime.compareTo(b.startTime));

    if (remainingBlocks.isNotEmpty) {
      buffer.writeln('Remaining blocks on today\'s schedule:');
      for (final block in remainingBlocks) {
        if (taskIds.contains(block.taskId) && !cited.contains(block.taskId)) {
          cited.add(block.taskId);
        }
        buffer.writeln(
          '- ${_formatClock(block.startTime.toLocal())}–${_formatClock(block.endTime.toLocal())}: ${block.title}',
        );
      }
    }

    final dueOrOverdue = activeTasks
        .where((t) => _isOverdueAt(t, now) || _isDueOnDate(t, now))
        .toList();
    final topScored = _sortBySmartScore(
      dueOrOverdue.isNotEmpty ? dueOrOverdue : activeTasks,
      preferences,
      now,
    ).take(5);

    if (topScored.isNotEmpty) {
      if (buffer.isNotEmpty) buffer.writeln();
      buffer.writeln(
        dueOrOverdue.isNotEmpty
            ? 'Top urgent tasks for today:'
            : 'Top recommended active tasks right now:',
      );
      for (final task in topScored) {
        if (!cited.contains(task.id)) cited.add(task.id);
        buffer.writeln(
          '- ${task.title} (${task.priority.name}, ~${task.estimatedMinutes} min${_deadlineSuffix(task, now)})',
        );
      }
    } else if (remainingBlocks.isEmpty) {
      buffer.write('You have no active tasks or remaining blocks scheduled for today.');
    }

    return AssistantReply(
      content: buffer.toString().trim(),
      citedTaskIds: cited,
      usedCloudAi: false,
      providerNote: providerNote,
    );
  }

  AssistantReply _respondGeneralSummary({
    required List<TaskItem> tasks,
    required List<TaskItem> activeTasks,
    required List<ScheduleBlock> todaySchedule,
    required UserPreferences preferences,
    required DateTime now,
    required String providerNote,
  }) {
    final completedCount =
        tasks.where((t) => t.status == TaskStatus.completed).length;
    final overdueCount = activeTasks.where((t) => _isOverdueAt(t, now)).length;
    final topTasks =
        _sortBySmartScore(activeTasks, preferences, now).take(3).toList();
    final cited = topTasks.map((t) => t.id).toList();

    final buffer = StringBuffer()
      ..writeln(
        'Here is your current workspace snapshot: ${activeTasks.length} active tasks ($completedCount completed, $overdueCount overdue) and ${todaySchedule.length} scheduled blocks today.',
      );

    if (topTasks.isNotEmpty) {
      buffer.writeln('\nHighest-priority active tasks:');
      for (final task in topTasks) {
        buffer.writeln(
          '- ${task.title} (${task.priority.name}, ~${task.estimatedMinutes} min${_deadlineSuffix(task, now)})',
        );
      }
    }

    return AssistantReply(
      content: buffer.toString().trim(),
      citedTaskIds: cited,
      usedCloudAi: false,
      providerNote: providerNote,
    );
  }

  List<TaskItem> _sortBySmartScore(
    List<TaskItem> tasks,
    UserPreferences preferences,
    DateTime now,
  ) {
    final copy = List<TaskItem>.from(tasks);
    copy.sort((a, b) {
      final scoreA = _plannerEngine
          .scoreTask(a, preferences: preferences, now: now)
          .total;
      final scoreB = _plannerEngine
          .scoreTask(b, preferences: preferences, now: now)
          .total;
      return scoreB.compareTo(scoreA);
    });
    return copy;
  }

  int? _extractAvailableMinutes(String lower) {
    final hrMatch = RegExp(
      r'\b(\d+(?:\.\d+)?)\s*(?:hours?|hrs?)\b',
    ).firstMatch(lower);
    if (hrMatch != null) {
      final hours = double.tryParse(hrMatch.group(1)!);
      if (hours != null && hours > 0) {
        return (hours * 60).round();
      }
    }
    final minMatch = RegExp(r'\b(\d+)\s*(?:minutes?|mins?)\b').firstMatch(lower);
    if (minMatch != null) {
      final mins = int.tryParse(minMatch.group(1)!);
      if (mins != null && mins > 0) return mins;
    }
    return null;
  }

  TaskCategory? _extractCategoryFilter(String lower) {
    for (final category in TaskCategory.values) {
      if (RegExp('\\b${category.name}\\b').hasMatch(lower)) {
        return category;
      }
    }
    return null;
  }

  bool _isOverdueAt(TaskItem task, DateTime now) {
    if (task.status == TaskStatus.completed || task.deadline == null) {
      return false;
    }
    return task.deadline!.toLocal().isBefore(now);
  }

  bool _isDueOnDate(TaskItem task, DateTime date) {
    if (task.deadline == null) return false;
    final dl = task.deadline!.toLocal();
    return dl.year == date.year &&
        dl.month == date.month &&
        dl.day == date.day;
  }

  String _deadlineSuffix(TaskItem task, DateTime now) {
    final dl = task.deadline?.toLocal();
    if (dl == null) return '';
    final tag = dl.isBefore(now) ? 'overdue' : _relativeDayTag(dl, now);
    return ', due ${_formatDateTimeShort(dl)} ($tag)';
  }

  String _relativeDayTag(DateTime target, DateTime now) {
    final targetDate = DateTime(target.year, target.month, target.day);
    final todayDate = DateTime(now.year, now.month, now.day);
    final diff = targetDate.difference(todayDate).inDays;
    if (diff == 0) return 'today';
    if (diff == 1) return 'tomorrow';
    if (diff > 1) return 'in $diff days';
    return '${-diff} days ago';
  }

  String _stripCodeFences(String raw) {
    var text = raw.trim();
    if (text.startsWith('```')) {
      text = text.replaceFirst(
        RegExp(r'^```(?:json)?\s*', caseSensitive: false),
        '',
      );
      text = text.replaceFirst(RegExp(r'\s*```$'), '');
    }
    return text.trim();
  }

  String _formatDate(DateTime dt) =>
      '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';

  String _formatClock(DateTime dt) =>
      '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';

  String _formatDateTimeShort(DateTime dt) =>
      '${_formatDate(dt)} ${_formatClock(dt)}';

  String _formatLocalIso(DateTime dt) =>
      '${_formatDate(dt)}T${_formatClock(dt)}:${dt.second.toString().padLeft(2, '0')}';

  String _formatMinutesOfDay(int minutes) {
    final clamped = minutes.clamp(0, 1440);
    final h = (clamped ~/ 60).toString().padLeft(2, '0');
    final m = (clamped % 60).toString().padLeft(2, '0');
    return '$h:$m';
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
