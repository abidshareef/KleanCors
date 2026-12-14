import 'package:flutter_test/flutter_test.dart';
import 'package:klean_cors/domain/models/task_item.dart';
import 'package:klean_cors/services/ai/offline_task_parser.dart';

void main() {
  const parser = OfflineTaskParser();

  // Monday, December 14, 2026 at 10:00 AM local time.
  final mondayMorning = DateTime(2026, 12, 14, 10, 0);

  group('OfflineTaskParser', () {
    test('extracts multiple coordinated tasks with accurate relative dates', () {
      const input =
          'Submit the machine learning assignment by Friday and prepare for the database viva next Monday.';

      final result = parser.parse(inputText: input, now: mondayMorning);

      expect(result.usedCloudAi, isFalse);
      expect(result.tasks.length, 2);

      final first = result.tasks[0];
      expect(first.title, 'Submit the machine learning assignment');
      expect(first.deadline, DateTime(2026, 12, 18, 17, 0)); // Friday Dec 18
      expect(first.hasExplicitTime, isFalse);
      expect(first.deadlineUnclear, isFalse);
      expect(first.category, TaskCategory.academic);
      expect(first.priority, TaskPriority.high);

      final second = result.tasks[1];
      expect(second.title, 'Prepare for the database viva');
      expect(second.deadline, DateTime(2026, 12, 21, 17, 0)); // Next Monday Dec 21
      expect(second.hasExplicitTime, isFalse);
      expect(second.deadlineUnclear, isFalse);
      expect(second.category, TaskCategory.academic);
      expect(second.priority, TaskPriority.high);
    });

    test('resolves local timezone relative dates: today, tomorrow, by Friday, next Monday, Dec 20', () {
      final result = parser.parse(
        inputText: [
          'Call advisor today',
          'Review draft tomorrow at 9:30 am',
          'Upload slides by Friday',
          'Meet team next Monday',
          'Submit portfolio Dec 20',
        ].join('\n'),
        now: mondayMorning,
      );

      expect(result.tasks.length, 5);
      expect(result.tasks[0].deadline, DateTime(2026, 12, 14, 17, 0));
      expect(result.tasks[0].deadline!.isUtc, isFalse);

      expect(result.tasks[1].deadline, DateTime(2026, 12, 15, 9, 30));
      expect(result.tasks[1].hasExplicitTime, isTrue);

      expect(result.tasks[2].deadline, DateTime(2026, 12, 18, 17, 0));
      expect(result.tasks[3].deadline, DateTime(2026, 12, 21, 17, 0));
      expect(result.tasks[4].deadline, DateTime(2026, 12, 20, 17, 0));
    });

    test('handles late-evening "today" without setting deadline in the past', () {
      final mondayEvening = DateTime(2026, 12, 14, 20, 30);
      final result = parser.parse(
        inputText: 'Pay electricity bill today',
        now: mondayEvening,
      );

      expect(result.tasks.length, 1);
      expect(result.tasks.first.deadline, DateTime(2026, 12, 14, 23, 59));
    });

    test('never invents dates for ambiguous input and asks for clarification', () {
      final result = parser.parse(
        inputText: 'Finish slides soon',
        now: mondayMorning,
      );

      expect(result.tasks.length, 1);
      final draft = result.tasks.first;
      expect(draft.title, 'Finish slides');
      expect(draft.deadline, isNull);
      expect(draft.deadlineUnclear, isTrue);
      expect(draft.clarificationQuestion, isNotNull);
      expect(result.clarificationsNeeded, isNotEmpty);
    });

    test('handles empty and whitespace-only input safely', () {
      final emptyResult = parser.parse(inputText: '', now: mondayMorning);
      expect(emptyResult.tasks, isEmpty);
      expect(emptyResult.clarificationsNeeded, isEmpty);
      expect(emptyResult.usedCloudAi, isFalse);

      final spaceResult = parser.parse(
        inputText: '   \n\t  ',
        now: mondayMorning,
      );
      expect(spaceResult.tasks, isEmpty);
      expect(spaceResult.clarificationsNeeded, isEmpty);
    });

    test('extracts explicit durations and ignores invalid calendar dates', () {
      final result = parser.parse(
        inputText: 'Write thesis chapter for 2 hours\nCheck report 2026-02-31',
        now: mondayMorning,
      );

      expect(result.tasks.length, 2);
      expect(result.tasks[0].estimatedMinutes, 120);
      expect(result.tasks[1].deadline, isNull);
      expect(result.tasks[1].deadlineUnclear, isTrue);
    });

    test('does not split paired verbs sharing one object', () {
      final result = parser.parse(
        inputText: 'Clean and organize desk tomorrow',
        now: mondayMorning,
      );

      expect(result.tasks.length, 1);
      expect(result.tasks.first.title, 'Clean and organize desk');
      expect(result.tasks.first.deadline, DateTime(2026, 12, 15, 17, 0));
    });
  });
}
