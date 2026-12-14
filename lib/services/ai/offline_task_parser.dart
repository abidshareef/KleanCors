import '../../domain/models/task_item.dart';
import 'extraction_models.dart';

/// Deterministic offline parser that extracts structured [ExtractedTaskDraft]
/// entries from plain text, OCR text, or voice transcripts without inventing
/// missing or ambiguous deadlines.
class OfflineTaskParser {
  const OfflineTaskParser();

  static const Set<String> _actionVerbs = {
    'submit',
    'prepare',
    'complete',
    'finish',
    'review',
    'study',
    'read',
    'write',
    'send',
    'email',
    'call',
    'meet',
    'schedule',
    'buy',
    'pick',
    'clean',
    'fix',
    'update',
    'deploy',
    'test',
    'practice',
    'attend',
    'book',
    'pay',
    'renew',
    'check',
    'create',
    'build',
    'draft',
    'revise',
    'organize',
    'plan',
    'workout',
    'exercise',
    'run',
    'walk',
    'meditate',
    'cook',
    'outline',
    'research',
    'upload',
    'sign',
    'print',
    'pack',
    'drop',
    'visit',
    'take',
    'do',
    'make',
    'start',
    'continue',
    'finalize',
    'confirm',
    'reply',
    'answer',
    'cleanse',
    'refactor',
    'debug',
  };

  static const List<String> _ambiguousTimePhrases = [
    'sometime next week',
    'sometime this week',
    'sometime soon',
    'as soon as possible',
    'at some point',
    'when possible',
    'next few days',
    'in a few days',
    'around next month',
    'before long',
    'eventually',
    'sometime',
    'whenever',
    'soon',
    'later',
    'asap',
    'tbd',
  ];

  static const Map<String, int> _monthMap = {
    'jan': 1,
    'january': 1,
    'feb': 2,
    'february': 2,
    'mar': 3,
    'march': 3,
    'apr': 4,
    'april': 4,
    'may': 5,
    'jun': 6,
    'june': 6,
    'jul': 7,
    'july': 7,
    'aug': 8,
    'august': 8,
    'sep': 9,
    'sept': 9,
    'september': 9,
    'oct': 10,
    'october': 10,
    'nov': 11,
    'november': 11,
    'dec': 12,
    'december': 12,
  };

  static const Map<String, int> _weekdayMap = {
    'mon': DateTime.monday,
    'monday': DateTime.monday,
    'tue': DateTime.tuesday,
    'tues': DateTime.tuesday,
    'tuesday': DateTime.tuesday,
    'wed': DateTime.wednesday,
    'wednesday': DateTime.wednesday,
    'thu': DateTime.thursday,
    'thur': DateTime.thursday,
    'thurs': DateTime.thursday,
    'thursday': DateTime.thursday,
    'fri': DateTime.friday,
    'friday': DateTime.friday,
    'sat': DateTime.saturday,
    'saturday': DateTime.saturday,
    'sun': DateTime.sunday,
    'sunday': DateTime.sunday,
  };

  /// Parses [inputText] deterministically into an [ExtractionResult] using
  /// [now] in local wall-clock time as the anchor for relative dates.
  ExtractionResult parse({
    required String inputText,
    required DateTime now,
    String? providerNote,
  }) {
    final trimmed = inputText.trim();
    if (trimmed.isEmpty) {
      return ExtractionResult(
        tasks: const [],
        clarificationsNeeded: const [],
        sourceSummary: 'No input text provided.',
        usedCloudAi: false,
        providerNote: providerNote,
      );
    }

    final localNow = now.toLocal();
    final clauses = _splitIntoTaskClauses(trimmed);
    final drafts = <ExtractedTaskDraft>[];
    final clarifications = <String>[];

    for (var i = 0; i < clauses.length; i++) {
      final clause = clauses[i];
      final draft = _parseSingleClause(
        clause: clause,
        index: i,
        now: localNow,
      );
      drafts.add(draft);
      if (draft.clarificationQuestion != null &&
          draft.clarificationQuestion!.trim().isNotEmpty) {
        clarifications.add(draft.clarificationQuestion!.trim());
      }
    }

    final summary = drafts.isEmpty
        ? 'No actionable tasks were detected.'
        : 'Extracted ${drafts.length} ${drafts.length == 1 ? 'task' : 'tasks'} locally.';

    return ExtractionResult(
      tasks: drafts,
      clarificationsNeeded: clarifications,
      sourceSummary: summary,
      usedCloudAi: false,
      providerNote: providerNote,
    );
  }

  List<String> _splitIntoTaskClauses(String input) {
    final normalized = input.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    final primaryChunks = <String>[];

    for (final line in normalized.split('\n')) {
      final strippedLine = _stripListMarker(line.trim());
      if (strippedLine.isEmpty) continue;
      for (final semi in strippedLine.split(';')) {
        final s = semi.trim();
        if (s.isNotEmpty) {
          primaryChunks.add(s);
        }
      }
    }

    final result = <String>[];
    for (final chunk in primaryChunks) {
      // Split sentences on period/exclamation/question followed by whitespace,
      // avoiding decimal numbers like "1.5 hours".
      final sentences = chunk.split(RegExp(r'(?<=[.!?])\s+(?=[A-Za-z])'));
      for (final sentence in sentences) {
        result.addAll(_splitCoordinatedClauses(sentence));
      }
    }

    return result
        .map(_stripListMarker)
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
  }

  List<String> _splitCoordinatedClauses(String sentence) {
    final trimmed = sentence.trim();
    if (trimmed.isEmpty) return const [];

    final separatorPattern = RegExp(
      r'(?:,\s*then\s+|,\s*and\s+|\s+and\s+|\s+then\s+)',
      caseSensitive: false,
    );

    final matches = separatorPattern.allMatches(trimmed).toList();
    if (matches.isEmpty) return [trimmed];

    final segments = <String>[];
    var start = 0;

    for (final match in matches) {
      final leftCandidate = trimmed.substring(start, match.start).trim();
      final rightCandidate = trimmed.substring(match.end).trim();

      if (_shouldSplitClause(leftCandidate, rightCandidate)) {
        if (leftCandidate.isNotEmpty) {
          segments.add(leftCandidate);
        }
        start = match.end;
      }
    }

    final tail = trimmed.substring(start).trim();
    if (tail.isNotEmpty) {
      segments.add(tail);
    }

    return segments.isEmpty ? [trimmed] : segments;
  }

  bool _shouldSplitClause(String left, String right) {
    if (left.isEmpty || right.isEmpty) return false;
    final leftWords = left.split(RegExp(r'\s+'));
    // Avoid splitting paired verbs sharing one object, e.g. "Clean and organize desk".
    if (leftWords.length < 2) return false;

    final rightStartsWithVerb = _startsWithActionVerb(right);
    if (rightStartsWithVerb) return true;

    final leftHasTime = _hasTemporalMarker(left);
    final rightHasTime = _hasTemporalMarker(right);
    return leftHasTime && rightHasTime;
  }

  bool _startsWithActionVerb(String text) {
    var cleaned = text.trim().toLowerCase();
    for (final prefix in const ['also ', 'please ', 'to ', 'need to ', 'must ', 'should ']) {
      if (cleaned.startsWith(prefix)) {
        cleaned = cleaned.substring(prefix.length).trimLeft();
        break;
      }
    }
    final firstWordMatch = RegExp(r'^([a-z]+)').firstMatch(cleaned);
    if (firstWordMatch == null) return false;
    return _actionVerbs.contains(firstWordMatch.group(1));
  }

  bool _hasTemporalMarker(String text) {
    final lower = text.toLowerCase();
    if (RegExp(
      r'\b(today|tomorrow|tmrw|tonight|monday|mon|tuesday|tue|tues|wednesday|wed|thursday|thu|thur|thurs|friday|fri|saturday|sat|sunday|sun|noon|midnight)\b',
    ).hasMatch(lower)) {
      return true;
    }
    if (RegExp(r'\b\d{4}-\d{2}-\d{2}\b').hasMatch(lower)) return true;
    if (RegExp(r'\b\d{1,2}(?::\d{2})?\s*(?:am|pm)\b').hasMatch(lower)) {
      return true;
    }
    return false;
  }

  String _stripListMarker(String text) {
    return text
        .replaceFirst(RegExp(r'^[\-\*•]+\s*'), '')
        .replaceFirst(RegExp(r'^\d+[.)]\s*'), '')
        .trim();
  }

  ExtractedTaskDraft _parseSingleClause({
    required String clause,
    required int index,
    required DateTime now,
  }) {
    final dateResolution = _resolveDateAndTime(clause, now);
    final durationResolution = _extractExplicitDurationMinutes(clause);

    var title = clause;
    for (final span in [
      ...dateResolution.matchedSpans,
      ...durationResolution.matchedSpans,
    ]) {
      title = title.replaceAll(span, ' ');
    }

    title = _cleanTitle(title);
    if (title.isEmpty) {
      title = _cleanTitle(clause);
    }

    final category = _inferCategory(clause);
    final estimatedMinutes =
        durationResolution.minutes ?? _inferEstimatedMinutes(clause, category);
    final priority = _inferPriority(
      clause,
      deadline: dateResolution.deadline,
      now: now,
    );
    final nextSteps = _buildNextSteps(title, category);

    String? clarificationQuestion;
    var deadlineUnclear = false;

    if (dateResolution.deadline == null) {
      deadlineUnclear = true;
      if (dateResolution.ambiguousPhrase != null) {
        clarificationQuestion =
            'When is "$title" due? ("${dateResolution.ambiguousPhrase}" has no exact date.)';
      } else {
        clarificationQuestion =
            'Does "$title" have a specific target date or deadline?';
      }
    }

    final description = title.toLowerCase() == clause.trim().toLowerCase()
        ? ''
        : clause.trim();

    return ExtractedTaskDraft(
      id: 'offline_draft_${index + 1}',
      title: title,
      description: description,
      deadline: dateResolution.deadline,
      hasExplicitTime: dateResolution.hasExplicitTime,
      deadlineUnclear: deadlineUnclear,
      clarificationQuestion: clarificationQuestion,
      priority: priority,
      category: category,
      estimatedMinutes: estimatedMinutes,
      nextSteps: nextSteps,
    );
  }

  _DateResolution _resolveDateAndTime(String clause, DateTime now) {
    final matchedSpans = <String>[];
    final lower = clause.toLowerCase();

    final timeMatch = _extractTime(clause);
    if (timeMatch.matchedSpan != null) {
      matchedSpans.add(timeMatch.matchedSpan!);
    }

    DateTime? dateOnly;
    bool isTonight = false;

    // 1. ISO date: YYYY-MM-DD or YYYY/MM/DD
    final isoMatch = RegExp(r'\b(\d{4})[-/](\d{1,2})[-/](\d{1,2})\b')
        .firstMatch(clause);
    if (isoMatch != null) {
      final y = int.parse(isoMatch.group(1)!);
      final m = int.parse(isoMatch.group(2)!);
      final d = int.parse(isoMatch.group(3)!);
      final candidate = _safeDate(y, m, d);
      if (candidate != null) {
        dateOnly = candidate;
        _captureWithLeadingPrep(clause, isoMatch, matchedSpans);
      }
    }

    // 2. Month Day [, Year] (e.g. "Dec 20", "December 20, 2026")
    if (dateOnly == null) {
      final monthNames = _monthMap.keys.join('|');
      final mdyMatch = RegExp(
        '\\b($monthNames)\\.?\\s+(\\d{1,2})(?:st|nd|rd|th)?(?:,?\\s*(\\d{4}))?\\b',
        caseSensitive: false,
      ).firstMatch(clause);
      if (mdyMatch != null) {
        final month = _monthMap[mdyMatch.group(1)!.toLowerCase()]!;
        final day = int.parse(mdyMatch.group(2)!);
        final explicitYear = mdyMatch.group(3) != null
            ? int.parse(mdyMatch.group(3)!)
            : null;
        final year = explicitYear ?? _inferYearForMonthDay(month, day, now);
        final candidate = _safeDate(year, month, day);
        if (candidate != null) {
          dateOnly = candidate;
          _captureWithLeadingPrep(clause, mdyMatch, matchedSpans);
        }
      }
    }

    // 3. Day Month [Year] (e.g. "20 Dec", "20 December 2026")
    if (dateOnly == null) {
      final monthNames = _monthMap.keys.join('|');
      final dmyMatch = RegExp(
        '\\b(\\d{1,2})(?:st|nd|rd|th)?\\s+(?:of\\s+)?($monthNames)\\.?(?:,?\\s*(\\d{4}))?\\b',
        caseSensitive: false,
      ).firstMatch(clause);
      if (dmyMatch != null) {
        final day = int.parse(dmyMatch.group(1)!);
        final month = _monthMap[dmyMatch.group(2)!.toLowerCase()]!;
        final explicitYear = dmyMatch.group(3) != null
            ? int.parse(dmyMatch.group(3)!)
            : null;
        final year = explicitYear ?? _inferYearForMonthDay(month, day, now);
        final candidate = _safeDate(year, month, day);
        if (candidate != null) {
          dateOnly = candidate;
          _captureWithLeadingPrep(clause, dmyMatch, matchedSpans);
        }
      }
    }

    // 4. "day after tomorrow"
    if (dateOnly == null) {
      final datMatch = RegExp(
        r'\b(?:the\s+)?day\s+after\s+tomorrow\b',
        caseSensitive: false,
      ).firstMatch(clause);
      if (datMatch != null) {
        dateOnly = DateTime(now.year, now.month, now.day)
            .add(const Duration(days: 2));
        _captureWithLeadingPrep(clause, datMatch, matchedSpans);
      }
    }

    // 5. "tomorrow" / "tmrw"
    if (dateOnly == null) {
      final tmrwMatch = RegExp(
        r'\b(?:tomorrow|tmrw)\b',
        caseSensitive: false,
      ).firstMatch(clause);
      if (tmrwMatch != null) {
        dateOnly = DateTime(now.year, now.month, now.day)
            .add(const Duration(days: 1));
        _captureWithLeadingPrep(clause, tmrwMatch, matchedSpans);
      }
    }

    // 6. "tonight" / "today"
    if (dateOnly == null) {
      final tonightMatch = RegExp(r'\btonight\b', caseSensitive: false)
          .firstMatch(clause);
      if (tonightMatch != null) {
        dateOnly = DateTime(now.year, now.month, now.day);
        isTonight = true;
        matchedSpans.add(tonightMatch.group(0)!);
      } else {
        final todayMatch = RegExp(r'\btoday\b', caseSensitive: false)
            .firstMatch(clause);
        if (todayMatch != null) {
          dateOnly = DateTime(now.year, now.month, now.day);
          _captureWithLeadingPrep(clause, todayMatch, matchedSpans);
        }
      }
    }

    // 7. "in N days / weeks"
    if (dateOnly == null) {
      final relMatch = RegExp(
        r'\bin\s+(\d+)\s+(day|days|week|weeks)\b',
        caseSensitive: false,
      ).firstMatch(clause);
      if (relMatch != null) {
        final count = int.parse(relMatch.group(1)!);
        final unit = relMatch.group(2)!.toLowerCase();
        final days = unit.startsWith('week') ? count * 7 : count;
        dateOnly = DateTime(now.year, now.month, now.day)
            .add(Duration(days: days));
        matchedSpans.add(relMatch.group(0)!);
      }
    }

    // 8. Weekday phrases ("by Friday", "next Monday", "this Wednesday", "on Tuesday")
    if (dateOnly == null) {
      final weekdayKeys = _weekdayMap.keys.join('|');
      final wdMatch = RegExp(
        '\\b(?:(by|on|before|due|this|next)\\s+)?($weekdayKeys)\\b',
        caseSensitive: false,
      ).firstMatch(clause);
      if (wdMatch != null) {
        final modifier = wdMatch.group(1)?.toLowerCase();
        final targetWeekday = _weekdayMap[wdMatch.group(2)!.toLowerCase()]!;
        var delta = (targetWeekday - now.weekday + 7) % 7;
        if (modifier == 'next' && delta == 0) {
          delta = 7;
        }
        dateOnly = DateTime(now.year, now.month, now.day)
            .add(Duration(days: delta));
        _captureWithLeadingPrep(clause, wdMatch, matchedSpans);
      }
    }

    // 9. Explicit time without any date -> do not assume if ambiguous phrase present;
    // otherwise anchor to today (or tomorrow if that clock time has already passed).
    String? ambiguousPhrase;
    for (final phrase in _ambiguousTimePhrases) {
      final ambMatch = RegExp(
        '\\b${RegExp.escape(phrase)}\\b',
        caseSensitive: false,
      ).firstMatch(lower);
      if (ambMatch != null) {
        ambiguousPhrase = clause.substring(ambMatch.start, ambMatch.end);
        if (dateOnly == null) {
          matchedSpans.add(ambiguousPhrase);
        }
        break;
      }
    }

    if (dateOnly == null && timeMatch.hasExplicitTime && ambiguousPhrase == null) {
      final todayCandidate = DateTime(
        now.year,
        now.month,
        now.day,
        timeMatch.hour!,
        timeMatch.minute!,
      );
      final resolved = todayCandidate.isBefore(now)
          ? todayCandidate.add(const Duration(days: 1))
          : todayCandidate;
      return _DateResolution(
        deadline: resolved,
        hasExplicitTime: true,
        matchedSpans: matchedSpans,
      );
    }

    if (dateOnly == null) {
      return _DateResolution(
        deadline: null,
        hasExplicitTime: false,
        ambiguousPhrase: ambiguousPhrase,
        matchedSpans: matchedSpans,
      );
    }

    final int hour;
    final int minute;
    if (timeMatch.hour != null && timeMatch.minute != null) {
      hour = timeMatch.hour!;
      minute = timeMatch.minute!;
    } else if (isTonight) {
      final defaultTonight = DateTime(dateOnly.year, dateOnly.month, dateOnly.day, 21, 0);
      if (defaultTonight.isBefore(now)) {
        hour = 23;
        minute = 59;
      } else {
        hour = 21;
        minute = 0;
      }
    } else if (dateOnly.year == now.year &&
        dateOnly.month == now.month &&
        dateOnly.day == now.day) {
      final defaultToday = DateTime(dateOnly.year, dateOnly.month, dateOnly.day, 17, 0);
      if (defaultToday.isBefore(now)) {
        hour = 23;
        minute = 59;
      } else {
        hour = 17;
        minute = 0;
      }
    } else {
      hour = 17;
      minute = 0;
    }

    return _DateResolution(
      deadline: DateTime(dateOnly.year, dateOnly.month, dateOnly.day, hour, minute),
      hasExplicitTime: timeMatch.hasExplicitTime,
      matchedSpans: matchedSpans,
    );
  }

  void _captureWithLeadingPrep(
    String clause,
    RegExpMatch match,
    List<String> spans,
  ) {
    final prefix = clause.substring(0, match.start);
    final prepMatch = RegExp(
      r'(?:^|\s)(by|on|before|due(?:\s+on)?|due\s+by|for|until)\s*$',
      caseSensitive: false,
    ).firstMatch(prefix);
    if (prepMatch != null) {
      final fullStart = prepMatch.start +
          (prefix.substring(prepMatch.start).startsWith(RegExp(r'\s')) ? 1 : 0);
      spans.add(clause.substring(fullStart, match.end));
    } else {
      spans.add(match.group(0)!);
    }
  }

  DateTime? _safeDate(int year, int month, int day) {
    if (year < 2000 || year > 2100 || month < 1 || month > 12 || day < 1 || day > 31) {
      return null;
    }
    final candidate = DateTime(year, month, day);
    if (candidate.year != year || candidate.month != month || candidate.day != day) {
      return null;
    }
    return candidate;
  }

  int _inferYearForMonthDay(int month, int day, DateTime now) {
    final thisYear = DateTime(now.year, month, day);
    final today = DateTime(now.year, now.month, now.day);
    if (thisYear.isBefore(today.subtract(const Duration(days: 1)))) {
      return now.year + 1;
    }
    return now.year;
  }

  _TimeExtraction _extractTime(String clause) {
    // 1. 12-hour with optional minutes: "5 pm", "5:30 pm", "at 9:00 am", "by 5 pm"
    final amPmMatch = RegExp(
      r'\b(?:(?:at|by|before)\s+)?(\d{1,2})(?::(\d{2}))?\s*(am|pm)\b',
      caseSensitive: false,
    ).firstMatch(clause);
    if (amPmMatch != null) {
      var hour = int.parse(amPmMatch.group(1)!);
      final minute = amPmMatch.group(2) != null ? int.parse(amPmMatch.group(2)!) : 0;
      final meridiem = amPmMatch.group(3)!.toLowerCase();
      if (hour >= 1 && hour <= 12 && minute >= 0 && minute <= 59) {
        if (meridiem == 'pm' && hour < 12) hour += 12;
        if (meridiem == 'am' && hour == 12) hour = 0;
        return _TimeExtraction(
          hour: hour,
          minute: minute,
          hasExplicitTime: true,
          matchedSpan: amPmMatch.group(0)!,
        );
      }
    }

    // 2. 24-hour HH:MM: "17:30", "at 09:00", "by 17:30"
    final h24Match = RegExp(
      r'\b(?:(?:at|by|before)\s+)?([01]?\d|2[0-3]):([0-5]\d)\b',
      caseSensitive: false,
    ).firstMatch(clause);
    if (h24Match != null) {
      final hour = int.parse(h24Match.group(1)!);
      final minute = int.parse(h24Match.group(2)!);
      return _TimeExtraction(
        hour: hour,
        minute: minute,
        hasExplicitTime: true,
        matchedSpan: h24Match.group(0)!,
      );
    }

    // 3. Named times
    final noonMatch = RegExp(r'\b(?:at\s+)?noon\b', caseSensitive: false)
        .firstMatch(clause);
    if (noonMatch != null) {
      return _TimeExtraction(
        hour: 12,
        minute: 0,
        hasExplicitTime: true,
        matchedSpan: noonMatch.group(0)!,
      );
    }

    final midnightMatch = RegExp(r'\b(?:at\s+)?midnight\b', caseSensitive: false)
        .firstMatch(clause);
    if (midnightMatch != null) {
      return _TimeExtraction(
        hour: 23,
        minute: 59,
        hasExplicitTime: true,
        matchedSpan: midnightMatch.group(0)!,
      );
    }

    final morningMatch = RegExp(r'\b(?:in\s+the\s+)?morning\b', caseSensitive: false)
        .firstMatch(clause);
    if (morningMatch != null) {
      return _TimeExtraction(
        hour: 9,
        minute: 0,
        hasExplicitTime: false,
        matchedSpan: morningMatch.group(0)!,
      );
    }

    final afternoonMatch = RegExp(r'\b(?:in\s+the\s+)?afternoon\b', caseSensitive: false)
        .firstMatch(clause);
    if (afternoonMatch != null) {
      return _TimeExtraction(
        hour: 14,
        minute: 0,
        hasExplicitTime: false,
        matchedSpan: afternoonMatch.group(0)!,
      );
    }

    final eveningMatch = RegExp(r'\b(?:in\s+the\s+)?evening\b', caseSensitive: false)
        .firstMatch(clause);
    if (eveningMatch != null) {
      return _TimeExtraction(
        hour: 18,
        minute: 0,
        hasExplicitTime: false,
        matchedSpan: eveningMatch.group(0)!,
      );
    }

    return const _TimeExtraction(hasExplicitTime: false);
  }

  _DurationExtraction _extractExplicitDurationMinutes(String clause) {
    final hrMatch = RegExp(
      r'\b(?:for\s+)?(\d+(?:\.\d+)?)\s*(?:hours?|hrs?)\b',
      caseSensitive: false,
    ).firstMatch(clause);
    if (hrMatch != null) {
      final hours = double.tryParse(hrMatch.group(1)!);
      if (hours != null && hours > 0) {
        final mins = (hours * 60).round().clamp(10, 480);
        return _DurationExtraction(
          minutes: mins,
          matchedSpans: [hrMatch.group(0)!],
        );
      }
    }

    final minMatch = RegExp(
      r'\b(?:for\s+)?(\d+)\s*(?:minutes?|mins?)\b',
      caseSensitive: false,
    ).firstMatch(clause);
    if (minMatch != null) {
      final mins = int.tryParse(minMatch.group(1)!);
      if (mins != null && mins > 0) {
        return _DurationExtraction(
          minutes: mins.clamp(5, 480),
          matchedSpans: [minMatch.group(0)!],
        );
      }
    }

    return const _DurationExtraction();
  }

  String _cleanTitle(String raw) {
    var text = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
    text = text.replaceFirst(
      RegExp(
        r'^(?:please\s+|remember\s+to\s+|need\s+to\s+|i\s+need\s+to\s+|must\s+|should\s+|don’t\s+forget\s+to\s+|dont\s+forget\s+to\s+)',
        caseSensitive: false,
      ),
      '',
    );
    text = text.replaceAll(RegExp(r'^[\s,;:\-]+|[\s,;:\-\.]+$'), '').trim();
    text = text
        .replaceFirst(
          RegExp(r'\s+(?:by|at|on|before|due|for|until)$', caseSensitive: false),
          '',
        )
        .trim();
    if (text.isEmpty) return '';
    return text[0].toUpperCase() + text.substring(1);
  }

  TaskCategory _inferCategory(String clause) {
    final lower = clause.toLowerCase();
    const academicTerms = [
      'assignment',
      'homework',
      'viva',
      'exam',
      'midterm',
      'final',
      'quiz',
      'lecture',
      'lab',
      'study',
      'course',
      'syllabus',
      'professor',
      'thesis',
      'dissertation',
      'essay',
      'chapter',
      'textbook',
      'semester',
      'class',
      'machine learning',
      'database',
      'paper',
    ];
    const workTerms = [
      'meeting',
      'client',
      'standup',
      'sprint',
      'deploy',
      'release',
      'ticket',
      'pull request',
      'invoice',
      'report',
      'presentation',
      'deck',
      'manager',
      'colleague',
      'project',
      'office',
      'interview',
      'resume',
      'budget',
      'quarterly',
    ];
    const healthTerms = [
      'gym',
      'workout',
      'run',
      'jog',
      'yoga',
      'meditate',
      'doctor',
      'dentist',
      'medication',
      'medicine',
      'clinic',
      'checkup',
      'therapy',
      'stretch',
      'fitness',
      'sleep',
      'hydrate',
    ];
    const personalTerms = [
      'groceries',
      'grocery',
      'shop',
      'buy',
      'clean',
      'laundry',
      'dishes',
      'cook',
      'dinner',
      'family',
      'friend',
      'birthday',
      'gift',
      'rent',
      'bill',
      'electricity',
      'bank',
      'tax',
      'travel',
      'flight',
      'passport',
      'home',
    ];

    final scores = <TaskCategory, int>{
      TaskCategory.academic: _countMatches(lower, academicTerms),
      TaskCategory.work: _countMatches(lower, workTerms),
      TaskCategory.health: _countMatches(lower, healthTerms),
      TaskCategory.personal: _countMatches(lower, personalTerms),
    };

    var bestCategory = TaskCategory.other;
    var bestScore = 0;
    for (final entry in scores.entries) {
      if (entry.value > bestScore) {
        bestScore = entry.value;
        bestCategory = entry.key;
      }
    }
    return bestCategory;
  }

  int _countMatches(String lower, List<String> terms) {
    var count = 0;
    for (final term in terms) {
      if (RegExp('\\b${RegExp.escape(term)}\\b').hasMatch(lower)) {
        count++;
      }
    }
    return count;
  }

  TaskPriority _inferPriority(
    String clause, {
    required DateTime? deadline,
    required DateTime now,
  }) {
    final lower = clause.toLowerCase();
    if (RegExp(
      r'\b(urgent|asap|critical|important|high priority|emergency|viva|exam|midterm|final|submit)\b',
    ).hasMatch(lower)) {
      return TaskPriority.high;
    }
    if (RegExp(
      r'\b(low priority|optional|whenever|maybe|someday|if time)\b',
    ).hasMatch(lower)) {
      return TaskPriority.low;
    }
    if (deadline != null) {
      final hours = deadline.difference(now).inHours;
      if (hours <= 48) return TaskPriority.high;
      if (hours <= 120) return TaskPriority.medium;
    }
    return TaskPriority.medium;
  }

  int _inferEstimatedMinutes(String clause, TaskCategory category) {
    final lower = clause.toLowerCase();
    if (RegExp(
      r'\b(assignment|thesis|dissertation|report|project|viva|exam|prepare|study|build|presentation)\b',
    ).hasMatch(lower)) {
      return 60;
    }
    if (RegExp(r'\b(email|reply|call|pay|renew|book|confirm|submit)\b')
        .hasMatch(lower)) {
      return 20;
    }
    return switch (category) {
      TaskCategory.academic => 45,
      TaskCategory.work => 45,
      TaskCategory.health => 30,
      TaskCategory.personal => 25,
      TaskCategory.other => 30,
    };
  }

  List<String> _buildNextSteps(String title, TaskCategory category) {
    switch (category) {
      case TaskCategory.academic:
        return [
          'Review requirements and materials for "$title"',
          'Work through core sections in a focused block',
          'Proofread and verify readiness before submission',
        ];
      case TaskCategory.work:
        return [
          'Confirm scope and deliverables for "$title"',
          'Complete the primary action item without distractions',
          'Share update or close out remaining follow-ups',
        ];
      case TaskCategory.health:
        return [
          'Set aside uninterrupted time and gear for "$title"',
          'Complete the session at a steady pace',
        ];
      case TaskCategory.personal:
      case TaskCategory.other:
        return [
          'Gather anything needed for "$title"',
          'Complete "$title" and mark it done',
        ];
    }
  }
}

class _DateResolution {
  const _DateResolution({
    required this.deadline,
    required this.hasExplicitTime,
    this.ambiguousPhrase,
    this.matchedSpans = const [],
  });

  final DateTime? deadline;
  final bool hasExplicitTime;
  final String? ambiguousPhrase;
  final List<String> matchedSpans;
}

class _TimeExtraction {
  const _TimeExtraction({
    this.hour,
    this.minute,
    required this.hasExplicitTime,
    this.matchedSpan,
  });

  final int? hour;
  final int? minute;
  final bool hasExplicitTime;
  final String? matchedSpan;
}

class _DurationExtraction {
  const _DurationExtraction({
    this.minutes,
    this.matchedSpans = const [],
  });

  final int? minutes;
  final List<String> matchedSpans;
}
