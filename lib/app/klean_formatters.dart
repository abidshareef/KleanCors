import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../core/widgets/klean_badge.dart';
import '../domain/models/task_item.dart';
import '../services/ai/gemini_client.dart';

/// Shared editorial formatting and semantic presentation helpers across screens.
abstract final class KleanFormatters {
  static final DateFormat _shortDateFormat = DateFormat('MMM d');
  static final DateFormat _fullDateFormat = DateFormat('EEE, MMM d, yyyy');
  static final DateFormat _timeFormat = DateFormat('h:mm a');

  static String greetingForHour(int hour) {
    if (hour < 12) return 'Good morning';
    if (hour < 17) return 'Good afternoon';
    return 'Good evening';
  }

  static String formatFullDate(DateTime date) =>
      _fullDateFormat.format(date.toLocal());

  static String formatShortDate(DateTime date) =>
      _shortDateFormat.format(date.toLocal());

  static String formatClock(DateTime dateTime) =>
      _timeFormat.format(dateTime.toLocal());

  static String formatTimeRange(DateTime start, DateTime end) =>
      '${formatClock(start)} – ${formatClock(end)}';

  static String formatMinutesOfDay(int totalMinutes) {
    final clamped = totalMinutes.clamp(0, 1439);
    final hour = clamped ~/ 60;
    final minute = clamped % 60;
    return formatClock(DateTime(2026, 1, 1, hour, minute));
  }

  static String formatDurationMinutes(int minutes) {
    if (minutes < 60) return '$minutes min';
    final hours = minutes ~/ 60;
    final rem = minutes % 60;
    if (rem == 0) return '${hours}h';
    return '${hours}h ${rem}m';
  }

  static String formatCountdown(int totalSeconds) {
    final safe = totalSeconds < 0 ? 0 : totalSeconds;
    final mins = (safe ~/ 60).toString().padLeft(2, '0');
    final secs = (safe % 60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  static bool isSameLocalDay(DateTime a, DateTime b) {
    final la = a.toLocal();
    final lb = b.toLocal();
    return la.year == lb.year && la.month == lb.month && la.day == lb.day;
  }

  static String formatDeadline(DateTime? deadline, {DateTime? now}) {
    if (deadline == null) return 'No deadline';
    final local = deadline.toLocal();
    final ref = (now ?? DateTime.now()).toLocal();
    final today = DateTime(ref.year, ref.month, ref.day);
    final target = DateTime(local.year, local.month, local.day);
    final diffDays = target.difference(today).inDays;

    final dayLabel = switch (diffDays) {
      0 => 'Today',
      1 => 'Tomorrow',
      -1 => 'Yesterday',
      _ => _shortDateFormat.format(local),
    };
    return '$dayLabel · ${formatClock(local)}';
  }

  static String priorityLabel(TaskPriority priority) => switch (priority) {
        TaskPriority.high => 'High',
        TaskPriority.medium => 'Medium',
        TaskPriority.low => 'Low',
      };

  static KleanBadgeTone priorityTone(TaskPriority priority) =>
      switch (priority) {
        TaskPriority.high => KleanBadgeTone.danger,
        TaskPriority.medium => KleanBadgeTone.amber,
        TaskPriority.low => KleanBadgeTone.neutral,
      };

  static IconData priorityIcon(TaskPriority priority) => switch (priority) {
        TaskPriority.high => Icons.priority_high_rounded,
        TaskPriority.medium => Icons.flag_outlined,
        TaskPriority.low => Icons.low_priority_rounded,
      };

  static String categoryLabel(TaskCategory category) => switch (category) {
        TaskCategory.academic => 'Academic',
        TaskCategory.work => 'Work',
        TaskCategory.personal => 'Personal',
        TaskCategory.health => 'Health',
        TaskCategory.other => 'Other',
      };

  static IconData categoryIcon(TaskCategory category) => switch (category) {
        TaskCategory.academic => Icons.school_outlined,
        TaskCategory.work => Icons.work_outline_rounded,
        TaskCategory.personal => Icons.person_outline_rounded,
        TaskCategory.health => Icons.favorite_border_rounded,
        TaskCategory.other => Icons.folder_outlined,
      };

  static String friendlyError(Object error) {
    if (error is AiException) return error.message;
    if (error is ArgumentError) {
      return error.message?.toString() ?? 'Please check the entered input.';
    }
    if (error is FormatException) {
      return error.message.isNotEmpty
          ? error.message
          : 'Received unexpected data format.';
    }
    return 'Something went wrong. Please try again.';
  }
}
