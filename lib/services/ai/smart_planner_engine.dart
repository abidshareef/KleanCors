import 'dart:math' as math;

import '../../domain/models/schedule_block.dart';
import '../../domain/models/task_item.dart';
import '../../domain/models/user_preferences.dart';

/// Breakdown of the weighted priority score (`0..100`) for a [TaskItem].
class TaskScoreBreakdown {
  const TaskScoreBreakdown({
    required this.urgency,
    required this.importance,
    required this.effort,
    required this.total,
  });

  final double urgency;
  final double importance;
  final double effort;
  final double total;
}

/// Output of [SmartPlannerEngine.generateDailySchedule].
class ScheduleGenerationResult {
  ScheduleGenerationResult({
    List<ScheduleBlock> blocks = const [],
    List<TaskItem> unscheduledTasks = const [],
    required this.summary,
  })  : blocks = List<ScheduleBlock>.unmodifiable(blocks),
        unscheduledTasks = List<TaskItem>.unmodifiable(unscheduledTasks);

  final List<ScheduleBlock> blocks;
  final List<TaskItem> unscheduledTasks;
  final String summary;
}

/// Deterministic weighted-scoring scheduler that builds conflict-free daily
/// focus schedules respecting working hours, breaks, locked blocks, and `now`.
class SmartPlannerEngine {
  const SmartPlannerEngine();

  /// Computes `score = 0.5 * urgency + 0.3 * importance + 0.2 * effort` where
  /// each component is normalized to `0..100`.
  TaskScoreBreakdown scoreTask(
    TaskItem task, {
    required UserPreferences preferences,
    required DateTime now,
  }) {
    final urgency = _computeUrgency(task, now: now);
    final importance = _computeImportance(task, preferences: preferences);
    final effort = _computeEffort(task, preferences: preferences);
    final total = (0.5 * urgency + 0.3 * importance + 0.2 * effort)
        .clamp(0.0, 100.0);

    return TaskScoreBreakdown(
      urgency: urgency,
      importance: importance,
      effort: effort,
      total: double.parse(total.toStringAsFixed(2)),
    );
  }

  /// Generates a conflict-free daily schedule for [targetDate].
  ///
  /// Returned [ScheduleGenerationResult.blocks] contains the newly scheduled
  /// blocks ordered chronologically; [existingLockedBlocks] are never overlapped
  /// and tasks already covered by a locked block on [targetDate] are not
  /// duplicated. Tasks that cannot fit within remaining capacity are returned
  /// in [ScheduleGenerationResult.unscheduledTasks].
  ScheduleGenerationResult generateDailySchedule({
    required List<TaskItem> tasks,
    required UserPreferences preferences,
    required DateTime targetDate,
    required DateTime now,
    List<ScheduleBlock> existingLockedBlocks = const [],
  }) {
    final localTarget = targetDate.toLocal();
    final localNow = now.toLocal();
    final dayStart =
        DateTime(localTarget.year, localTarget.month, localTarget.day);
    final dayEnd = dayStart.add(const Duration(days: 1));
    final todayStart = DateTime(localNow.year, localNow.month, localNow.day);

    final startMinutes = preferences.workingStartMinutes.clamp(0, 1440);
    final endMinutes = preferences.workingEndMinutes.clamp(0, 1440);
    final workStart = dayStart.add(Duration(minutes: startMinutes));
    final workEnd = dayStart.add(Duration(minutes: endMinutes));
    final breakMinutes =
        preferences.breakMinutes < 0 ? 0 : preferences.breakMinutes;
    final breakDuration = Duration(minutes: breakMinutes);

    final lockedForDay = existingLockedBlocks
        .where((block) {
          final start = block.startTime.toLocal();
          final end = block.endTime.toLocal();
          return end.isAfter(start) &&
              start.isBefore(dayEnd) &&
              end.isAfter(dayStart);
        })
        .map(
          (block) => block.copyWith(
            startTime: block.startTime.toLocal(),
            endTime: block.endTime.toLocal(),
          ),
        )
        .toList()
      ..sort((a, b) => a.startTime.compareTo(b.startTime));

    final lockedTaskIds = {
      for (final block in lockedForDay) block.taskId,
    };

    final candidates = tasks
        .where(
          (task) =>
              task.status != TaskStatus.completed &&
              !lockedTaskIds.contains(task.id),
        )
        .toList();

    final scored = candidates
        .map(
          (task) => _ScoredTask(
            task: task,
            breakdown: scoreTask(
              task,
              preferences: preferences,
              now: localNow,
            ),
          ),
        )
        .toList()
      ..sort((a, b) => _compareScoredTasks(a, b));

    if (!workEnd.isAfter(workStart) || dayStart.isBefore(todayStart)) {
      return ScheduleGenerationResult(
        blocks: const [],
        unscheduledTasks: scored.map((e) => e.task).toList(),
        summary: dayStart.isBefore(todayStart)
            ? 'Cannot generate blocks in the past.'
            : 'Working hours window has zero duration.',
      );
    }

    DateTime scheduleStart = workStart;
    if (dayStart == todayStart) {
      final nextSlot = _roundUpToNext15Minutes(localNow);
      if (nextSlot.isAfter(scheduleStart)) {
        scheduleStart = nextSlot;
      }
    }

    if (!scheduleStart.isBefore(workEnd)) {
      return ScheduleGenerationResult(
        blocks: const [],
        unscheduledTasks: scored.map((e) => e.task).toList(),
        summary:
            'No working hours remain on ${_formatDate(dayStart)}; ${scored.length} ${scored.length == 1 ? 'task' : 'tasks'} unscheduled.',
      );
    }

    final occupied = <_Interval>[
      for (final block in lockedForDay)
        _Interval(block.startTime, block.endTime),
    ]..sort((a, b) => a.start.compareTo(b.start));

    final generatedBlocks = <ScheduleBlock>[];
    final unscheduled = <TaskItem>[];
    final dayTag = '${dayStart.year}'
        '${dayStart.month.toString().padLeft(2, '0')}'
        '${dayStart.day.toString().padLeft(2, '0')}';

    for (final item in scored) {
      final task = item.task;
      final durationMinutes = task.estimatedMinutes.clamp(5, 480);
      final duration = Duration(minutes: durationMinutes);

      final slotStart = _findEarliestSlot(
        earliestStart: scheduleStart,
        workEnd: workEnd,
        duration: duration,
        breakDuration: breakDuration,
        occupied: occupied,
      );

      if (slotStart == null) {
        unscheduled.add(task);
        continue;
      }

      final slotEnd = slotStart.add(duration);
      occupied.add(_Interval(slotStart, slotEnd));
      occupied.sort((a, b) => a.start.compareTo(b.start));

      generatedBlocks.add(
        ScheduleBlock(
          id: 'plan_${dayTag}_${task.id}',
          taskId: task.id,
          title: task.title,
          category: task.category,
          priority: task.priority,
          startTime: slotStart,
          endTime: slotEnd,
          score: item.breakdown.total,
          isCompleted: false,
          isLocked: false,
        ),
      );
    }

    generatedBlocks.sort((a, b) => a.startTime.compareTo(b.startTime));

    final scheduledMinutes = generatedBlocks.fold<int>(
      0,
      (sum, block) => sum + block.durationMinutes,
    );
    final summary = _buildSummary(
      dayStart: dayStart,
      generatedCount: generatedBlocks.length,
      scheduledMinutes: scheduledMinutes,
      unscheduledCount: unscheduled.length,
      lockedCount: lockedForDay.length,
    );

    return ScheduleGenerationResult(
      blocks: generatedBlocks,
      unscheduledTasks: unscheduled,
      summary: summary,
    );
  }

  /// Urgency (`0..100`): driven by deadline proximity relative to [now], with
  /// overdue tasks receiving maximum urgency (`100`).
  double _computeUrgency(TaskItem task, {required DateTime now}) {
    final deadline = task.deadline?.toLocal();
    if (deadline == null) {
      return task.status == TaskStatus.inProgress ? 35.0 : 25.0;
    }

    final hoursRemaining = deadline.difference(now).inMinutes / 60.0;
    if (hoursRemaining <= 0) {
      return 100.0;
    }
    if (hoursRemaining <= 6) {
      return 95.0;
    }
    if (hoursRemaining <= 24) {
      return 85.0 + 10.0 * ((24.0 - hoursRemaining) / 18.0);
    }
    if (hoursRemaining <= 72) {
      return 65.0 + 20.0 * ((72.0 - hoursRemaining) / 48.0);
    }
    if (hoursRemaining <= 168) {
      return 40.0 + 25.0 * ((168.0 - hoursRemaining) / 96.0);
    }
    if (hoursRemaining <= 720) {
      return 20.0 + 20.0 * ((720.0 - hoursRemaining) / 552.0);
    }
    return 15.0;
  }

  /// Importance (`0..100`): derived from [TaskPriority] plus a +15 alignment
  /// boost when the task's category is in [UserPreferences.preferredCategories].
  double _computeImportance(
    TaskItem task, {
    required UserPreferences preferences,
  }) {
    final base = switch (task.priority) {
      TaskPriority.high => 85.0,
      TaskPriority.medium => 55.0,
      TaskPriority.low => 25.0,
    };
    final alignmentBonus =
        preferences.preferredCategories.contains(task.category) ? 15.0 : 0.0;
    return (base + alignmentBonus).clamp(0.0, 100.0);
  }

  /// Effort (`0..100`): rewards manageable durations that fit cleanly inside
  /// focus blocks (`focusSessionMinutes`) and penalizes monolithic blocks.
  double _computeEffort(
    TaskItem task, {
    required UserPreferences preferences,
  }) {
    final minutes = task.estimatedMinutes.clamp(5, 480).toDouble();
    final focus = preferences.focusSessionMinutes.clamp(15, 120).toDouble();

    if (minutes <= focus) {
      return (100.0 - (minutes / focus) * 15.0).clamp(85.0, 100.0);
    }

    final mediumCeiling = math.max(focus, 60.0);
    if (minutes <= mediumCeiling) {
      final span = math.max(1.0, mediumCeiling - focus);
      return (85.0 - ((minutes - focus) / span) * 15.0).clamp(70.0, 85.0);
    }

    if (minutes <= 120.0) {
      final span = math.max(1.0, 120.0 - mediumCeiling);
      return (70.0 - ((minutes - mediumCeiling) / span) * 25.0)
          .clamp(45.0, 70.0);
    }

    return (45.0 - ((minutes - 120.0) / 360.0) * 30.0).clamp(15.0, 45.0);
  }

  int _compareScoredTasks(_ScoredTask a, _ScoredTask b) {
    final scoreCmp = b.breakdown.total.compareTo(a.breakdown.total);
    if (scoreCmp != 0) return scoreCmp;

    final aDeadline = a.task.deadline?.toLocal();
    final bDeadline = b.task.deadline?.toLocal();
    if (aDeadline != null && bDeadline != null) {
      final dlCmp = aDeadline.compareTo(bDeadline);
      if (dlCmp != 0) return dlCmp;
    } else if (aDeadline != null) {
      return -1;
    } else if (bDeadline != null) {
      return 1;
    }

    final prioCmp = a.task.priority.index.compareTo(b.task.priority.index);
    if (prioCmp != 0) return prioCmp;

    return a.task.id.compareTo(b.task.id);
  }

  DateTime? _findEarliestSlot({
    required DateTime earliestStart,
    required DateTime workEnd,
    required Duration duration,
    required Duration breakDuration,
    required List<_Interval> occupied,
  }) {
    var candidateStart = earliestStart;

    while (true) {
      final candidateEnd = candidateStart.add(duration);
      if (candidateEnd.isAfter(workEnd)) {
        return null;
      }

      var shifted = false;
      for (final occ in occupied) {
        final occEndWithBreak = occ.end.add(breakDuration);
        final candidateEndWithBreak = candidateEnd.add(breakDuration);

        final overlaps = candidateStart.isBefore(occEndWithBreak) &&
            candidateEndWithBreak.isAfter(occ.start);
        if (overlaps) {
          candidateStart = occEndWithBreak;
          shifted = true;
          break;
        }
      }

      if (!shifted) {
        return candidateStart;
      }
    }
  }

  DateTime _roundUpToNext15Minutes(DateTime dt) {
    final clean = DateTime(dt.year, dt.month, dt.day, dt.hour, dt.minute);
    final hasSubMinute =
        dt.second > 0 || dt.millisecond > 0 || dt.microsecond > 0;
    final mod = clean.minute % 15;
    if (mod == 0 && !hasSubMinute) {
      return clean;
    }
    final addMinutes = mod == 0 ? 15 : (15 - mod);
    return clean.add(Duration(minutes: addMinutes));
  }

  String _buildSummary({
    required DateTime dayStart,
    required int generatedCount,
    required int scheduledMinutes,
    required int unscheduledCount,
    required int lockedCount,
  }) {
    final dateLabel = _formatDate(dayStart);
    if (generatedCount == 0 && unscheduledCount == 0) {
      return lockedCount > 0
          ? 'All active tasks are already covered by $lockedCount locked ${lockedCount == 1 ? 'block' : 'blocks'} on $dateLabel.'
          : 'No pending tasks to schedule for $dateLabel.';
    }

    final parts = <String>[
      'Scheduled $generatedCount ${generatedCount == 1 ? 'task' : 'tasks'} ($scheduledMinutes min) for $dateLabel',
    ];
    if (lockedCount > 0) {
      parts.add('around $lockedCount locked ${lockedCount == 1 ? 'block' : 'blocks'}');
    }
    if (unscheduledCount > 0) {
      parts.add('$unscheduledCount ${unscheduledCount == 1 ? 'task' : 'tasks'} exceeded capacity');
    }
    return '${parts.join('; ')}.';
  }

  String _formatDate(DateTime dt) {
    return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
  }
}

class _ScoredTask {
  const _ScoredTask({
    required this.task,
    required this.breakdown,
  });

  final TaskItem task;
  final TaskScoreBreakdown breakdown;
}

class _Interval {
  const _Interval(this.start, this.end);

  final DateTime start;
  final DateTime end;
}
