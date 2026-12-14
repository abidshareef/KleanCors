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
import '../../../domain/models/task_item.dart';
import '../../../domain/models/user_preferences.dart';
import '../../tasks/presentation/task_editor_sheet.dart';

/// Home Dashboard summarizing today's progress, top recommended next action,
/// priorities, and approaching deadlines.
class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final now = DateTime.now();
    final prefsAsync = ref.watch(preferencesProvider);
    final tasksAsync = ref.watch(tasksProvider);
    final plannerEngine = ref.watch(smartPlannerEngineProvider);

    final prefs = prefsAsync.value ?? UserPreferences();
    final greeting =
        '${KleanFormatters.greetingForHour(now.hour)}, ${prefs.displayName}';

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(greeting, style: context.text.titleLarge),
            Text(
              KleanFormatters.formatFullDate(now),
              style: context.text.bodyMedium,
            ),
          ],
        ),
        toolbarHeight: 68,
        actions: <Widget>[
          IconButton(
            onPressed: () => context.push(AppRoutes.settings),
            tooltip: 'Settings',
            icon: const Icon(Icons.settings_outlined),
          ),
          const SizedBox(width: KleanSpacing.xs),
        ],
      ),
      body: tasksAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Padding(
          padding: const EdgeInsets.all(KleanSpacing.lg),
          child: Center(
            child: KleanStatusBanner(
              severity: KleanBannerSeverity.error,
              title: 'Could not load your workspace',
              message: KleanFormatters.friendlyError(error),
              actionLabel: 'Retry',
              onAction: () => ref.read(tasksProvider.notifier).refresh(),
            ),
          ),
        ),
        data: (tasks) {
          final active =
              tasks.where((t) => t.status != TaskStatus.completed).toList();
          final dueTodayTasks = active.where((t) => t.isDueToday).toList();
          final overdueTasks = active.where((t) => t.isOverdue).toList();
          final todayEnd = DateTime(now.year, now.month, now.day, 23, 59, 59);
          final upcomingTasks = active
              .where(
                (t) =>
                    t.deadline != null && t.deadline!.toLocal().isAfter(todayEnd),
              )
              .toList()
            ..sort((a, b) => a.deadline!.compareTo(b.deadline!));

          final completedTodayCount = tasks.where((t) {
            if (t.status != TaskStatus.completed || t.completedAt == null) {
              return false;
            }
            return KleanFormatters.isSameLocalDay(t.completedAt!, now);
          }).length;

          final totalTodayCount =
              completedTodayCount + dueTodayTasks.length + overdueTasks.length;
          final progressRatio = totalTodayCount == 0
              ? 0.0
              : (completedTodayCount / totalTodayCount).clamp(0.0, 1.0);

          final scoredActive = active
              .map(
                (t) => (
                  task: t,
                  score: plannerEngine.scoreTask(
                    t,
                    preferences: prefs,
                    now: now,
                  ),
                ),
              )
              .toList()
            ..sort((a, b) => b.score.total.compareTo(a.score.total));

          final suggested =
              scoredActive.isNotEmpty ? scoredActive.first : null;
          final topPriorities = scoredActive.take(3).toList();

          return RefreshIndicator(
            onRefresh: () => ref.read(tasksProvider.notifier).refresh(),
            child: ListView(
              padding: const EdgeInsets.all(KleanSpacing.lg),
              children: <Widget>[
                // Daily Progress Card
                KleanCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: Text(
                              'Today\'s Progress',
                              style: context.text.titleMedium,
                            ),
                          ),
                          Text(
                            '$completedTodayCount / $totalTodayCount done',
                            style: context.text.labelLarge?.copyWith(
                              color: colors.sage,
                            ).tabular,
                          ),
                        ],
                      ),
                      const SizedBox(height: KleanSpacing.md),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(KleanRadii.pill),
                        child: LinearProgressIndicator(
                          value: progressRatio,
                          minHeight: 8,
                          backgroundColor: colors.surfaceSubtle,
                          valueColor:
                              AlwaysStoppedAnimation<Color>(colors.sage),
                        ),
                      ),
                      const SizedBox(height: KleanSpacing.lg),
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: _StatChip(
                              label: 'Due Today',
                              count: dueTodayTasks.length,
                              toneColor: colors.accent,
                              bgColor: colors.accentSoft,
                              onTap: () {
                                ref
                                    .read(tasksFilterProvider.notifier)
                                    .setTab(TaskFilterTab.today);
                                context.go(AppRoutes.tasks);
                              },
                            ),
                          ),
                          const SizedBox(width: KleanSpacing.sm),
                          Expanded(
                            child: _StatChip(
                              label: 'Overdue',
                              count: overdueTasks.length,
                              toneColor: colors.danger,
                              bgColor: colors.dangerSoft,
                              onTap: () {
                                ref
                                    .read(tasksFilterProvider.notifier)
                                    .setTab(TaskFilterTab.overdue);
                                context.go(AppRoutes.tasks);
                              },
                            ),
                          ),
                          const SizedBox(width: KleanSpacing.sm),
                          Expanded(
                            child: _StatChip(
                              label: 'Upcoming',
                              count: upcomingTasks.length,
                              toneColor: colors.sage,
                              bgColor: colors.sageSoft,
                              onTap: () {
                                ref
                                    .read(tasksFilterProvider.notifier)
                                    .setTab(TaskFilterTab.upcoming);
                                context.go(AppRoutes.tasks);
                              },
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: KleanSpacing.lg),

                // Primary & Secondary CTAs
                Row(
                  children: <Widget>[
                    Expanded(
                      flex: 3,
                      child: KleanPrimaryButton(
                        label: 'Capture Information',
                        icon: Icons.add_circle_outline_rounded,
                        expand: true,
                        onPressed: () => context.go(AppRoutes.capture),
                      ),
                    ),
                    const SizedBox(width: KleanSpacing.sm),
                    Expanded(
                      flex: 2,
                      child: KleanSecondaryButton(
                        label: 'Ask Assistant',
                        icon: Icons.auto_awesome_outlined,
                        expand: true,
                        onPressed: () => context.go(AppRoutes.assistant),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: KleanSpacing.xl),

                // Suggested Next Action
                const KleanSectionHeader(
                  title: 'Suggested Next Action',
                  subtitle: 'Highest weighted urgency, priority, and effort fit',
                ),
                const SizedBox(height: KleanSpacing.md),
                if (suggested == null)
                  KleanEmptyState(
                    icon: Icons.inbox_outlined,
                    title: 'Your slate is clear',
                    subtitle:
                        'Paste a syllabus, screenshot, or dictate a voice note to extract actionable tasks.',
                    actionLabel: 'Capture Now',
                    actionIcon: Icons.add_circle_outline_rounded,
                    onAction: () => context.go(AppRoutes.capture),
                  )
                else
                  KleanCard(
                    elevated: true,
                    borderColor: colors.accent.withValues(alpha: 0.35),
                    onTap: () => showTaskEditorSheet(
                      context,
                      existingTask: suggested.task,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Wrap(
                          spacing: KleanSpacing.sm,
                          runSpacing: KleanSpacing.xs,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: <Widget>[
                            KleanBadge.status(
                              label:
                                  'Score ${suggested.score.total.round()}',
                              tone: KleanBadgeTone.accent,
                              icon: Icons.bolt_outlined,
                              compact: true,
                            ),
                            KleanBadge.neutral(
                              label: KleanFormatters.formatDurationMinutes(
                                suggested.task.estimatedMinutes,
                              ),
                              icon: Icons.schedule_outlined,
                              compact: true,
                            ),
                            if (suggested.task.deadline != null)
                              Text(
                                KleanFormatters.formatDeadline(
                                  suggested.task.deadline,
                                  now: now,
                                ),
                                style: context.text.labelMedium?.copyWith(
                                  color: suggested.task.isOverdue
                                      ? colors.danger
                                      : colors.inkSecondary,
                                ).tabular,
                              ),
                          ],
                        ),
                        const SizedBox(height: KleanSpacing.md),
                        Text(
                          suggested.task.title,
                          style: context.text.titleLarge,
                        ),
                        if (suggested.task.nextSteps.isNotEmpty) ...<Widget>[
                          const SizedBox(height: KleanSpacing.xs),
                          Text(
                            'Next: ${suggested.task.nextSteps.first}',
                            style: context.text.bodyMedium,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                        const SizedBox(height: KleanSpacing.lg),
                        Row(
                          children: <Widget>[
                            Expanded(
                              child: KleanPrimaryButton(
                                label: 'Start Focus',
                                icon: Icons.play_arrow_rounded,
                                onPressed: () {
                                  ref
                                      .read(plannerFocusRequestProvider.notifier)
                                      .requestFocusForTask(suggested.task.id);
                                  context.go(AppRoutes.planner);
                                },
                              ),
                            ),
                            const SizedBox(width: KleanSpacing.sm),
                            Expanded(
                              child: KleanSecondaryButton(
                                label: 'Mark Done',
                                icon: Icons.check_rounded,
                                onPressed: () => ref
                                    .read(tasksProvider.notifier)
                                    .toggleComplete(suggested.task.id),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                if (topPriorities.isNotEmpty) ...<Widget>[
                  const SizedBox(height: KleanSpacing.xl),
                  KleanSectionHeader(
                    title: 'Today\'s Priorities',
                    actionLabel: 'All Tasks',
                    actionIcon: Icons.arrow_forward_rounded,
                    onActionTap: () {
                      ref
                          .read(tasksFilterProvider.notifier)
                          .setTab(TaskFilterTab.all);
                      context.go(AppRoutes.tasks);
                    },
                  ),
                  const SizedBox(height: KleanSpacing.md),
                  for (final entry in topPriorities) ...<Widget>[
                    _CompactTaskRow(
                      task: entry.task,
                      now: now,
                      onToggle: () => ref
                          .read(tasksProvider.notifier)
                          .toggleComplete(entry.task.id),
                      onTap: () => showTaskEditorSheet(
                        context,
                        existingTask: entry.task,
                      ),
                    ),
                    const SizedBox(height: KleanSpacing.sm),
                  ],
                ],

                if (upcomingTasks.isNotEmpty) ...<Widget>[
                  const SizedBox(height: KleanSpacing.lg),
                  KleanSectionHeader(
                    title: 'Approaching Deadlines',
                    actionLabel: 'Planner',
                    actionIcon: Icons.calendar_today_outlined,
                    onActionTap: () => context.go(AppRoutes.planner),
                  ),
                  const SizedBox(height: KleanSpacing.md),
                  for (final task in upcomingTasks.take(4)) ...<Widget>[
                    _CompactTaskRow(
                      task: task,
                      now: now,
                      onToggle: () => ref
                          .read(tasksProvider.notifier)
                          .toggleComplete(task.id),
                      onTap: () => showTaskEditorSheet(
                        context,
                        existingTask: task,
                      ),
                    ),
                    const SizedBox(height: KleanSpacing.sm),
                  ],
                ],
                const SizedBox(height: KleanSpacing.xl),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _StatChip extends StatelessWidget {
  const _StatChip({
    required this.label,
    required this.count,
    required this.toneColor,
    required this.bgColor,
    required this.onTap,
  });

  final String label;
  final int count;
  final Color toneColor;
  final Color bgColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      button: true,
      label: '$label: $count',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(KleanRadii.md),
        child: Container(
          constraints: const BoxConstraints(minHeight: 56),
          padding: const EdgeInsets.symmetric(
            horizontal: KleanSpacing.md,
            vertical: KleanSpacing.sm,
          ),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(KleanRadii.md),
            border: Border.all(color: toneColor.withValues(alpha: 0.22)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              Text(
                count.toString(),
                style: context.text.titleLarge?.copyWith(
                  color: toneColor,
                ).tabular,
              ),
              const SizedBox(height: 2),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.text.labelSmall?.copyWith(
                  color: colors.inkPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CompactTaskRow extends StatelessWidget {
  const _CompactTaskRow({
    required this.task,
    required this.now,
    required this.onToggle,
    required this.onTap,
  });

  final TaskItem task;
  final DateTime now;
  final VoidCallback onToggle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return KleanCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(
        horizontal: KleanSpacing.sm,
        vertical: KleanSpacing.sm,
      ),
      child: Row(
        children: <Widget>[
          SizedBox(
            width: 48,
            height: 48,
            child: Semantics(
              label: 'Mark "${task.title}" complete',
              checked: task.status == TaskStatus.completed,
              child: Checkbox(
                value: task.status == TaskStatus.completed,
                onChanged: (_) => onToggle(),
              ),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  task.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.titleSmall,
                ),
                const SizedBox(height: 2),
                Text(
                  '${KleanFormatters.categoryLabel(task.category)} · ${KleanFormatters.formatDurationMinutes(task.estimatedMinutes)}',
                  style: context.text.bodyMedium?.copyWith(
                    fontSize: 12,
                  ).tabular,
                ),
              ],
            ),
          ),
          const SizedBox(width: KleanSpacing.sm),
          if (task.deadline != null)
            KleanBadge.status(
              label: KleanFormatters.formatDeadline(task.deadline, now: now),
              tone: task.isOverdue
                  ? KleanBadgeTone.danger
                  : (task.isDueToday
                      ? KleanBadgeTone.accent
                      : KleanBadgeTone.neutral),
              compact: true,
            ),
          const SizedBox(width: KleanSpacing.xs),
          Icon(
            Icons.chevron_right_rounded,
            size: 18,
            color: colors.inkMuted,
          ),
        ],
      ),
    );
  }
}
