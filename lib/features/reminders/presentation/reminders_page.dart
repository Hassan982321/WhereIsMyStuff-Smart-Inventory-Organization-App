import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/routes.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_dimens.dart';
import '../../../core/database/app_database.dart';
import '../../../core/services/notification_service.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/app_buttons.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/app_top_bar.dart';
import '../../../core/widgets/state_widgets.dart';
import '../../items/data/catalog_provider.dart';
import '../../items/domain/catalog.dart';
import '../../items/presentation/widgets/item_widgets.dart';
import '../../organizer/presentation/widgets/organizer_widgets.dart';
import '../data/reminder_repository.dart';
import 'widgets/reminder_card.dart';

final _notifEnabledProvider = FutureProvider.autoDispose<bool>((ref) => ref.read(notificationServiceProvider).areEnabled());

class RemindersPage extends ConsumerStatefulWidget {
  const RemindersPage({super.key});

  @override
  ConsumerState<RemindersPage> createState() => _RemindersPageState();
}

class _RemindersPageState extends ConsumerState<RemindersPage> {
  bool _showDone = false;

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(remindersProvider);
    final h = AppSpacing.screen(context);
    return Scaffold(
      appBar: const AppTopBar(title: 'Reminders'),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push(Routes.reminderEdit),
        icon: const Icon(Icons.add_alert_rounded),
        label: const Text('New reminder'),
      ),
      body: AsyncView(
        value: async,
        data: (all) {
          final upcoming = all.where((r) => !r.isDone).toList();
          final done = all.where((r) => r.isDone).toList()..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
          final list = _showDone ? done : upcoming;
          final suggestions = _suggestions(ref.watch(catalogValueProvider), all);
          return ListView(
            padding: EdgeInsets.fromLTRB(h, AppSpacing.xs, h, 120),
            children: [
              const _PermissionBanner(),
              FilterSegments<bool>(
                segments: [(false, 'Upcoming', upcoming.length), (true, 'Done', done.length)],
                value: _showDone,
                onChanged: (v) => setState(() => _showDone = v),
              ),
              const SizedBox(height: AppSpacing.md),
              if (list.isEmpty)
                EmptyStateWidget(
                  compact: true,
                  icon: Icons.notifications_none_rounded,
                  title: _showDone ? 'Nothing completed yet' : 'No upcoming reminders',
                  message: _showDone
                      ? 'Completed reminders will appear here.'
                      : 'Get notified before warranties end, documents expire or things need servicing.',
                  actionLabel: _showDone ? null : 'Create reminder',
                  onAction: _showDone ? null : () => context.push(Routes.reminderEdit),
                )
              else
                for (final r in list) Padding(padding: const EdgeInsets.only(bottom: AppSpacing.sm), child: ReminderCard(reminder: r)),
              if (!_showDone && suggestions.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.md),
                const SectionHeader(title: 'Suggested', subtitle: 'Items with dates but no reminder'),
                for (final s in suggestions.take(6)) _SuggestionTile(view: s.$1, type: s.$2, date: s.$3),
              ],
            ],
          );
        },
      ),
    );
  }

  List<(ItemView, String, DateTime)> _suggestions(Catalog catalog, List<Reminder> reminders) {
    final existing = <String>{for (final r in reminders) '${r.itemId}:${r.type}'};
    final now = DateTime.now();
    final out = <(ItemView, String, DateTime)>[];
    for (final v in catalog.active) {
      final w = v.item.warrantyExpiresOn;
      if (w != null && w.isAfter(now) && !existing.contains('${v.id}:${ReminderTypes.warranty}')) out.add((v, ReminderTypes.warranty, w));
      final e = v.item.expiresOn;
      if (e != null && e.isAfter(now) && !existing.contains('${v.id}:${ReminderTypes.expiry}')) out.add((v, ReminderTypes.expiry, e));
    }
    out.sort((a, b) => a.$3.compareTo(b.$3));
    return out;
  }
}

class _SuggestionTile extends ConsumerWidget {
  const _SuggestionTile({required this.view, required this.type, required this.date});
  final ItemView view;
  final String type;
  final DateTime date;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: AppCard(
        padding: const EdgeInsets.all(AppSpacing.sm),
        child: Row(children: [
          ItemThumb(view: view, size: 44),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(view.name, style: context.text.titleSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
              Text('${ReminderTypes.label(type)} ends ${Fmt.date(date)}', style: context.text.bodySmall),
            ]),
          ),
          TonalButton(
            label: 'Remind me',
            compact: true,
            expanded: false,
            onPressed: () => runGuarded(context, () async {
              final remindAt = DateTime(date.toLocal().year, date.toLocal().month, date.toLocal().day, 9);
              await ref.read(reminderRepositoryProvider).save(
                    type: type,
                    title: '${ReminderTypes.label(type)}: ${view.name}',
                    itemId: view.id,
                    remindAt: remindAt,
                    leadDays: 30,
                  );
            }, success: 'Reminder created — 30 days before'),
          ),
        ]),
      ),
    );
  }
}

class _PermissionBanner extends ConsumerWidget {
  const _PermissionBanner();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final enabled = ref.watch(_notifEnabledProvider).value ?? true;
    if (enabled) return const SizedBox.shrink();
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: AppCard(
        color: c.warningContainer,
        child: Row(children: [
          Icon(Icons.notifications_off_rounded, color: c.onWarningContainer),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text('Notifications are off. Reminders are saved, but you won’t be alerted.',
                style: context.text.bodySmall?.copyWith(color: c.onWarningContainer)),
          ),
          TextButton(
            onPressed: () async {
              await ref.read(notificationServiceProvider).requestPermission();
              ref.invalidate(_notifEnabledProvider);
            },
            child: const Text('Enable'),
          ),
        ]),
      ),
    );
  }
}
