import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/routes.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_dimens.dart';
import '../../../core/database/app_database.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_top_bar.dart';
import '../../../core/widgets/state_widgets.dart';
import '../../items/data/catalog_provider.dart';
import '../../items/presentation/widgets/item_widgets.dart';
import '../../organizer/presentation/widgets/organizer_widgets.dart';
import '../data/maintenance_repository.dart';
import 'maintenance_sheets.dart';

class MaintenancePage extends ConsumerWidget {
  const MaintenancePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final h = AppSpacing.screen(context);
    return Scaffold(
      appBar: const AppTopBar(title: 'Maintenance'),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          final id = await showTaskEditor(context);
          if (id != null && context.mounted) context.push(Routes.maintenanceTask(id));
        },
        icon: const Icon(Icons.add_task_rounded),
        label: const Text('New task'),
      ),
      body: AsyncView(
        value: ref.watch(maintenanceTasksProvider),
        data: (tasks) {
          if (tasks.isEmpty) {
            return EmptyStateWidget(
              icon: Icons.build_circle_outlined,
              title: 'Keep things running',
              message: 'Track servicing for appliances, electronics, vehicles and tools, with recurring reminders and a service history.',
              actionLabel: 'New task',
              onAction: () => showTaskEditor(context),
            );
          }
          final now = DateTime.now();
          final overdue = tasks.where((t) => t.nextDueOn != null && Fmt.daysUntil(t.nextDueOn!, now: now) < 0).toList();
          final upcoming = tasks.where((t) => !overdue.contains(t)).toList();
          return ListView(
            padding: EdgeInsets.fromLTRB(h, AppSpacing.xs, h, 120),
            children: [
              if (overdue.isNotEmpty) ...[
                SectionHeader(title: 'Overdue', subtitle: Fmt.plural(overdue.length, 'task')),
                for (final t in overdue) _TaskTile(task: t),
                const SizedBox(height: AppSpacing.md),
              ],
              SectionHeader(title: overdue.isEmpty ? 'All tasks' : 'Upcoming', subtitle: Fmt.plural(upcoming.length, 'task')),
              for (final t in upcoming) _TaskTile(task: t),
            ],
          );
        },
      ),
    );
  }
}

class _TaskTile extends ConsumerWidget {
  const _TaskTile({required this.task});
  final MaintenanceTask task;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final item = task.itemId == null ? null : ref.watch(itemViewProvider(task.itemId!));
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: AppCard(
        onTap: () => context.push(Routes.maintenanceTask(task.id)),
        child: Row(children: [
          item != null ? ItemThumb(view: item, size: 48) : const IconTile(icon: Icons.build_rounded, size: 48),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(task.title, style: context.text.titleSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
              if (item != null) Text(item.name, style: context.text.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
              const SizedBox(height: 4),
              Wrap(spacing: 6, runSpacing: 4, children: [
                if (task.nextDueOn != null) DuePill(due: task.nextDueOn!, soonDays: 7, prefix: 'Due'),
                if (task.intervalDays != null) StatusPill(label: 'Every ${task.intervalDays} days', icon: Icons.repeat_rounded, dense: true),
                if (task.lastDoneOn != null) Text('Last ${Fmt.date(task.lastDoneOn)}', style: context.text.bodySmall),
              ]),
            ]),
          ),
          IconButton(
            tooltip: 'Log service',
            icon: Icon(Icons.task_alt_rounded, color: c.success),
            onPressed: () => showLogServiceSheet(context, task),
          ),
        ]),
      ),
    );
  }
}
