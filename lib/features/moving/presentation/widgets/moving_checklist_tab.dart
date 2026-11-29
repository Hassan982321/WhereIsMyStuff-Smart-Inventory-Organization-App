import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_dimens.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/app_buttons.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_feedback.dart';
import '../../../../core/widgets/app_text_field.dart';
import '../../../../core/widgets/state_widgets.dart';
import '../../data/moving_repository.dart';

class MovingChecklistTab extends ConsumerWidget {
  const MovingChecklistTab({super.key});

  Future<void> _edit(BuildContext context, WidgetRef ref, {MovingTask? task}) =>
      showAppSheet<void>(context, title: task == null ? 'New task' : 'Edit task', builder: (_) => _TaskForm(task: task));

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(movingTasksProvider);
    final repo = ref.read(movingRepositoryProvider);
    final h = AppSpacing.screen(context);
    return Scaffold(
      floatingActionButton: FloatingActionButton(
        heroTag: 'moving-task',
        tooltip: 'Add task',
        onPressed: () => _edit(context, ref),
        child: const Icon(Icons.add_rounded),
      ),
      body: AsyncView<List<MovingTask>>(
        value: async,
        data: (tasks) {
          if (tasks.isEmpty) {
            return EmptyStateWidget(
              icon: Icons.checklist_rounded,
              title: 'Your moving checklist',
              message: 'Keep track of everything to do before and after the move.',
              actionLabel: 'Add starter checklist',
              onAction: () => runGuarded(context, repo.addStarterTasks),
              secondaryActionLabel: 'Add my own task',
              onSecondaryAction: () => _edit(context, ref),
            );
          }
          final done = tasks.where((t) => t.isDone).length;
          return Column(children: [
            Padding(
              padding: EdgeInsets.fromLTRB(h, AppSpacing.md, h, AppSpacing.xs),
              child: Row(children: [
                Text('$done of ${tasks.length} done', style: context.text.titleSmall),
                const SizedBox(width: AppSpacing.sm),
                Expanded(child: ClipRRect(borderRadius: AppRadius.pillAll, child: LinearProgressIndicator(value: done / tasks.length, minHeight: 6))),
              ]),
            ),
            Expanded(
              child: ReorderableListView.builder(
                padding: EdgeInsets.fromLTRB(h, AppSpacing.xs, h, 120),
                itemCount: tasks.length,
                onReorder: (from, to) {
                  final ids = tasks.map((t) => t.id).toList();
                  if (to > from) to -= 1;
                  ids.insert(to, ids.removeAt(from));
                  repo.reorder(ids).ignore();
                },
                itemBuilder: (_, i) {
                  final t = tasks[i];
                  return Padding(
                    key: ValueKey(t.id),
                    padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                    child: Dismissible(
                      key: ValueKey('d-${t.id}'),
                      direction: DismissDirection.endToStart,
                      background: Container(
                        alignment: Alignment.centerRight,
                        padding: const EdgeInsets.only(right: AppSpacing.lg),
                        decoration: BoxDecoration(color: context.colors.errorContainer, borderRadius: AppRadius.lgAll),
                        child: Icon(Icons.delete_outline_rounded, color: context.colors.errorStrong),
                      ),
                      confirmDismiss: (_) => ConfirmationDialog.show(context, title: 'Delete task?', message: t.title, confirmLabel: 'Delete', destructive: true),
                      onDismissed: (_) => repo.delete(t.id).ignore(),
                      child: _TaskTile(task: t, onEdit: () => _edit(context, ref, task: t)),
                    ),
                  );
                },
              ),
            ),
          ]);
        },
      ),
    );
  }
}

class _TaskTile extends ConsumerWidget {
  const _TaskTile({required this.task, required this.onEdit});
  final MovingTask task;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final overdue = !task.isDone && task.dueOn != null && Fmt.daysUntil(task.dueOn!) < 0;
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      onTap: onEdit,
      child: Row(children: [
        Checkbox(value: task.isDone, onChanged: (v) => ref.read(movingRepositoryProvider).setDone(task.id, v ?? false)),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(
              task.title,
              style: context.text.bodyLarge?.copyWith(
                decoration: task.isDone ? TextDecoration.lineThrough : null,
                color: task.isDone ? c.textSecondary : null,
              ),
            ),
            if (task.dueOn != null)
              Text(Fmt.due(task.dueOn!), style: context.text.labelSmall?.copyWith(color: overdue ? c.errorStrong : null)),
          ]),
        ),
        const Icon(Icons.drag_indicator_rounded),
        const SizedBox(width: AppSpacing.xs),
      ]),
    );
  }
}

class _TaskForm extends ConsumerStatefulWidget {
  const _TaskForm({this.task});
  final MovingTask? task;

  @override
  ConsumerState<_TaskForm> createState() => _TaskFormState();
}

class _TaskFormState extends ConsumerState<_TaskForm> {
  late final _title = TextEditingController(text: widget.task?.title);
  late DateTime? _due = widget.task?.dueOn;
  bool _saving = false;

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final repo = ref.read(movingRepositoryProvider);
    final ok = await runGuarded(context, () async {
      if (widget.task == null) {
        await repo.addTask(_title.text, dueOn: _due);
      } else {
        await repo.updateTask(widget.task!.id, title: _title.text, dueOn: _due);
      }
    });
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        AppTextField(label: 'Task', controller: _title, autofocus: true, requiredField: true, textCapitalization: TextCapitalization.sentences),
        const SizedBox(height: AppSpacing.md),
        DateField(label: 'Due date (optional)', value: _due, onChanged: (d) => setState(() => _due = d)),
        const SizedBox(height: AppSpacing.lg),
        PrimaryButton(label: widget.task == null ? 'Add task' : 'Save', isLoading: _saving, onPressed: _save),
      ]);
}
