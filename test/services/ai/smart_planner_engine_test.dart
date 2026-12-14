import 'package:flutter_test/flutter_test.dart';
import 'package:klean_cors/domain/models/schedule_block.dart';
import 'package:klean_cors/domain/models/task_item.dart';
import 'package:klean_cors/domain/models/user_preferences.dart';
import 'package:klean_cors/services/ai/smart_planner_engine.dart';

void main() {
  const engine = SmartPlannerEngine();
  final now = DateTime(2026, 12, 14, 10, 7); // 10:07 AM local
  final today = DateTime(2026, 12, 14);
  final tomorrow = DateTime(2026, 12, 15);

  TaskItem makeTask({
    required String id,
    required String title,
    DateTime? deadline,
    TaskPriority priority = TaskPriority.medium,
    TaskCategory category = TaskCategory.other,
    TaskStatus status = TaskStatus.pending,
    int estimatedMinutes = 30,
  }) {
    return TaskItem(
      id: id,
      title: title,
      deadline: deadline,
      priority: priority,
      category: category,
      status: status,
      estimatedMinutes: estimatedMinutes,
      createdAt: now,
      updatedAt: now,
    );
  }

  group('SmartPlannerEngine', () {
    test('computes weighted score 0.5*U + 0.3*I + 0.2*E and overdue urgency boost',
        () {
      final prefs = UserPreferences(
        focusSessionMinutes: 25,
        preferredCategories: const [TaskCategory.academic],
      );

      final overdueHighAcademic = makeTask(
        id: 't1',
        title: 'Overdue ML lab',
        deadline: now.subtract(const Duration(hours: 2)),
        priority: TaskPriority.high,
        category: TaskCategory.academic,
        estimatedMinutes: 25,
      );

      final breakdown = engine.scoreTask(
        overdueHighAcademic,
        preferences: prefs,
        now: now,
      );

      // Overdue urgency = 100.
      // High (85) + preferredCategory (15) = 100.
      // Effort for 25 min == focusSessionMinutes (25): 100 - (25/25)*15 = 85.
      expect(breakdown.urgency, 100.0);
      expect(breakdown.importance, 100.0);
      expect(breakdown.effort, 85.0);
      final expectedTotal = double.parse(
        (0.5 * breakdown.urgency +
                0.3 * breakdown.importance +
                0.2 * breakdown.effort)
            .toStringAsFixed(2),
      );
      expect(breakdown.total, expectedTotal);

      final farLowOther = makeTask(
        id: 't2',
        title: 'Distant low task',
        deadline: now.add(const Duration(days: 40)),
        priority: TaskPriority.low,
        category: TaskCategory.other,
        estimatedMinutes: 180,
      );
      final farBreakdown = engine.scoreTask(
        farLowOther,
        preferences: prefs,
        now: now,
      );
      expect(farBreakdown.urgency, 15.0);
      expect(farBreakdown.importance, 25.0);
      expect(farBreakdown.total, lessThan(breakdown.total));
    });

    test('builds conflict-free schedule respecting working hours, breaks, and locked blocks',
        () {
      final prefs = UserPreferences(
        workingStartMinutes: 9 * 60, // 09:00
        workingEndMinutes: 13 * 60, // 13:00
        breakMinutes: 15,
        focusSessionMinutes: 30,
      );

      final locked = ScheduleBlock(
        id: 'locked-1',
        taskId: 't-locked',
        title: 'Locked Sync',
        startTime: DateTime(2026, 12, 15, 9, 30),
        endTime: DateTime(2026, 12, 15, 10, 30),
        isLocked: true,
      );

      final tasks = [
        makeTask(
          id: 't-locked',
          title: 'Locked Sync',
          priority: TaskPriority.high,
          estimatedMinutes: 60,
        ),
        makeTask(
          id: 't-1',
          title: 'Urgent Assignment',
          deadline: tomorrow.add(const Duration(hours: 17)),
          priority: TaskPriority.high,
          estimatedMinutes: 60,
        ),
        makeTask(
          id: 't-2',
          title: 'Quick Email',
          priority: TaskPriority.medium,
          estimatedMinutes: 25,
        ),
        makeTask(
          id: 't-done',
          title: 'Completed Task',
          priority: TaskPriority.high,
          status: TaskStatus.completed,
          estimatedMinutes: 30,
        ),
      ];

      final result = engine.generateDailySchedule(
        tasks: tasks,
        preferences: prefs,
        targetDate: tomorrow,
        now: now,
        existingLockedBlocks: [locked],
      );

      // t-locked and t-done must not be duplicated/scheduled.
      expect(
        result.blocks.map((b) => b.taskId),
        isNot(contains('t-locked')),
      );
      expect(
        result.blocks.map((b) => b.taskId),
        isNot(contains('t-done')),
      );
      expect(result.blocks.length, 2);

      // Urgent Assignment (60 min) cannot fit before 09:30 with 15 min break
      // (09:00-10:00 + 15m overlaps locked 09:30-10:30), so it goes to 10:45-11:45.
      // Quick Email (25 min) fits 09:00-09:25? Wait: 09:00 + 25m + 15m break = 09:40 > 09:30,
      // so Quick Email cannot fit before 09:30 either and goes after Urgent Assignment: 12:00-12:25!
      final combined = [...result.blocks, locked]
        ..sort((a, b) => a.startTime.compareTo(b.startTime));

      final workStart = DateTime(2026, 12, 15, 9, 0);
      final workEnd = DateTime(2026, 12, 15, 13, 0);
      for (var i = 0; i < combined.length; i++) {
        final b = combined[i];
        expect(b.startTime.isBefore(workStart), isFalse);
        expect(b.endTime.isAfter(workEnd), isFalse);
        if (i > 0) {
          final gapMinutes =
              b.startTime.difference(combined[i - 1].endTime).inMinutes;
          expect(gapMinutes, greaterThanOrEqualTo(prefs.breakMinutes));
        }
      }
      expect(result.unscheduledTasks, isEmpty);
    });

    test('never schedules blocks in the past for past dates or earlier today', () {
      final prefs = UserPreferences(
        workingStartMinutes: 9 * 60,
        workingEndMinutes: 12 * 60,
        breakMinutes: 15,
      );
      final task = makeTask(
        id: 't1',
        title: 'Afternoon focus',
        estimatedMinutes: 30,
      );

      // Past date -> 0 blocks, task returned as unscheduled.
      final yesterdayResult = engine.generateDailySchedule(
        tasks: [task],
        preferences: prefs,
        targetDate: today.subtract(const Duration(days: 1)),
        now: now,
      );
      expect(yesterdayResult.blocks, isEmpty);
      expect(yesterdayResult.unscheduledTasks.map((t) => t.id), ['t1']);

      // Today at 10:07 AM -> earliest start must be rounded up to 10:15 AM.
      final todayResult = engine.generateDailySchedule(
        tasks: [task],
        preferences: prefs,
        targetDate: today,
        now: now,
      );
      expect(todayResult.blocks.length, 1);
      expect(
        todayResult.blocks.first.startTime,
        DateTime(2026, 12, 14, 10, 15),
      );
    });

    test('places overflow tasks in unscheduledTasks when window capacity is full',
        () {
      final prefs = UserPreferences(
        workingStartMinutes: 9 * 60,
        workingEndMinutes: 10 * 60, // Only 60 minutes total
        breakMinutes: 15,
      );

      final t1 = makeTask(
        id: 't1',
        title: 'First high priority',
        priority: TaskPriority.high,
        estimatedMinutes: 45,
      );
      final t2 = makeTask(
        id: 't2',
        title: 'Overflow task',
        priority: TaskPriority.low,
        estimatedMinutes: 45,
      );

      final result = engine.generateDailySchedule(
        tasks: [t1, t2],
        preferences: prefs,
        targetDate: tomorrow,
        now: now,
      );

      expect(result.blocks.length, 1);
      expect(result.blocks.first.taskId, 't1');
      expect(result.unscheduledTasks.map((t) => t.id), ['t2']);
    });
  });
}
