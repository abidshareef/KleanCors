import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../app/klean_formatters.dart';
import '../../../app/providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/klean_button.dart';
import '../../../core/widgets/klean_text_field.dart';
import '../../../domain/models/task_item.dart';

const Uuid _taskUuid = Uuid();

/// Opens a modal bottom sheet to create a new [TaskItem] or edit [existingTask].
///
/// Persists the saved task via [tasksProvider] and returns it, or `null` if
/// cancelled.
Future<TaskItem?> showTaskEditorSheet(
  BuildContext context, {
  TaskItem? existingTask,
}) {
  return showModalBottomSheet<TaskItem>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => _TaskEditorSheet(existingTask: existingTask),
  );
}

class _TaskEditorSheet extends ConsumerStatefulWidget {
  const _TaskEditorSheet({this.existingTask});

  final TaskItem? existingTask;

  @override
  ConsumerState<_TaskEditorSheet> createState() => _TaskEditorSheetState();
}

class _TaskEditorSheetState extends ConsumerState<_TaskEditorSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _minutesController;
  final TextEditingController _stepController = TextEditingController();

  late TaskPriority _priority;
  late TaskCategory _category;
  DateTime? _deadline;
  int? _reminderMinutesBefore;
  late List<String> _nextSteps;
  bool _saving = false;

  bool get _isEditing => widget.existingTask != null;

  @override
  void initState() {
    super.initState();
    final task = widget.existingTask;
    _titleController = TextEditingController(text: task?.title ?? '');
    _descriptionController =
        TextEditingController(text: task?.description ?? '');
    _minutesController = TextEditingController(
      text: (task?.estimatedMinutes ?? 30).toString(),
    );
    _priority = task?.priority ?? TaskPriority.medium;
    _category = task?.category ?? TaskCategory.other;
    _deadline = task?.deadline?.toLocal();
    _reminderMinutesBefore = task?.reminderMinutesBefore;
    _nextSteps = List<String>.from(task?.nextSteps ?? const []);
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _minutesController.dispose();
    _stepController.dispose();
    super.dispose();
  }

  Future<void> _pickDeadline() async {
    final now = DateTime.now();
    final initialDate = _deadline ?? now;
    final pickedDate = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 5),
    );
    if (pickedDate == null || !mounted) return;

    final initialTime = _deadline != null
        ? TimeOfDay.fromDateTime(_deadline!)
        : const TimeOfDay(hour: 17, minute: 0);
    final pickedTime = await showTimePicker(
      context: context,
      initialTime: initialTime,
    );
    if (!mounted) return;

    final time = pickedTime ?? initialTime;
    setState(() {
      _deadline = DateTime(
        pickedDate.year,
        pickedDate.month,
        pickedDate.day,
        time.hour,
        time.minute,
      );
    });
  }

  void _addStep() {
    final text = _stepController.text.trim();
    if (text.isEmpty) return;
    setState(() {
      _nextSteps.add(text);
      _stepController.clear();
    });
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _saving = true);
    try {
      final now = DateTime.now();
      final minutes = int.parse(_minutesController.text.trim()).clamp(5, 480);
      final existing = widget.existingTask;

      final saved = existing != null
          ? existing.copyWith(
              title: _titleController.text.trim(),
              description: _descriptionController.text.trim(),
              deadline: _deadline,
              priority: _priority,
              category: _category,
              estimatedMinutes: minutes,
              nextSteps: _nextSteps,
              reminderMinutesBefore: _reminderMinutesBefore,
              updatedAt: now,
            )
          : TaskItem(
              id: _taskUuid.v4(),
              title: _titleController.text.trim(),
              description: _descriptionController.text.trim(),
              deadline: _deadline,
              priority: _priority,
              category: _category,
              estimatedMinutes: minutes,
              nextSteps: _nextSteps,
              reminderMinutesBefore: _reminderMinutesBefore,
              createdAt: now,
              updatedAt: now,
            );

      final notifier = ref.read(tasksProvider.notifier);
      if (_isEditing) {
        await notifier.updateTask(saved);
      } else {
        await notifier.addTask(saved);
      }

      if (mounted) {
        Navigator.of(context).pop(saved);
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.88,
        minChildSize: 0.55,
        maxChildSize: 0.96,
        builder: (context, scrollController) {
          return Column(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  KleanSpacing.lg,
                  KleanSpacing.md,
                  KleanSpacing.sm,
                  KleanSpacing.sm,
                ),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        _isEditing ? 'Edit Task' : 'New Task',
                        style: context.text.titleLarge,
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      tooltip: 'Close',
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
              ),
              Divider(color: colors.border),
              Expanded(
                child: Form(
                  key: _formKey,
                  child: ListView(
                    controller: scrollController,
                    padding: const EdgeInsets.all(KleanSpacing.lg),
                    children: <Widget>[
                      KleanTextField(
                        controller: _titleController,
                        label: 'Title',
                        hint: 'e.g., Submit CS 204 lab report',
                        textInputAction: TextInputAction.next,
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return 'Please enter a task title.';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: KleanSpacing.lg),
                      KleanTextField(
                        controller: _descriptionController,
                        label: 'Notes (optional)',
                        hint: 'Context, links, or submission rules',
                        minLines: 2,
                        maxLines: 4,
                      ),
                      const SizedBox(height: KleanSpacing.lg),
                      Text('Priority', style: context.text.labelLarge),
                      const SizedBox(height: KleanSpacing.sm),
                      SegmentedButton<TaskPriority>(
                        segments: const <ButtonSegment<TaskPriority>>[
                          ButtonSegment(
                            value: TaskPriority.high,
                            label: Text('High'),
                            icon: Icon(Icons.priority_high_rounded, size: 16),
                          ),
                          ButtonSegment(
                            value: TaskPriority.medium,
                            label: Text('Medium'),
                            icon: Icon(Icons.flag_outlined, size: 16),
                          ),
                          ButtonSegment(
                            value: TaskPriority.low,
                            label: Text('Low'),
                            icon: Icon(Icons.low_priority_rounded, size: 16),
                          ),
                        ],
                        selected: <TaskPriority>{_priority},
                        onSelectionChanged: (selection) {
                          setState(() => _priority = selection.first);
                        },
                      ),
                      const SizedBox(height: KleanSpacing.lg),
                      Text('Category', style: context.text.labelLarge),
                      const SizedBox(height: KleanSpacing.sm),
                      Wrap(
                        spacing: KleanSpacing.sm,
                        runSpacing: KleanSpacing.sm,
                        children: <Widget>[
                          for (final category in TaskCategory.values)
                            ChoiceChip(
                              avatar: Icon(
                                KleanFormatters.categoryIcon(category),
                                size: 16,
                                color: _category == category
                                    ? colors.accent
                                    : colors.inkSecondary,
                              ),
                              label:
                                  Text(KleanFormatters.categoryLabel(category)),
                              selected: _category == category,
                              onSelected: (_) {
                                setState(() => _category = category);
                              },
                            ),
                        ],
                      ),
                      const SizedBox(height: KleanSpacing.lg),
                      KleanTextField(
                        controller: _minutesController,
                        label: 'Estimated Duration (minutes)',
                        hint: '30',
                        keyboardType: TextInputType.number,
                        inputFormatters: <TextInputFormatter>[
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        validator: (value) {
                          final parsed = int.tryParse(value?.trim() ?? '');
                          if (parsed == null || parsed < 5 || parsed > 480) {
                            return 'Enter a duration between 5 and 480 minutes.';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: KleanSpacing.sm),
                      Wrap(
                        spacing: KleanSpacing.sm,
                        runSpacing: KleanSpacing.xs,
                        children: <Widget>[
                          for (final preset in const [15, 25, 45, 60, 90])
                            ActionChip(
                              label: Text('${preset}m', style: context.text.labelMedium?.tabular),
                              onPressed: () {
                                _minutesController.text = preset.toString();
                              },
                            ),
                        ],
                      ),
                      const SizedBox(height: KleanSpacing.lg),
                      Text('Deadline', style: context.text.labelLarge),
                      const SizedBox(height: KleanSpacing.sm),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: KleanSpacing.md,
                          vertical: KleanSpacing.sm,
                        ),
                        decoration: BoxDecoration(
                          color: colors.surface,
                          borderRadius: BorderRadius.circular(KleanRadii.md),
                          border: Border.all(color: colors.border),
                        ),
                        child: Row(
                          children: <Widget>[
                            Icon(
                              Icons.event_outlined,
                              size: 20,
                              color: _deadline != null
                                  ? colors.accent
                                  : colors.inkMuted,
                            ),
                            const SizedBox(width: KleanSpacing.md),
                            Expanded(
                              child: Text(
                                KleanFormatters.formatDeadline(_deadline),
                                style: context.text.bodyMedium?.copyWith(
                                  color: colors.inkPrimary,
                                ).tabular,
                              ),
                            ),
                            if (_deadline != null)
                              IconButton(
                                onPressed: () =>
                                    setState(() => _deadline = null),
                                tooltip: 'Clear deadline',
                                icon: const Icon(Icons.close, size: 18),
                              ),
                            TextButton(
                              onPressed: _pickDeadline,
                              child: Text(
                                _deadline == null ? 'Set date' : 'Change',
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (_deadline != null) ...<Widget>[
                        const SizedBox(height: KleanSpacing.lg),
                        Text('Reminder Lead Time', style: context.text.labelLarge),
                        const SizedBox(height: KleanSpacing.sm),
                        DropdownButtonFormField<int?>(
                          initialValue: _reminderMinutesBefore,
                          decoration: const InputDecoration(),
                          items: const <DropdownMenuItem<int?>>[
                            DropdownMenuItem(
                              value: null,
                              child: Text('Use default preference'),
                            ),
                            DropdownMenuItem(
                              value: 0,
                              child: Text('At deadline time'),
                            ),
                            DropdownMenuItem(
                              value: 15,
                              child: Text('15 minutes before'),
                            ),
                            DropdownMenuItem(
                              value: 30,
                              child: Text('30 minutes before'),
                            ),
                            DropdownMenuItem(
                              value: 60,
                              child: Text('1 hour before'),
                            ),
                            DropdownMenuItem(
                              value: 1440,
                              child: Text('1 day before'),
                            ),
                          ],
                          onChanged: (value) {
                            setState(() => _reminderMinutesBefore = value);
                          },
                        ),
                      ],
                      const SizedBox(height: KleanSpacing.lg),
                      Text('Next Steps', style: context.text.labelLarge),
                      const SizedBox(height: KleanSpacing.sm),
                      if (_nextSteps.isNotEmpty) ...<Widget>[
                        for (var i = 0; i < _nextSteps.length; i++)
                          Padding(
                            padding: const EdgeInsets.only(bottom: KleanSpacing.xs),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: KleanSpacing.md,
                                vertical: KleanSpacing.xs,
                              ),
                              decoration: BoxDecoration(
                                color: colors.surfaceSubtle,
                                borderRadius:
                                    BorderRadius.circular(KleanRadii.sm),
                                border: Border.all(color: colors.border),
                              ),
                              child: Row(
                                children: <Widget>[
                                  Text(
                                    '${i + 1}.',
                                    style: context.text.labelMedium?.tabular,
                                  ),
                                  const SizedBox(width: KleanSpacing.sm),
                                  Expanded(
                                    child: Text(
                                      _nextSteps[i],
                                      style: context.text.bodyMedium?.copyWith(
                                        color: colors.inkPrimary,
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    onPressed: () {
                                      setState(() => _nextSteps.removeAt(i));
                                    },
                                    tooltip: 'Remove step',
                                    icon: const Icon(Icons.delete_outline, size: 18),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Expanded(
                            child: KleanTextField(
                              controller: _stepController,
                              hint: 'Add a concrete next step',
                              textInputAction: TextInputAction.done,
                              onSubmitted: (_) => _addStep(),
                            ),
                          ),
                          const SizedBox(width: KleanSpacing.sm),
                          KleanSecondaryButton(
                            label: 'Add',
                            icon: Icons.add,
                            onPressed: _addStep,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.all(KleanSpacing.lg),
                decoration: BoxDecoration(
                  color: colors.surfaceElevated,
                  border: Border(top: BorderSide(color: colors.border)),
                ),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: KleanSecondaryButton(
                        label: 'Cancel',
                        onPressed: _saving
                            ? null
                            : () => Navigator.of(context).pop(),
                      ),
                    ),
                    const SizedBox(width: KleanSpacing.md),
                    Expanded(
                      flex: 2,
                      child: KleanPrimaryButton(
                        label: _isEditing ? 'Save Changes' : 'Create Task',
                        icon: Icons.check_rounded,
                        isLoading: _saving,
                        onPressed: _save,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
