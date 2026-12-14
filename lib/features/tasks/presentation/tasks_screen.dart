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
import '../../../core/widgets/klean_status_banner.dart';
import '../../../core/widgets/klean_text_field.dart';
import '../../../domain/models/task_item.dart';
import 'task_editor_sheet.dart';

/// Filterable, searchable task workspace with completion toggles, next-step
/// inspection, and quick edit/reschedule/focus/delete actions.
class TasksScreen extends ConsumerStatefulWidget {
  const TasksScreen({super.key});

  @override
  ConsumerState<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends ConsumerState<TasksScreen> {
  final TextEditingController _searchController = TextEditingController();
  TaskCategory? _selectedCategory;
  String _searchQuery = '';
  final Set<String> _expandedTaskIds = <String>{};

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<TaskItem> _applyFilters(
    List<TaskItem> allTasks,
    TaskFilterTab tab,
  ) {
    final now = DateTime.now();
    final todayEnd = DateTime(now.year, now.month, now.day, 23, 59, 59);
    final query = _searchQuery.trim().toLowerCase();

    return allTasks.where((task) {
      if (_selectedCategory != null && task.category != _selectedCategory) {
        return false;
      }
      if (query.isNotEmpty) {
        final inTitle = task.title.toLowerCase().contains(query);
        final inDesc = task.description.toLowerCase().contains(query);
        final inSteps =
            task.nextSteps.any((s) => s.toLowerCase().contains(query));
        if (!inTitle && !inDesc && !inSteps) return false;
      }

      switch (tab) {
        case TaskFilterTab.today:
          if (task.status == TaskStatus.completed) return false;
          if (task.isDueToday || task.isOverdue) return true;
          return false;
        case TaskFilterTab.upcoming:
          if (task.status == TaskStatus.completed) return false;
          final dl = task.deadline?.toLocal();
          return dl != null && dl.isAfter(todayEnd);
        case TaskFilterTab.overdue:
          return task.isOverdue;
        case TaskFilterTab.completed:
          return task.status == TaskStatus.completed;
        case TaskFilterTab.all:
          return true;
      }
    }).toList();
  }

  Future<void> _rescheduleDeadline(TaskItem task) async {
    final now = DateTime.now();
    final initial = task.deadline?.toLocal() ?? now;
    final pickedDate = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 5),
    );
    if (pickedDate == null || !mounted) return;

    final pickedTime = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
    );
    if (!mounted) return;

    final time = pickedTime ?? TimeOfDay.fromDateTime(initial);
    final updatedDeadline = DateTime(
      pickedDate.year,
      pickedDate.month,
      pickedDate.day,
      time.hour,
      time.minute,
    );

    await ref.read(tasksProvider.notifier).updateTask(
          task.copyWith(
            deadline: updatedDeadline,
            updatedAt: DateTime.now(),
          ),
        );
  }

  Future<void> _confirmDelete(TaskItem task) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete task?'),
        content: Text('Remove "${task.title}" from your task list?'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(
              'Delete',
              style: TextStyle(color: ctx.colors.danger),
            ),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(tasksProvider.notifier).deleteTask(task.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final tasksAsync = ref.watch(tasksProvider);
    final activeTab = ref.watch(tasksFilterProvider);

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        title: const Text('My Tasks'),
        actions: <Widget>[
          Padding(
            padding: const EdgeInsets.only(right: KleanSpacing.md),
            child: KleanPrimaryButton(
              label: 'New Task',
              icon: Icons.add,
              onPressed: () => showTaskEditorSheet(context),
            ),
          ),
        ],
      ),
      body: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(
              KleanSpacing.lg,
              KleanSpacing.sm,
              KleanSpacing.lg,
              KleanSpacing.sm,
            ),
            child: KleanTextField(
              controller: _searchController,
              hint: 'Search tasks, notes, or steps…',
              prefixIcon: Icons.search_rounded,
              suffixIcon: _searchQuery.isNotEmpty
                  ? IconButton(
                      onPressed: () {
                        _searchController.clear();
                        setState(() => _searchQuery = '');
                      },
                      tooltip: 'Clear search',
                      icon: const Icon(Icons.close, size: 18),
                    )
                  : null,
              onChanged: (value) => setState(() => _searchQuery = value),
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: KleanSpacing.lg),
            child: Row(
              children: <Widget>[
                for (final tab in TaskFilterTab.values) ...<Widget>[
                  ChoiceChip(
                    label: Text(_tabLabel(tab)),
                    selected: activeTab == tab,
                    onSelected: (_) =>
                        ref.read(tasksFilterProvider.notifier).setTab(tab),
                  ),
                  const SizedBox(width: KleanSpacing.sm),
                ],
              ],
            ),
          ),
          const SizedBox(height: KleanSpacing.sm),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: KleanSpacing.lg),
            child: Row(
              children: <Widget>[
                FilterChip(
                  label: const Text('All Categories'),
                  selected: _selectedCategory == null,
                  onSelected: (_) => setState(() => _selectedCategory = null),
                ),
                const SizedBox(width: KleanSpacing.sm),
                for (final cat in TaskCategory.values) ...<Widget>[
                  FilterChip(
                    avatar: Icon(
                      KleanFormatters.categoryIcon(cat),
                      size: 16,
                      color: _selectedCategory == cat
                          ? colors.accent
                          : colors.inkSecondary,
                    ),
                    label: Text(KleanFormatters.categoryLabel(cat)),
                    selected: _selectedCategory == cat,
                    onSelected: (selected) {
                      setState(() => _selectedCategory = selected ? cat : null);
                    },
                  ),
                  const SizedBox(width: KleanSpacing.sm),
                ],
              ],
            ),
          ),
          const SizedBox(height: KleanSpacing.sm),
          Divider(color: colors.border),
          Expanded(
            child: tasksAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, _) => Padding(
                padding: const EdgeInsets.all(KleanSpacing.lg),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    KleanStatusBanner(
                      severity: KleanBannerSeverity.error,
                      title: 'Could not load tasks',
                      message: KleanFormatters.friendlyError(error),
                      actionLabel: 'Retry',
                      onAction: () =>
                          ref.read(tasksProvider.notifier).refresh(),
                    ),
                  ],
                ),
              ),
              data: (allTasks) {
                final filtered = _applyFilters(allTasks, activeTab);
                if (allTasks.isEmpty) {
                  return KleanEmptyState(
                    icon: Icons.task_alt_rounded,
                    title: 'No tasks yet',
                    subtitle:
                        'Capture a message, screenshot, or voice memo—or create a task manually to get started.',
                    actionLabel: 'Create First Task',
                    actionIcon: Icons.add,
                    onAction: () => showTaskEditorSheet(context),
                  );
                }

                if (filtered.isEmpty) {
                  return KleanEmptyState(
                    icon: Icons.filter_list_off_rounded,
                    title: 'No matching tasks',
                    subtitle:
                        'No tasks match "${_tabLabel(activeTab)}" with your current filters.',
                    actionLabel: 'Show All Tasks',
                    secondaryAction: true,
                    onAction: () {
                      _searchController.clear();
                      setState(() {
                        _searchQuery = '';
                        _selectedCategory = null;
                      });
                      ref
                          .read(tasksFilterProvider.notifier)
                          .setTab(TaskFilterTab.all);
                    },
                  );
                }

                return RefreshIndicator(
                  onRefresh: () => ref.read(tasksProvider.notifier).refresh(),
                  child: ListView.separated(
                    padding: const EdgeInsets.all(KleanSpacing.lg),
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) =>
                        const SizedBox(height: KleanSpacing.md),
                    itemBuilder: (context, index) {
                      final task = filtered[index];
                      return _TaskTile(
                        task: task,
                        isExpanded: _expandedTaskIds.contains(task.id),
                        onToggleExpand: () {
                          setState(() {
                            if (!_expandedTaskIds.remove(task.id)) {
                              _expandedTaskIds.add(task.id);
                            }
                          });
                        },
                        onToggleComplete: () => ref
                            .read(tasksProvider.notifier)
                            .toggleComplete(task.id),
                        onEdit: () =>
                            showTaskEditorSheet(context, existingTask: task),
                        onReschedule: () => _rescheduleDeadline(task),
                        onStartFocus: () {
                          ref
                              .read(plannerFocusRequestProvider.notifier)
                              .requestFocusForTask(task.id);
                          context.go(AppRoutes.planner);
                        },
                        onDelete: () => _confirmDelete(task),
                      );
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  static String _tabLabel(TaskFilterTab tab) => switch (tab) {
        TaskFilterTab.today => 'Today',
        TaskFilterTab.upcoming => 'Upcoming',
        TaskFilterTab.overdue => 'Overdue',
        TaskFilterTab.completed => 'Completed',
        TaskFilterTab.all => 'All',
      };
}

class _TaskTile extends StatelessWidget {
  const _TaskTile({
    required this.task,
    required this.isExpanded,
    required this.onToggleExpand,
    required this.onToggleComplete,
    required this.onEdit,
    required this.onReschedule,
    required this.onStartFocus,
    required this.onDelete,
  });

  final TaskItem task;
  final bool isExpanded;
  final VoidCallback onToggleExpand;
  final VoidCallback onToggleComplete;
  final VoidCallback onEdit;
  final VoidCallback onReschedule;
  final VoidCallback onStartFocus;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDone = task.status == TaskStatus.completed;
    final isOverdue = task.isOverdue;

    return KleanCard(
      onTap: onEdit,
      borderColor: isOverdue ? colors.danger.withValues(alpha: 0.45) : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              SizedBox(
                width: 48,
                height: 48,
                child: Semantics(
                  label: 'Mark "${task.title}" complete',
                  checked: isDone,
                  child: Checkbox(
                    value: isDone,
                    onChanged: (_) => onToggleComplete(),
                  ),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: KleanSpacing.sm),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        task.title,
                        style: context.text.titleMedium?.copyWith(
                          decoration:
                              isDone ? TextDecoration.lineThrough : null,
                          color: isDone ? colors.inkMuted : colors.inkPrimary,
                        ),
                      ),
                      if (task.description.trim().isNotEmpty) ...<Widget>[
                        const SizedBox(height: KleanSpacing.xs),
                        Text(
                          task.description,
                          maxLines: isExpanded ? 6 : 2,
                          overflow: TextOverflow.ellipsis,
                          style: context.text.bodyMedium,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              PopupMenuButton<String>(
                tooltip: 'Task actions',
                onSelected: (value) {
                  switch (value) {
                    case 'edit':
                      onEdit();
                    case 'reschedule':
                      onReschedule();
                    case 'focus':
                      onStartFocus();
                    case 'delete':
                      onDelete();
                  }
                },
                itemBuilder: (context) => <PopupMenuEntry<String>>[
                  const PopupMenuItem(
                    value: 'edit',
                    child: ListTile(
                      leading: Icon(Icons.edit_outlined),
                      title: Text('Edit'),
                      dense: true,
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'reschedule',
                    child: ListTile(
                      leading: Icon(Icons.event_outlined),
                      title: Text('Reschedule'),
                      dense: true,
                    ),
                  ),
                  if (!isDone)
                    const PopupMenuItem(
                      value: 'focus',
                      child: ListTile(
                        leading: Icon(Icons.timer_outlined),
                        title: Text('Start Focus'),
                        dense: true,
                      ),
                    ),
                  PopupMenuItem(
                    value: 'delete',
                    child: ListTile(
                      leading: Icon(Icons.delete_outline, color: colors.danger),
                      title: Text(
                        'Delete',
                        style: TextStyle(color: colors.danger),
                      ),
                      dense: true,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: KleanSpacing.sm),
          Wrap(
            spacing: KleanSpacing.sm,
            runSpacing: KleanSpacing.sm,
            children: <Widget>[
              KleanBadge.priority(
                label: KleanFormatters.priorityLabel(task.priority),
                tone: KleanFormatters.priorityTone(task.priority),
                icon: KleanFormatters.priorityIcon(task.priority),
                compact: true,
              ),
              KleanBadge.category(
                label: KleanFormatters.categoryLabel(task.category),
                icon: KleanFormatters.categoryIcon(task.category),
                compact: true,
              ),
              KleanBadge.neutral(
                label: KleanFormatters.formatDurationMinutes(
                  task.estimatedMinutes,
                ),
                icon: Icons.schedule_outlined,
                compact: true,
              ),
              if (task.deadline != null)
                KleanBadge.status(
                  label: KleanFormatters.formatDeadline(task.deadline),
                  tone: isOverdue
                      ? KleanBadgeTone.danger
                      : (task.isDueToday
                          ? KleanBadgeTone.accent
                          : KleanBadgeTone.neutral),
                  icon: isOverdue
                      ? Icons.warning_amber_rounded
                      : Icons.event_outlined,
                  compact: true,
                ),
            ],
          ),
          if (task.nextSteps.isNotEmpty) ...<Widget>[
            const SizedBox(height: KleanSpacing.sm),
            InkWell(
              onTap: onToggleExpand,
              borderRadius: BorderRadius.circular(KleanRadii.sm),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: KleanSpacing.xs,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Icon(
                      isExpanded
                          ? Icons.expand_less_rounded
                          : Icons.expand_more_rounded,
                      size: 18,
                      color: colors.accent,
                    ),
                    const SizedBox(width: KleanSpacing.xs),
                    Text(
                      '${task.nextSteps.length} next ${task.nextSteps.length == 1 ? 'step' : 'steps'}',
                      style: context.text.labelMedium?.copyWith(
                        color: colors.accent,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (isExpanded) ...<Widget>[
              const SizedBox(height: KleanSpacing.xs),
              for (var i = 0; i < task.nextSteps.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        '${i + 1}. ',
                        style: context.text.bodyMedium?.tabular,
                      ),
                      Expanded(
                        child: Text(
                          task.nextSteps[i],
                          style: context.text.bodyMedium?.copyWith(
                            color: colors.inkPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ],
        ],
      ),
    );
  }
}
