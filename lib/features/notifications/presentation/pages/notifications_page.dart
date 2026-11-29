import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router/routes.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_dimens.dart';
import '../../../../core/data/alerts.dart';
import '../../../../core/services/app_settings.dart';
import '../../../../core/services/notification_service.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_top_bar.dart';
import '../../../../core/widgets/state_widgets.dart';

final _permissionProvider = FutureProvider.autoDispose<bool>((ref) => ref.read(notificationServiceProvider).areEnabled());

/// In-app notification center: every alert computed from real records.
class NotificationsPage extends ConsumerWidget {
  const NotificationsPage({super.key});

  static IconData iconFor(AlertKind k) => switch (k) {
        AlertKind.reminder => Icons.alarm_rounded,
        AlertKind.loan => Icons.handshake_rounded,
        AlertKind.document => Icons.badge_rounded,
        AlertKind.warranty => Icons.verified_user_rounded,
        AlertKind.expiry => Icons.hourglass_bottom_rounded,
        AlertKind.maintenance => Icons.build_rounded,
        AlertKind.missing => Icons.help_center_rounded,
      };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(alertsProvider);
    final read = ref.watch(readAlertsProvider);
    final h = AppSpacing.screen(context);
    final alerts = async.value ?? const <AppAlert>[];

    return Scaffold(
      appBar: AppTopBar(
        title: 'Notifications',
        actions: [
          if (alerts.any((a) => !read.contains(a.key)))
            TextButton(onPressed: () => ref.read(readAlertsProvider.notifier).markRead(alerts.map((a) => a.key)), child: const Text('Mark all read')),
          IconButton(tooltip: 'Notification settings', icon: const Icon(Icons.tune_rounded), onPressed: () => context.push(Routes.notificationSettings)),
        ],
      ),
      body: AsyncView(
        value: async,
        onRetry: () => ref.invalidate(alertsProvider),
        data: (list) {
          final groups = <(String, List<AppAlert>)>[
            ('Overdue', list.where((a) => a.severity == AlertSeverity.overdue).toList()),
            ('Coming up', list.where((a) => a.severity == AlertSeverity.soon).toList()),
            ('For your information', list.where((a) => a.severity == AlertSeverity.info).toList()),
          ].where((g) => g.$2.isNotEmpty).toList();

          return ListView(
            padding: EdgeInsets.fromLTRB(h, AppSpacing.xs, h, AppSpacing.xxl),
            children: [
              const _PermissionBanner(),
              if (list.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(top: AppSpacing.xxl),
                  child: EmptyStateWidget(
                    icon: Icons.notifications_none_rounded,
                    title: 'You’re all caught up',
                    message: 'Warranty, expiry, lending, document and maintenance alerts will appear here.',
                  ),
                ),
              for (final g in groups) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, AppSpacing.md, 4, AppSpacing.xs),
                  child: Text('${g.$1.toUpperCase()} · ${g.$2.length}', style: context.text.labelSmall?.copyWith(letterSpacing: 0.8)),
                ),
                AppCard(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(children: [
                    for (var i = 0; i < g.$2.length; i++) ...[
                      if (i > 0) const Divider(indent: 68, height: 1),
                      _AlertRow(alert: g.$2[i], unread: !read.contains(g.$2[i].key)),
                    ],
                  ]),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _AlertRow extends ConsumerWidget {
  const _AlertRow({required this.alert, required this.unread});
  final AppAlert alert;
  final bool unread;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final accent = switch (alert.severity) {
      AlertSeverity.overdue => c.errorStrong,
      AlertSeverity.soon => c.warning,
      AlertSeverity.info => c.info,
    };
    return ListTile(
      onTap: () {
        ref.read(readAlertsProvider.notifier).markRead([alert.key]);
        context.push(alert.route);
      },
      leading: IconTile.tinted(NotificationsPage.iconFor(alert.kind), accent, size: 40),
      title: Text(alert.title, style: context.text.titleSmall?.copyWith(fontWeight: unread ? FontWeight.w700 : FontWeight.w500),
          maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(alert.due == null ? alert.subtitle : '${alert.subtitle} · ${Fmt.due(alert.due!)}'),
      trailing: unread
          ? Container(width: 10, height: 10, decoration: BoxDecoration(color: c.primary, shape: BoxShape.circle))
          : Icon(Icons.chevron_right_rounded, color: c.textSecondary),
    );
  }
}

class _PermissionBanner extends ConsumerWidget {
  const _PermissionBanner();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final enabledPref = ref.watch(notificationsEnabledProvider);
    final granted = ref.watch(_permissionProvider).value ?? true;
    if (enabledPref && granted) return const SizedBox.shrink();
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: AppCard(
        color: c.warningContainer,
        child: Row(children: [
          Icon(Icons.notifications_off_rounded, color: c.onWarningContainer),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              enabledPref ? 'Notifications are blocked for this app. Turn them on to get reminders.' : 'Reminder notifications are turned off.',
              style: context.text.bodySmall?.copyWith(color: c.onWarningContainer),
            ),
          ),
          TextButton(
            onPressed: () async {
              if (!enabledPref) await ref.read(notificationsEnabledProvider.notifier).set(true);
              await ref.read(notificationServiceProvider).requestPermission();
              ref.invalidate(_permissionProvider);
            },
            child: const Text('Turn on'),
          ),
        ]),
      ),
    );
  }
}
