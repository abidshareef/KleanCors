import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/klean_formatters.dart';
import '../../../app/providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/klean_card.dart';
import '../../../core/widgets/klean_empty_state.dart';
import '../../../core/widgets/klean_status_banner.dart';
import '../../../domain/models/assistant_message.dart';
import '../../../domain/models/task_item.dart';
import '../../tasks/presentation/task_editor_sheet.dart';

/// Grounded AI assistant screen that answers planning questions strictly
/// from the user's persisted tasks, schedule, and preferences.
class AssistantScreen extends ConsumerStatefulWidget {
  const AssistantScreen({super.key});

  @override
  ConsumerState<AssistantScreen> createState() => _AssistantScreenState();
}

class _AssistantScreenState extends ConsumerState<AssistantScreen> {
  final _formKey = GlobalKey<FormState>();
  final TextEditingController _inputController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  static const List<String> _suggestedQuestions = <String>[
    'What should I complete today?',
    'Which deadlines are approaching?',
    'What am I falling behind on?',
    'Create a realistic plan for tomorrow',
  ];

  @override
  void dispose() {
    _inputController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _send([String? presetQuestion]) async {
    final text = presetQuestion ?? _inputController.text.trim();
    if (presetQuestion == null &&
        !(_formKey.currentState?.validate() ?? false)) {
      return;
    }
    if (text.isEmpty) return;

    if (presetQuestion == null) {
      _inputController.clear();
    }

    await ref.read(assistantProvider.notifier).sendMessage(text);
    _scrollToBottom();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> _confirmClearHistory() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear conversation?'),
        content: const Text(
          'Delete all saved messages in this assistant thread? Your tasks and schedule remain untouched.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(
              'Clear',
              style: TextStyle(color: ctx.colors.danger),
            ),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(assistantProvider.notifier).clearHistory();
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final assistantAsync = ref.watch(assistantProvider);
    final tasks = ref.watch(tasksProvider).value ?? const <TaskItem>[];
    final taskById = <String, TaskItem>{
      for (final task in tasks) task.id: task,
    };

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        title: const Text('Assistant'),
        actions: <Widget>[
          if ((assistantAsync.value?.messages.isNotEmpty ?? false))
            IconButton(
              onPressed: _confirmClearHistory,
              tooltip: 'Clear conversation',
              icon: const Icon(Icons.delete_sweep_outlined),
            ),
          const SizedBox(width: KleanSpacing.xs),
        ],
      ),
      body: assistantAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Padding(
          padding: const EdgeInsets.all(KleanSpacing.lg),
          child: Center(
            child: KleanStatusBanner(
              severity: KleanBannerSeverity.error,
              title: 'Could not load conversation',
              message: KleanFormatters.friendlyError(error),
              actionLabel: 'Retry',
              onAction: () => ref.invalidate(assistantProvider),
            ),
          ),
        ),
        data: (state) {
          return Column(
            children: <Widget>[
              if (state.lastProviderNote != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    KleanSpacing.lg,
                    KleanSpacing.sm,
                    KleanSpacing.lg,
                    0,
                  ),
                  child: KleanStatusBanner(
                    severity: KleanBannerSeverity.info,
                    message: state.lastProviderNote!,
                  ),
                ),
              Expanded(
                child: state.messages.isEmpty
                    ? ListView(
                        padding: const EdgeInsets.all(KleanSpacing.lg),
                        children: <Widget>[
                          const KleanEmptyState(
                            icon: Icons.auto_awesome_outlined,
                            title: 'Grounded Schedule Assistant',
                            subtitle:
                                'Ask about priorities, approaching deadlines, overdue tasks, or how to fit work into your available time.',
                          ),
                          const SizedBox(height: KleanSpacing.sm),
                          Wrap(
                            spacing: KleanSpacing.sm,
                            runSpacing: KleanSpacing.sm,
                            alignment: WrapAlignment.center,
                            children: <Widget>[
                              for (final q in _suggestedQuestions)
                                ActionChip(
                                  avatar: const Icon(
                                    Icons.chat_bubble_outline_rounded,
                                    size: 16,
                                  ),
                                  label: Text(q),
                                  onPressed: state.isSending
                                      ? null
                                      : () => _send(q),
                                ),
                            ],
                          ),
                        ],
                      )
                    : ListView.separated(
                        controller: _scrollController,
                        padding: const EdgeInsets.all(KleanSpacing.lg),
                        itemCount:
                            state.messages.length + (state.isSending ? 1 : 0),
                        separatorBuilder: (_, _) =>
                            const SizedBox(height: KleanSpacing.md),
                        itemBuilder: (context, index) {
                          if (index >= state.messages.length) {
                            return Align(
                              alignment: Alignment.centerLeft,
                              child: KleanCard(
                                backgroundColor: colors.surfaceSubtle,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: <Widget>[
                                    SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: colors.accent,
                                      ),
                                    ),
                                    const SizedBox(width: KleanSpacing.md),
                                    Text(
                                      'Reviewing your tasks and schedule…',
                                      style: context.text.bodyMedium,
                                    ),
                                  ],
                                ),
                              ),
                            );
                          }

                          final message = state.messages[index];
                          final citedTasks = message.citedTaskIds
                              .map((id) => taskById[id])
                              .whereType<TaskItem>()
                              .toList();

                          return _MessageBubble(
                            message: message,
                            citedTasks: citedTasks,
                            onTapTask: (task) => showTaskEditorSheet(
                              context,
                              existingTask: task,
                            ),
                          );
                        },
                      ),
              ),
              if (state.messages.isNotEmpty)
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(
                    KleanSpacing.lg,
                    0,
                    KleanSpacing.lg,
                    KleanSpacing.sm,
                  ),
                  child: Row(
                    children: <Widget>[
                      for (final q in _suggestedQuestions) ...<Widget>[
                        ActionChip(
                          label: Text(q),
                          onPressed: state.isSending ? null : () => _send(q),
                        ),
                        const SizedBox(width: KleanSpacing.sm),
                      ],
                    ],
                  ),
                ),
              Container(
                padding: const EdgeInsets.fromLTRB(
                  KleanSpacing.lg,
                  KleanSpacing.sm,
                  KleanSpacing.lg,
                  KleanSpacing.md,
                ),
                decoration: BoxDecoration(
                  color: colors.surface,
                  border: Border(top: BorderSide(color: colors.border)),
                ),
                child: SafeArea(
                  top: false,
                  child: Form(
                    key: _formKey,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: <Widget>[
                        Expanded(
                          child: TextFormField(
                            controller: _inputController,
                            minLines: 1,
                            maxLines: 4,
                            textInputAction: TextInputAction.send,
                            onFieldSubmitted: (_) {
                              if (!state.isSending) _send();
                            },
                            decoration: const InputDecoration(
                              hintText: 'Ask about your tasks or schedule…',
                            ),
                            validator: (value) {
                              if (value == null || value.trim().isEmpty) {
                                return 'Enter a question first.';
                              }
                              return null;
                            },
                          ),
                        ),
                        const SizedBox(width: KleanSpacing.sm),
                        SizedBox(
                          height: 48,
                          width: 48,
                          child: IconButton.filled(
                            onPressed: state.isSending ? null : () => _send(),
                            tooltip: 'Send question',
                            style: IconButton.styleFrom(
                              backgroundColor: colors.accent,
                              foregroundColor: colors.onAccent,
                            ),
                            icon: state.isSending
                                ? SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: colors.onAccent,
                                    ),
                                  )
                                : const Icon(Icons.arrow_upward_rounded),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({
    required this.message,
    required this.citedTasks,
    required this.onTapTask,
  });

  final AssistantMessage message;
  final List<TaskItem> citedTasks;
  final ValueChanged<TaskItem> onTapTask;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isUser = message.role == MessageRole.user;

    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 580),
        child: Column(
          crossAxisAlignment:
              isUser ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: <Widget>[
            KleanCard(
              backgroundColor: message.isError
                  ? colors.dangerSoft
                  : (isUser ? colors.accentSoft : colors.surface),
              borderColor: message.isError
                  ? colors.danger.withValues(alpha: 0.35)
                  : (isUser
                      ? colors.accent.withValues(alpha: 0.25)
                      : colors.border),
              padding: const EdgeInsets.all(KleanSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    message.content,
                    style: context.text.bodyLarge?.copyWith(
                      color: colors.inkPrimary,
                    ),
                  ),
                  const SizedBox(height: KleanSpacing.xs),
                  Text(
                    KleanFormatters.formatClock(message.createdAt),
                    style: context.text.labelSmall,
                  ),
                ],
              ),
            ),
            if (citedTasks.isNotEmpty) ...<Widget>[
              const SizedBox(height: KleanSpacing.sm),
              Wrap(
                spacing: KleanSpacing.sm,
                runSpacing: KleanSpacing.xs,
                children: <Widget>[
                  for (final task in citedTasks)
                    ActionChip(
                      avatar: Icon(
                        task.status == TaskStatus.completed
                            ? Icons.check_circle_outline
                            : Icons.task_alt_rounded,
                        size: 16,
                        color: colors.sage,
                      ),
                      label: Text(
                        task.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onPressed: () => onTapTask(task),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
