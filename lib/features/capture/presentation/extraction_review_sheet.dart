import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../app/klean_formatters.dart';
import '../../../app/providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/klean_badge.dart';
import '../../../core/widgets/klean_button.dart';
import '../../../core/widgets/klean_card.dart';
import '../../../core/widgets/klean_status_banner.dart';
import '../../../core/widgets/klean_text_field.dart';
import '../../../domain/models/capture_record.dart';
import '../../../domain/models/task_item.dart';
import '../../../services/ai/extraction_models.dart';

const Uuid _captureUuid = Uuid();

/// Displays extracted task drafts for user verification, inline editing, and
/// deadline disambiguation before persisting to SQLite/local storage.
///
/// Returns `true` if the capture and/or tasks were saved.
Future<bool> showExtractionReviewSheet(
  BuildContext context, {
  required ExtractionResult extractionResult,
  required CaptureType captureType,
  required String rawContent,
  String? imagePath,
  String? extractedText,
}) async {
  final saved = await showModalBottomSheet<bool>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => _ExtractionReviewSheet(
      extractionResult: extractionResult,
      captureType: captureType,
      rawContent: rawContent,
      imagePath: imagePath,
      extractedText: extractedText,
    ),
  );
  return saved ?? false;
}

class _EditableDraft {
  _EditableDraft({
    required this.draft,
    required this.selected,
  })  : titleController = TextEditingController(text: draft.title),
        descriptionController = TextEditingController(text: draft.description),
        minutesController =
            TextEditingController(text: draft.estimatedMinutes.toString());

  ExtractedTaskDraft draft;
  bool selected;
  final TextEditingController titleController;
  final TextEditingController descriptionController;
  final TextEditingController minutesController;

  void dispose() {
    titleController.dispose();
    descriptionController.dispose();
    minutesController.dispose();
  }
}

class _ExtractionReviewSheet extends ConsumerStatefulWidget {
  const _ExtractionReviewSheet({
    required this.extractionResult,
    required this.captureType,
    required this.rawContent,
    this.imagePath,
    this.extractedText,
  });

  final ExtractionResult extractionResult;
  final CaptureType captureType;
  final String rawContent;
  final String? imagePath;
  final String? extractedText;

  @override
  ConsumerState<_ExtractionReviewSheet> createState() =>
      _ExtractionReviewSheetState();
}

class _ExtractionReviewSheetState
    extends ConsumerState<_ExtractionReviewSheet> {
  final _formKey = GlobalKey<FormState>();
  late final List<_EditableDraft> _items;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _items = widget.extractionResult.tasks
        .map((d) => _EditableDraft(draft: d, selected: true))
        .toList();
  }

  @override
  void dispose() {
    for (final item in _items) {
      item.dispose();
    }
    super.dispose();
  }

  void _addBlankDraft() {
    setState(() {
      _items.add(
        _EditableDraft(
          draft: ExtractedTaskDraft(
            id: 'manual_${_items.length + 1}',
            title: '',
          ),
          selected: true,
        ),
      );
    });
  }

  Future<void> _pickDeadline(_EditableDraft item) async {
    final now = DateTime.now();
    final initialDate = item.draft.deadline?.toLocal() ?? now;
    final pickedDate = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 5),
    );
    if (pickedDate == null || !mounted) return;

    final initialTime = item.draft.deadline != null
        ? TimeOfDay.fromDateTime(item.draft.deadline!.toLocal())
        : const TimeOfDay(hour: 17, minute: 0);
    final pickedTime = await showTimePicker(
      context: context,
      initialTime: initialTime,
    );
    if (!mounted) return;

    final time = pickedTime ?? initialTime;
    final combined = DateTime(
      pickedDate.year,
      pickedDate.month,
      pickedDate.day,
      time.hour,
      time.minute,
    );

    setState(() {
      item.draft = item.draft.copyWith(
        deadline: combined,
        hasExplicitTime: true,
        deadlineUnclear: false,
      );
    });
  }

  Future<void> _saveSelected() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _saving = true);
    try {
      final now = DateTime.now();
      final captureId = _captureUuid.v4();
      final selectedItems = _items.where((e) => e.selected).toList();
      final prefs = ref.read(preferencesProvider).value;

      final tasksToSave = <TaskItem>[];
      for (final item in selectedItems) {
        final minutes =
            (int.tryParse(item.minutesController.text.trim()) ?? 30)
                .clamp(5, 480);
        final updatedDraft = item.draft.copyWith(
          title: item.titleController.text.trim(),
          description: item.descriptionController.text.trim(),
          estimatedMinutes: minutes,
        );
        tasksToSave.add(
          updatedDraft.toTaskItem(
            id: _captureUuid.v4(),
            sourceCaptureId: captureId,
            reminderMinutesBefore: prefs?.defaultReminderMinutesBefore,
            now: now,
          ),
        );
      }

      final hasUnresolved = selectedItems.any((e) => e.draft.deadlineUnclear);
      final record = CaptureRecord(
        id: captureId,
        captureType: widget.captureType,
        rawContent: widget.rawContent,
        imagePath: widget.imagePath,
        extractedText: widget.extractedText,
        processingStatus: tasksToSave.isEmpty && hasUnresolved
            ? CaptureProcessingStatus.clarificationNeeded
            : CaptureProcessingStatus.parsed,
        createdAt: now,
      );

      await ref.read(capturesProvider.notifier).saveCapture(record);
      if (tasksToSave.isNotEmpty) {
        await ref.read(tasksProvider.notifier).addTasks(tasksToSave);
      }

      if (mounted) {
        Navigator.of(context).pop(true);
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
    final selectedCount = _items.where((i) => i.selected).length;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.9,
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
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            'Review Extracted Tasks',
                            style: context.text.titleLarge,
                          ),
                          Text(
                            widget.extractionResult.sourceSummary,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: context.text.bodyMedium,
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(false),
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
                      if (widget.extractionResult.providerNote !=
                          null) ...<Widget>[
                        KleanStatusBanner(
                          severity: KleanBannerSeverity.info,
                          title: widget.extractionResult.usedCloudAi
                              ? 'Cloud AI Extraction'
                              : 'Offline Extraction Active',
                          message: widget.extractionResult.providerNote!,
                        ),
                        const SizedBox(height: KleanSpacing.md),
                      ],
                      if (widget.extractionResult.clarificationsNeeded
                          .isNotEmpty) ...<Widget>[
                        KleanStatusBanner(
                          severity: KleanBannerSeverity.warning,
                          title: 'Deadlines Need Confirmation',
                          message: widget.extractionResult.clarificationsNeeded
                              .join('\n'),
                        ),
                        const SizedBox(height: KleanSpacing.md),
                      ],
                      if (_items.isEmpty)
                        KleanCard(
                          child: Column(
                            children: <Widget>[
                              Text(
                                'No actionable tasks were automatically detected.',
                                style: context.text.titleSmall,
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: KleanSpacing.sm),
                              Text(
                                'You can add a task manually below or save the raw capture for later.',
                                style: context.text.bodyMedium,
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: KleanSpacing.md),
                              KleanSecondaryButton(
                                label: 'Add Task Draft',
                                icon: Icons.add,
                                onPressed: _addBlankDraft,
                              ),
                            ],
                          ),
                        )
                      else ...<Widget>[
                        for (var i = 0; i < _items.length; i++) ...<Widget>[
                          _DraftEditorCard(
                            item: _items[i],
                            index: i,
                            onToggleSelected: (val) {
                              setState(() => _items[i].selected = val);
                            },
                            onRemove: () {
                              setState(() {
                                final removed = _items.removeAt(i);
                                removed.dispose();
                              });
                            },
                            onPickDeadline: () => _pickDeadline(_items[i]),
                            onClearDeadline: () {
                              setState(() {
                                _items[i].draft = _items[i].draft.copyWith(
                                  deadline: null,
                                  hasExplicitTime: false,
                                );
                              });
                            },
                            onPriorityChanged: (priority) {
                              setState(() {
                                _items[i].draft = _items[i]
                                    .draft
                                    .copyWith(priority: priority);
                              });
                            },
                            onCategoryChanged: (category) {
                              setState(() {
                                _items[i].draft = _items[i]
                                    .draft
                                    .copyWith(category: category);
                              });
                            },
                          ),
                          const SizedBox(height: KleanSpacing.md),
                        ],
                        Align(
                          alignment: Alignment.centerLeft,
                          child: KleanSecondaryButton(
                            label: 'Add Another Task',
                            icon: Icons.add,
                            onPressed: _addBlankDraft,
                          ),
                        ),
                      ],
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
                        label: 'Discard',
                        onPressed: _saving
                            ? null
                            : () => Navigator.of(context).pop(false),
                      ),
                    ),
                    const SizedBox(width: KleanSpacing.md),
                    Expanded(
                      flex: 2,
                      child: KleanPrimaryButton(
                        label: selectedCount == 0
                            ? 'Save Capture Only'
                            : 'Save $selectedCount ${selectedCount == 1 ? 'Task' : 'Tasks'}',
                        icon: Icons.check_rounded,
                        isLoading: _saving,
                        onPressed: _saveSelected,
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

class _DraftEditorCard extends StatelessWidget {
  const _DraftEditorCard({
    required this.item,
    required this.index,
    required this.onToggleSelected,
    required this.onRemove,
    required this.onPickDeadline,
    required this.onClearDeadline,
    required this.onPriorityChanged,
    required this.onCategoryChanged,
  });

  final _EditableDraft item;
  final int index;
  final ValueChanged<bool> onToggleSelected;
  final VoidCallback onRemove;
  final VoidCallback onPickDeadline;
  final VoidCallback onClearDeadline;
  final ValueChanged<TaskPriority> onPriorityChanged;
  final ValueChanged<TaskCategory> onCategoryChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final draft = item.draft;

    return KleanCard(
      borderColor: draft.deadlineUnclear
          ? colors.amber.withValues(alpha: 0.6)
          : (item.selected ? colors.borderStrong : colors.border),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              SizedBox(
                width: 48,
                height: 48,
                child: Semantics(
                  label: 'Include task ${index + 1}: ${draft.title}',
                  checked: item.selected,
                  child: Checkbox(
                    value: item.selected,
                    onChanged: (v) => onToggleSelected(v ?? false),
                  ),
                ),
              ),
              Expanded(
                child: Text(
                  'Task ${index + 1}',
                  style: context.text.titleSmall,
                ),
              ),
              if (draft.deadlineUnclear)
                Padding(
                  padding: const EdgeInsets.only(right: KleanSpacing.xs),
                  child: KleanBadge.status(
                    label: 'Pick date',
                    tone: KleanBadgeTone.amber,
                    icon: Icons.help_outline_rounded,
                    compact: true,
                  ),
                ),
              IconButton(
                onPressed: onRemove,
                tooltip: 'Remove draft',
                icon: Icon(Icons.delete_outline, color: colors.inkSecondary),
              ),
            ],
          ),
          const SizedBox(height: KleanSpacing.sm),
          KleanTextField(
            controller: item.titleController,
            label: 'Title',
            enabled: item.selected,
            validator: (value) {
              if (!item.selected) return null;
              if (value == null || value.trim().isEmpty) {
                return 'Title is required for selected tasks.';
              }
              return null;
            },
          ),
          const SizedBox(height: KleanSpacing.md),
          KleanTextField(
            controller: item.descriptionController,
            label: 'Details (optional)',
            enabled: item.selected,
            minLines: 1,
            maxLines: 3,
          ),
          const SizedBox(height: KleanSpacing.md),
          Row(
            children: <Widget>[
              Expanded(
                flex: 3,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text('Deadline', style: context.text.labelLarge),
                    const SizedBox(height: KleanSpacing.xs),
                    InkWell(
                      onTap: item.selected ? onPickDeadline : null,
                      borderRadius: BorderRadius.circular(KleanRadii.md),
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 48),
                        padding: const EdgeInsets.symmetric(
                          horizontal: KleanSpacing.md,
                        ),
                        decoration: BoxDecoration(
                          color: colors.surfaceSubtle,
                          borderRadius: BorderRadius.circular(KleanRadii.md),
                          border: Border.all(
                            color: draft.deadlineUnclear
                                ? colors.amber
                                : colors.border,
                          ),
                        ),
                        child: Row(
                          children: <Widget>[
                            Icon(
                              Icons.event_outlined,
                              size: 18,
                              color: draft.deadline != null
                                  ? colors.accent
                                  : colors.inkMuted,
                            ),
                            const SizedBox(width: KleanSpacing.sm),
                            Expanded(
                              child: Text(
                                KleanFormatters.formatDeadline(draft.deadline),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: context.text.bodyMedium?.copyWith(
                                  color: colors.inkPrimary,
                                ).tabular,
                              ),
                            ),
                            if (draft.deadline != null && item.selected)
                              IconButton(
                                onPressed: onClearDeadline,
                                tooltip: 'Clear deadline',
                                icon: const Icon(Icons.close, size: 16),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: KleanSpacing.sm),
              Expanded(
                flex: 2,
                child: KleanTextField(
                  controller: item.minutesController,
                  label: 'Minutes',
                  enabled: item.selected,
                  keyboardType: TextInputType.number,
                  inputFormatters: <TextInputFormatter>[
                    FilteringTextInputFormatter.digitsOnly,
                  ],
                  validator: (value) {
                    if (!item.selected) return null;
                    final parsed = int.tryParse(value?.trim() ?? '');
                    if (parsed == null || parsed < 5 || parsed > 480) {
                      return '5–480';
                    }
                    return null;
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: KleanSpacing.md),
          Row(
            children: <Widget>[
              Expanded(
                child: DropdownButtonFormField<TaskPriority>(
                  initialValue: draft.priority,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Priority'),
                  items: TaskPriority.values
                      .map(
                        (p) => DropdownMenuItem(
                          value: p,
                          child: Text(KleanFormatters.priorityLabel(p)),
                        ),
                      )
                      .toList(),
                  onChanged: item.selected
                      ? (v) {
                          if (v != null) onPriorityChanged(v);
                        }
                      : null,
                ),
              ),
              const SizedBox(width: KleanSpacing.sm),
              Expanded(
                child: DropdownButtonFormField<TaskCategory>(
                  initialValue: draft.category,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Category'),
                  items: TaskCategory.values
                      .map(
                        (c) => DropdownMenuItem(
                          value: c,
                          child: Text(KleanFormatters.categoryLabel(c)),
                        ),
                      )
                      .toList(),
                  onChanged: item.selected
                      ? (v) {
                          if (v != null) onCategoryChanged(v);
                        }
                      : null,
                ),
              ),
            ],
          ),
          if (draft.nextSteps.isNotEmpty) ...<Widget>[
            const SizedBox(height: KleanSpacing.md),
            Text('Suggested Next Steps', style: context.text.labelMedium),
            const SizedBox(height: KleanSpacing.xs),
            for (final step in draft.nextSteps)
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text('• ', style: context.text.bodyMedium),
                    Expanded(
                      child: Text(
                        step,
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
      ),
    );
  }
}
