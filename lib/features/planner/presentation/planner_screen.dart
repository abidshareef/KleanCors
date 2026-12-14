import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/klean_formatters.dart';
import '../../../app/providers.dart';
import '../../../app/router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/klean_badge.dart';
import '../../../core/widgets/klean_button.dart';
import '../../../core/widgets/klean_card.dart';
import '../../../core/widgets/klean_empty_state.dart';
import '../../../core/widgets/klean_section_header.dart';
import '../../../core/widgets/klean_status_banner.dart';
import '../../../domain/models/schedule_block.dart';
import '../../../domain/models/task_item.dart';
import '../../../domain/models/user_preferences.dart';
import '../../tasks/presentation/task_editor_sheet.dart';

/// Smart daily timeline planner and built-in focus session timer.
class PlannerScreen extends ConsumerStatefulWidget {
  const PlannerScreen({super.key});

  @override
  ConsumerState<PlannerScreen> createState() => _PlannerScreenState();
}

class _PlannerScreenState extends ConsumerState<PlannerScreen> {
  Timer? _focusTimer;
  String? _focusTaskId;
  String? _focusBlockId;
  String _focusTitle = '';
  int _focusTotalSeconds = 25 * 60;
  int _focusRemainingSeconds = 25 * 60;
  bool _focusRunning = false;
  bool _focusActive = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final requestedTaskId = ref.read(plannerFocusRequestProvider);
      if (requestedTaskId != null) {
        _handleExternalFocusRequest(requestedTaskId);
      }
    });
  }

  @override
  void dispose() {
    _focusTimer?.cancel();
    super.dispose();
  }

  void _handleExternalFocusRequest(String taskId) {
    ref.read(plannerFocusRequestProvider.notifier).clear();
    final tasks = ref.read(tasksProvider).value ?? const <TaskItem>[];
    final prefs = ref.read(preferencesProvider).value ?? UserPreferences();
    final blocks = ref.read(plannerProvider).value?.blocks ?? const <ScheduleBlock>[];

    TaskItem? task;
    for (final t in tasks) {
      if (t.id == taskId) {
        task = t;
        break;
      }
    }
    ScheduleBlock? matchingBlock;
    for (final b in blocks) {
      if (b.taskId == taskId) {
        matchingBlock = b;
        break;
      }
    }

    if (task != null) {
      final minutes = prefs.focusSessionMinutes.clamp(5, 120);
      _startFocusSession(
        title: task.title,
        minutes: minutes,
        taskId: task.id,
        blockId: matchingBlock?.id,
        autoStart: true,
      );
    }
  }

  void _startFocusSession({
    required String title,
    required int minutes,
    String? taskId,
    String? blockId,
    bool autoStart = true,
  }) {
    _focusTimer?.cancel();
    final seconds = minutes.clamp(1, 240) * 60;
    setState(() {
      _focusActive = true;
      _focusTitle = title;
      _focusTaskId = taskId;
      _focusBlockId = blockId;
      _focusTotalSeconds = seconds;
      _focusRemainingSeconds = seconds;
      _focusRunning = autoStart;
    });

    if (autoStart) {
      _runCountdown();
    }
  }

  void _runCountdown() {
    _focusTimer?.cancel();
    _focusTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_focusRemainingSeconds <= 1) {
        timer.cancel();
        setState(() {
          _focusRemainingSeconds = 0;
          _focusRunning = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Focus session complete: $_focusTitle')),
        );
      } else {
        setState(() => _focusRemainingSeconds--);
      }
    });
  }

  void _toggleFocusPause() {
    if (_focusRunning) {
      _focusTimer?.cancel();
      setState(() => _focusRunning = false);
    } else {
      if (_focusRemainingSeconds <= 0) {
        setState(() => _focusRemainingSeconds = _focusTotalSeconds);
      }
      setState(() => _focusRunning = true);
      _runCountdown();
    }
  }

  void _resetFocusTimer() {
    _focusTimer?.cancel();
    setState(() {
      _focusRunning = false;
      _focusRemainingSeconds = _focusTotalSeconds;
    });
  }

  void _closeFocusTimer() {
    _focusTimer?.cancel();
    setState(() {
      _focusActive = false;
      _focusRunning = false;
      _focusTaskId = null;
      _focusBlockId = null;
    });
  }

  Future<void> _completeFocusTarget() async {
    final blockId = _focusBlockId;
    final taskId = _focusTaskId;
    _closeFocusTimer();

    if (blockId != null) {
      final blocks = ref.read(plannerProvider).value?.blocks ?? const [];
      for (final b in blocks) {
        if (b.id == blockId && !b.isCompleted) {
          await ref.read(plannerProvider.notifier).toggleBlockComplete(blockId);
          break;
        }
      }
    }

    if (taskId != null) {
      final tasks = ref.read(tasksProvider).value ?? const [];
      for (final t in tasks) {
        if (t.id == taskId && t.status != TaskStatus.completed) {
          await ref.read(tasksProvider.notifier).toggleComplete(taskId);
          break;
        }
      }
    }
  }

  Future<void> _pickTargetDate(DateTime current) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: current.isBefore(today) ? today : current,
      firstDate: today.subtract(const Duration(days: 7)),
      lastDate: today.add(const Duration(days: 365)),
    );
    if (picked != null) {
      await ref.read(plannerProvider.notifier).setTargetDate(picked);
    }
  }

  Future<void> _rescheduleBlock(ScheduleBlock block) async {
    final initial = TimeOfDay.fromDateTime(block.startTime.toLocal());
    final picked = await showTimePicker(
      context: context,
      initialTime: initial,
    );
    if (picked != null) {
      await ref
          .read(plannerProvider.notifier)
          .rescheduleBlockTime(block.id, picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final plannerAsync = ref.watch(plannerProvider);
    final prefs = ref.watch(preferencesProvider).value ?? UserPreferences();
    final tasks = ref.watch(tasksProvider).value ?? const <TaskItem>[];

    ref.listen<String?>(plannerFocusRequestProvider, (previous, next) {
      if (next != null) {
        _handleExternalFocusRequest(next);
      }
    });

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final tomorrow = today.add(const Duration(days: 1));

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        title: const Text('Smart Planner'),
        actions: <Widget>[
          IconButton(
            onPressed: () {
              _startFocusSession(
                title: 'Deep Focus Session',
                minutes: prefs.focusSessionMinutes,
                autoStart: false,
              );
            },
            tooltip: 'Open Focus Timer',
            icon: const Icon(Icons.timer_outlined),
          ),
          const SizedBox(width: KleanSpacing.xs),
        ],
      ),
      body: plannerAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Padding(
          padding: const EdgeInsets.all(KleanSpacing.lg),
          child: Center(
            child: KleanStatusBanner(
              severity: KleanBannerSeverity.error,
              title: 'Could not load planner',
              message: KleanFormatters.friendlyError(error),
              actionLabel: 'Retry',
              onAction: () => ref.invalidate(plannerProvider),
            ),
          ),
        ),
        data: (planner) {
          final isToday = KleanFormatters.isSameLocalDay(
            planner.targetDate,
            today,
          );
          final isTomorrow = KleanFormatters.isSameLocalDay(
            planner.targetDate,
            tomorrow,
          );

          final workWindowLabel =
              '${KleanFormatters.formatMinutesOfDay(prefs.workingStartMinutes)} – ${KleanFormatters.formatMinutesOfDay(prefs.workingEndMinutes)} · ${prefs.breakMinutes}m break';

          return ListView(
            padding: const EdgeInsets.all(KleanSpacing.lg),
            children: <Widget>[
              // Date Switcher & Working Window Summary
              Wrap(
                spacing: KleanSpacing.sm,
                runSpacing: KleanSpacing.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  ChoiceChip(
                    label: const Text('Today'),
                    selected: isToday,
                    onSelected: (_) => ref
                        .read(plannerProvider.notifier)
                        .setTargetDate(today),
                  ),
                  ChoiceChip(
                    label: const Text('Tomorrow'),
                    selected: isTomorrow,
                    onSelected: (_) => ref
                        .read(plannerProvider.notifier)
                        .setTargetDate(tomorrow),
                  ),
                  ActionChip(
                    avatar: const Icon(Icons.calendar_month_outlined, size: 16),
                    label: Text(
                      (!isToday && !isTomorrow)
                          ? KleanFormatters.formatShortDate(planner.targetDate)
                          : 'Pick Date',
                    ),
                    onPressed: () => _pickTargetDate(planner.targetDate),
                  ),
                ],
              ),
              const SizedBox(height: KleanSpacing.md),
              Wrap(
                spacing: KleanSpacing.sm,
                runSpacing: KleanSpacing.sm,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  KleanBadge.neutral(
                    label: workWindowLabel,
                    icon: Icons.schedule_outlined,
                  ),
                ],
              ),
              const SizedBox(height: KleanSpacing.md),
              Row(
                children: <Widget>[
                  Expanded(
                    child: KleanPrimaryButton(
                      label: planner.blocks.isEmpty
                          ? 'Generate Plan'
                          : 'Regenerate Plan',
                      icon: Icons.auto_awesome_outlined,
                      isLoading: planner.isGenerating,
                      onPressed: planner.isGenerating
                          ? null
                          : () => ref
                              .read(plannerProvider.notifier)
                              .generatePlan(),
                    ),
                  ),
                  if (planner.blocks.isNotEmpty) ...<Widget>[
                    const SizedBox(width: KleanSpacing.sm),
                    KleanSecondaryButton(
                      label: 'Clear',
                      icon: Icons.clear_all_rounded,
                      onPressed: planner.isGenerating
                          ? null
                          : () =>
                              ref.read(plannerProvider.notifier).clearDate(),
                    ),
                  ],
                ],
              ),

              if (_focusActive) ...<Widget>[
                const SizedBox(height: KleanSpacing.lg),
                _FocusTimerCard(
                  title: _focusTitle,
                  remainingSeconds: _focusRemainingSeconds,
                  totalSeconds: _focusTotalSeconds,
                  isRunning: _focusRunning,
                  hasTaskTarget:
                      _focusTaskId != null || _focusBlockId != null,
                  onTogglePause: _toggleFocusPause,
                  onReset: _resetFocusTimer,
                  onComplete: _completeFocusTarget,
                  onClose: _closeFocusTimer,
                ),
              ],

              if (planner.summary.trim().isNotEmpty) ...<Widget>[
                const SizedBox(height: KleanSpacing.lg),
                KleanStatusBanner(
                  severity: planner.unscheduledTasks.isNotEmpty
                      ? KleanBannerSeverity.warning
                      : KleanBannerSeverity.info,
                  message: planner.summary,
                ),
              ],

              const SizedBox(height: KleanSpacing.xl),
              KleanSectionHeader(
                title: 'Timeline (${KleanFormatters.formatShortDate(planner.targetDate)})',
                subtitle: planner.blocks.isEmpty
                    ? null
                    : '${planner.blocks.length} focus ${planner.blocks.length == 1 ? 'block' : 'blocks'}',
              ),
              const SizedBox(height: KleanSpacing.md),

              if (planner.blocks.isEmpty)
                KleanEmptyState(
                  icon: Icons.view_timeline_outlined,
                  title: tasks.where((t) => t.status != TaskStatus.completed).isEmpty
                      ? 'No active tasks to plan'
                      : 'No plan generated yet',
                  subtitle: tasks
                          .where((t) => t.status != TaskStatus.completed)
                          .isEmpty
                      ? 'Capture or add tasks first, then generate a conflict-free schedule.'
                      : 'Tap Generate Plan to place your highest-priority tasks into open working hours.',
                  actionLabel: tasks
                          .where((t) => t.status != TaskStatus.completed)
                          .isEmpty
                      ? 'Capture Tasks'
                      : 'Generate Plan',
                  actionIcon: tasks
                          .where((t) => t.status != TaskStatus.completed)
                          .isEmpty
                      ? Icons.add_circle_outline_rounded
                      : Icons.auto_awesome_outlined,
                  onAction: tasks
                          .where((t) => t.status != TaskStatus.completed)
                          .isEmpty
                      ? () => context.go(AppRoutes.capture)
                      : () =>
                          ref.read(plannerProvider.notifier).generatePlan(),
                )
              else
                for (final block in planner.blocks) ...<Widget>[
                  _ScheduleBlockCard(
                    block: block,
                    onToggleComplete: () => ref
                        .read(plannerProvider.notifier)
                        .toggleBlockComplete(block.id),
                    onToggleLock: () => ref
                        .read(plannerProvider.notifier)
                        .toggleBlockLock(block.id),
                    onReschedule: () => _rescheduleBlock(block),
                    onStartFocus: () => _startFocusSession(
                      title: block.title,
                      minutes: block.durationMinutes > 0
                          ? block.durationMinutes
                          : prefs.focusSessionMinutes,
                      taskId: block.taskId,
                      blockId: block.id,
                      autoStart: true,
                    ),
                  ),
                  const SizedBox(height: KleanSpacing.md),
                ],

              if (planner.unscheduledTasks.isNotEmpty) ...<Widget>[
                const SizedBox(height: KleanSpacing.lg),
                KleanSectionHeader(
                  title:
                      'Unscheduled Overflow (${planner.unscheduledTasks.length})',
                  subtitle:
                      'Did not fit into remaining working hours on this date',
                ),
                const SizedBox(height: KleanSpacing.md),
                for (final task in planner.unscheduledTasks) ...<Widget>[
                  KleanCard(
                    onTap: () => showTaskEditorSheet(
                      context,
                      existingTask: task,
                    ),
                    child: Row(
                      children: <Widget>[
                        Icon(
                          Icons.schedule_send_outlined,
                          size: 20,
                          color: colors.amber,
                        ),
                        const SizedBox(width: KleanSpacing.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(task.title, style: context.text.titleSmall),
                              Text(
                                '${KleanFormatters.formatDurationMinutes(task.estimatedMinutes)} · ${KleanFormatters.formatDeadline(task.deadline)}',
                                style: context.text.bodyMedium?.tabular,
                              ),
                            ],
                          ),
                        ),
                        KleanBadge.priority(
                          label: KleanFormatters.priorityLabel(task.priority),
                          tone: KleanFormatters.priorityTone(task.priority),
                          compact: true,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: KleanSpacing.sm),
                ],
              ],
              const SizedBox(height: KleanSpacing.xl),
            ],
          );
        },
      ),
    );
  }
}

class _ScheduleBlockCard extends StatelessWidget {
  const _ScheduleBlockCard({
    required this.block,
    required this.onToggleComplete,
    required this.onToggleLock,
    required this.onReschedule,
    required this.onStartFocus,
  });

  final ScheduleBlock block;
  final VoidCallback onToggleComplete;
  final VoidCallback onToggleLock;
  final VoidCallback onReschedule;
  final VoidCallback onStartFocus;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return KleanCard(
      borderColor: block.isLocked
          ? colors.accent.withValues(alpha: 0.45)
          : colors.border,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              SizedBox(
                width: 48,
                height: 48,
                child: Semantics(
                  label: 'Mark "${block.title}" block complete',
                  checked: block.isCompleted,
                  child: Checkbox(
                    value: block.isCompleted,
                    onChanged: (_) => onToggleComplete(),
                  ),
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      KleanFormatters.formatTimeRange(
                        block.startTime,
                        block.endTime,
                      ),
                      style: context.text.labelLarge?.copyWith(
                        color: colors.accent,
                      ).tabular,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      block.title,
                      style: context.text.titleMedium?.copyWith(
                        decoration: block.isCompleted
                            ? TextDecoration.lineThrough
                            : null,
                        color: block.isCompleted
                            ? colors.inkMuted
                            : colors.inkPrimary,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: onToggleLock,
                tooltip: block.isLocked ? 'Unlock block' : 'Lock block',
                icon: Icon(
                  block.isLocked ? Icons.lock_rounded : Icons.lock_open_rounded,
                  size: 20,
                  color: block.isLocked ? colors.accent : colors.inkSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: KleanSpacing.sm),
          Wrap(
            spacing: KleanSpacing.sm,
            runSpacing: KleanSpacing.sm,
            children: <Widget>[
              KleanBadge.status(
                label: 'Score ${block.score.round()}',
                tone: KleanBadgeTone.sage,
                icon: Icons.bolt_outlined,
                compact: true,
              ),
              KleanBadge.category(
                label: KleanFormatters.categoryLabel(block.category),
                icon: KleanFormatters.categoryIcon(block.category),
                compact: true,
              ),
              KleanBadge.neutral(
                label: KleanFormatters.formatDurationMinutes(
                  block.durationMinutes,
                ),
                icon: Icons.timer_outlined,
                compact: true,
              ),
            ],
          ),
          const SizedBox(height: KleanSpacing.md),
          Row(
            children: <Widget>[
              Expanded(
                child: KleanSecondaryButton(
                  label: 'Move Time',
                  icon: Icons.access_time_rounded,
                  onPressed: onReschedule,
                ),
              ),
              const SizedBox(width: KleanSpacing.sm),
              Expanded(
                child: KleanPrimaryButton(
                  label: 'Focus',
                  icon: Icons.play_arrow_rounded,
                  onPressed: block.isCompleted ? null : onStartFocus,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _FocusTimerCard extends StatelessWidget {
  const _FocusTimerCard({
    required this.title,
    required this.remainingSeconds,
    required this.totalSeconds,
    required this.isRunning,
    required this.hasTaskTarget,
    required this.onTogglePause,
    required this.onReset,
    required this.onComplete,
    required this.onClose,
  });

  final String title;
  final int remainingSeconds;
  final int totalSeconds;
  final bool isRunning;
  final bool hasTaskTarget;
  final VoidCallback onTogglePause;
  final VoidCallback onReset;
  final VoidCallback onComplete;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final progress = totalSeconds <= 0
        ? 0.0
        : ((totalSeconds - remainingSeconds) / totalSeconds).clamp(0.0, 1.0);

    return KleanCard(
      elevated: true,
      borderColor: colors.sage.withValues(alpha: 0.45),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(Icons.timer_rounded, size: 20, color: colors.sage),
              const SizedBox(width: KleanSpacing.sm),
              Expanded(
                child: Text(
                  'Focus Session',
                  style: context.text.titleSmall?.copyWith(color: colors.sage),
                ),
              ),
              IconButton(
                onPressed: onClose,
                tooltip: 'Close timer',
                icon: const Icon(Icons.close, size: 18),
              ),
            ],
          ),
          Text(title, style: context.text.titleMedium),
          const SizedBox(height: KleanSpacing.md),
          Center(
            child: Text(
              KleanFormatters.formatCountdown(remainingSeconds),
              style: context.text.displaySmall?.copyWith(
                color: colors.inkPrimary,
              ).tabular,
            ),
          ),
          const SizedBox(height: KleanSpacing.md),
          ClipRRect(
            borderRadius: BorderRadius.circular(KleanRadii.pill),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 8,
              backgroundColor: colors.surfaceSubtle,
              valueColor: AlwaysStoppedAnimation<Color>(colors.sage),
            ),
          ),
          const SizedBox(height: KleanSpacing.lg),
          Wrap(
            spacing: KleanSpacing.sm,
            runSpacing: KleanSpacing.sm,
            children: <Widget>[
              KleanPrimaryButton(
                label: isRunning ? 'Pause' : 'Start',
                icon: isRunning ? Icons.pause_rounded : Icons.play_arrow_rounded,
                onPressed: onTogglePause,
              ),
              KleanSecondaryButton(
                label: 'Reset',
                icon: Icons.refresh_rounded,
                onPressed: onReset,
              ),
              if (hasTaskTarget)
                KleanSecondaryButton(
                  label: 'Complete Task',
                  icon: Icons.check_rounded,
                  onPressed: onComplete,
                ),
            ],
          ),
        ],
      ),
    );
  }
}
