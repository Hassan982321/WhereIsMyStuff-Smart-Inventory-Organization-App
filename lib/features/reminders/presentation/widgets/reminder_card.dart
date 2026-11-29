import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router/routes.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_dimens.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_feedback.dart';
import '../../../items/data/catalog_provider.dart';
import '../../../items/presentation/widgets/item_widgets.dart';
import '../../../organizer/presentation/widgets/organizer_widgets.dart';
import '../../data/reminder_repository.dart';

IconData reminderIcon(String type) => switch (type) {
      ReminderTypes.warranty => Icons.verified_user_rounded,
      ReminderTypes.expiry => Icons.hourglass_bottom_rounded,
      ReminderTypes.document => Icons.badge_rounded,
      ReminderTypes.maintenance => Icons.build_circle_rounded,
      ReminderTypes.loan => Icons.handshake_rounded,
      _ => Icons.notifications_active_rounded,
    };

Color reminderColor(BuildContext context, String type) {
  final c = context.colors;
  return switch (type) {
    ReminderTypes.warranty => c.info,
    ReminderTypes.expiry => c.onWarningContainer,
    ReminderTypes.document => const Color(0xFF6A5ACD),
    ReminderTypes.maintenance => const Color(0xFF7A6A58),
    _ => c.primary,
  };
}

class ReminderCard extends ConsumerWidget {
  const ReminderCard({super.key, required this.reminder});
  final Reminder reminder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = reminder;
    final item = r.itemId == null ? null : ref.watch(itemViewProvider(r.itemId!));
    final repo = ref.read(reminderRepositoryProvider);
    final c = context.colors;
    return AppCard(
      onTap: () => context.push('${Routes.reminderEdit}?id=${r.id}'),
      padding: const EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.sm, AppSpacing.xs, AppSpacing.sm),
      child: Row(
        children: [
          item != null ? ItemThumb(view: item, size: 48) : IconTile.tinted(reminderIcon(r.type), reminderColor(context, r.type), size: 48),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(r.title,
                    style: context.text.titleSmall?.copyWith(
                      decoration: r.isDone ? TextDecoration.lineThrough : null,
                      color: r.isDone ? c.textSecondaryStrong : null,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis),
                const SizedBox(height: 4),
                Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  DuePill(due: r.remindAt, done: r.isDone),
                  Text('${ReminderTypes.label(r.type)} · ${Fmt.time(r.remindAt)}', style: context.text.bodySmall),
                  if (r.repeat != 'none') Icon(Icons.repeat_rounded, size: 14, color: c.textSecondary),
                ]),
              ],
            ),
          ),
          IconButton(
            tooltip: r.isDone ? 'Mark as not done' : (r.repeat == 'none' ? 'Mark done' : 'Done — schedule next'),
            icon: Icon(r.isDone ? Icons.undo_rounded : Icons.check_circle_outline_rounded, color: r.isDone ? c.textSecondary : c.success),
            onPressed: () => runGuarded(
              context,
              () => r.isDone ? repo.reopen(r.id) : repo.complete(r),
              success: r.isDone ? 'Reminder reopened' : (r.repeat == 'none' ? 'Marked as done' : 'Next reminder scheduled'),
            ),
          ),
          PopupMenuButton<String>(
            tooltip: 'More',
            onSelected: (v) async {
              if (v == 'delete') {
                final ok = await ConfirmationDialog.show(context,
                    title: 'Delete reminder?', message: '“${r.title}” will be removed.', confirmLabel: 'Delete', destructive: true);
                if (ok && context.mounted) await runGuarded(context, () => repo.delete(r.id), success: 'Reminder deleted');
              } else if (v == 'item' && r.itemId != null) {
                context.push(Routes.item(r.itemId!));
              }
            },
            itemBuilder: (_) => [
              if (r.itemId != null) const PopupMenuItem(value: 'item', child: Text('Open item')),
              const PopupMenuItem(value: 'delete', child: Text('Delete')),
            ],
          ),
        ],
      ),
    );
  }
}
