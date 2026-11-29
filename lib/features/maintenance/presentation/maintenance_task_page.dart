import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/routes.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_dimens.dart';
import '../../../core/database/app_database.dart';
import '../../../core/services/app_settings.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/app_buttons.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/app_top_bar.dart';
import '../../../core/widgets/state_widgets.dart';
import '../../items/data/catalog_provider.dart';
import '../../items/presentation/widgets/item_widgets.dart';
import '../data/maintenance_repository.dart';
import 'maintenance_sheets.dart';

class MaintenanceTaskPage extends ConsumerWidget {
  const MaintenanceTaskPage({super.key, required this.taskId});
  final String taskId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(maintenanceTaskProvider(taskId));
    final task = async.value;
    return Scaffold(
      appBar: AppTopBar(
        title: task?.title ?? 'Maintenance',
        actions: [
          if (task != null) IconButton(tooltip: 'Edit', icon: const Icon(Icons.edit_rounded), onPressed: () => showTaskEditor(context, task: task)),
          if (task != null)
            IconButton(
              tooltip: 'Delete',
              icon: const Icon(Icons.delete_outline_rounded),
              onPressed: () async {
                final ok = await ConfirmationDialog.show(context,
                    title: 'Delete task?', message: '“${task.title}” and its service history will be removed.', confirmLabel: 'Delete', destructive: true);
                if (!ok || !context.mounted) return;
                final done = await runGuarded(context, () => ref.read(maintenanceRepositoryProvider).deleteTask(task.id), success: 'Task deleted');
                if (done && context.mounted) context.pop();
              },
            ),
        ],
      ),
      bottomNavigationBar: task == null
          ? null
          : BottomActionBar(child: PrimaryButton(label: 'Log service', icon: Icons.task_alt_rounded, onPressed: () => showLogServiceSheet(context, task))),
      body: AsyncView(
        value: async,
        data: (t) => t == null
            ? const EmptyStateWidget(icon: Icons.search_off_rounded, title: 'Task not found', message: 'It may have been deleted.')
            : _Body(task: t),
      ),
    );
  }
}

class _Body extends ConsumerWidget {
  const _Body({required this.task});
  final MaintenanceTask task;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final item = task.itemId == null ? null : ref.watch(itemViewProvider(task.itemId!));
    final logs = ref.watch(maintenanceLogsProvider(task.id));
    final hide = ref.watch(hideValuesProvider);
    return ListView(
      padding: EdgeInsets.fromLTRB(AppSpacing.screen(context), AppSpacing.xs, AppSpacing.screen(context), AppSpacing.xxl),
      children: [
        AppCard(
          color: c.primary,
          child: Row(children: [
            Icon(Icons.event_repeat_rounded, color: c.onPrimary, size: 32),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(task.nextDueOn == null ? 'No due date' : 'Next service', style: context.text.labelMedium?.copyWith(color: c.onPrimary.withValues(alpha: 0.8))),
                Text(task.nextDueOn == null ? '—' : Fmt.due(task.nextDueOn!), style: context.text.titleLarge?.copyWith(color: c.onPrimary)),
                if (task.nextDueOn != null) Text(Fmt.date(task.nextDueOn), style: context.text.bodySmall?.copyWith(color: c.onPrimary.withValues(alpha: 0.8))),
              ]),
            ),
          ]),
        ),
        const SizedBox(height: AppSpacing.md),
        AppCard(
          child: Column(children: [
            InfoRow(icon: Icons.repeat_rounded, label: 'Interval', value: task.intervalDays == null ? 'One-time' : 'Every ${task.intervalDays} days'),
            InfoRow(icon: Icons.history_rounded, label: 'Last done', value: Fmt.date(task.lastDoneOn)),
            if (task.notes != null) InfoRow(icon: Icons.notes_rounded, label: 'Notes', value: task.notes!),
          ]),
        ),
        if (item != null) ...[
          const SizedBox(height: AppSpacing.md),
          const SectionHeader(title: 'Item'),
          AppCard(padding: const EdgeInsets.all(4), child: ItemListTile(view: item, onTap: () => context.push(Routes.item(item.id)))),
        ],
        const SizedBox(height: AppSpacing.lg),
        logs.when(
          loading: () => const SkeletonList(itemCount: 2),
          error: (e, _) => ErrorStateWidget(message: '$e'),
          data: (list) {
            final total = list.fold<double>(0, (s, l) => s + (l.cost ?? 0));
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              SectionHeader(
                title: 'Service history',
                subtitle: list.isEmpty ? null : '${Fmt.plural(list.length, 'service')}${hide || total == 0 ? '' : ' · ${Fmt.money(total)} total'}',
              ),
              if (list.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
                  child: Text('No services logged yet.', style: context.text.bodyMedium?.copyWith(color: c.textSecondaryStrong), textAlign: TextAlign.center),
                ),
              for (var i = 0; i < list.length; i++) _LogEntry(log: list[i], last: i == list.length - 1, hideCost: hide),
            ]);
          },
        ),
      ],
    );
  }
}

class _LogEntry extends ConsumerWidget {
  const _LogEntry({required this.log, required this.last, required this.hideCost});
  final MaintenanceLog log;
  final bool last;
  final bool hideCost;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    return IntrinsicHeight(
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(
          width: 28,
          child: Column(children: [
            const SizedBox(height: 6),
            Container(width: 12, height: 12, decoration: BoxDecoration(color: c.primary, shape: BoxShape.circle)),
            if (!last) Expanded(child: Container(width: 2, color: c.border)),
          ]),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.md),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(Fmt.date(log.doneOn), style: context.text.titleSmall),
                  if (log.notes != null) Text(log.notes!, style: context.text.bodyMedium),
                  if (log.cost != null && !hideCost) Text(Fmt.money(log.cost), style: context.text.bodySmall),
                ]),
              ),
              IconButton(
                tooltip: 'Delete entry',
                icon: Icon(Icons.close_rounded, size: 18, color: c.textSecondary),
                onPressed: () async {
                  final ok = await ConfirmationDialog.show(context, title: 'Delete this entry?', message: 'The service record from ${Fmt.date(log.doneOn)} will be removed.', confirmLabel: 'Delete', destructive: true);
                  if (ok && context.mounted) await runGuarded(context, () => ref.read(maintenanceRepositoryProvider).deleteLog(log.id));
                },
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}
