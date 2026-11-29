import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_dimens.dart';
import '../../../../core/services/app_settings.dart';
import '../../../../core/services/notification_service.dart';
import '../../../../core/widgets/app_buttons.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_feedback.dart';
import '../../../../core/widgets/app_top_bar.dart';

final _permissionProvider = FutureProvider.autoDispose<bool>((ref) => ref.read(notificationServiceProvider).areEnabled());

class NotificationSettingsPage extends ConsumerWidget {
  const NotificationSettingsPage({super.key});

  Future<void> _toggle(BuildContext context, WidgetRef ref, bool on) async {
    if (on) {
      final granted = await ref.read(notificationServiceProvider).requestPermission();
      ref.invalidate(_permissionProvider);
      if (!granted && context.mounted) {
        AppFeedback.info(context, 'Notifications are blocked. Allow them in your phone’s settings to receive reminders.');
      }
    }
    await ref.read(notificationsEnabledProvider.notifier).set(on);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final enabled = ref.watch(notificationsEnabledProvider);
    final lead = ref.watch(defaultLeadDaysProvider);
    final permission = ref.watch(_permissionProvider);
    return PageScaffold(
      title: 'Notifications',
      body: ListView(
        padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
        children: [
          const SizedBox(height: AppSpacing.sm),
          AppCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: SwitchListTile(
              value: enabled,
              onChanged: (v) => _toggle(context, ref, v),
              secondary: IconTile.tinted(Icons.notifications_active_rounded, c.primary, size: 36),
              title: Text('Reminders & alerts', style: context.text.titleSmall),
              subtitle: const Text('Warranty, expiry, lending, documents, maintenance and your own reminders'),
            ),
          ),
          if (permission.value == false) ...[
            const SizedBox(height: AppSpacing.md),
            AppCard(
              color: c.warningContainer,
              child: Row(children: [
                Icon(Icons.notifications_off_rounded, color: c.onWarningContainer),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text('Notifications are turned off for this app in your phone’s settings.',
                      style: context.text.bodySmall?.copyWith(color: c.onWarningContainer)),
                ),
                const TextButton(onPressed: openAppSettings, child: Text('Open settings')),
              ]),
            ),
          ],
          const SectionHeader(
            title: 'Notify me before',
            subtitle: 'For warranties and expiry dates saved on items',
            padding: EdgeInsets.only(top: AppSpacing.lg, bottom: AppSpacing.sm),
          ),
          Wrap(spacing: AppSpacing.xs, runSpacing: AppSpacing.xs, children: [
            for (final d in const [0, 7, 14, 30, 60])
              ChoiceChip(
                label: Text(d == 0 ? 'On the day' : '$d days'),
                selected: lead == d,
                labelStyle: context.text.labelMedium?.copyWith(color: lead == d ? c.onPrimary : c.textPrimary),
                onSelected: enabled ? (_) => ref.read(defaultLeadDaysProvider.notifier).set(d) : null,
              ),
          ]),
          const SizedBox(height: AppSpacing.xl),
          SecondaryButton(
            label: 'Send a test notification',
            icon: Icons.send_rounded,
            onPressed: !enabled
                ? null
                : () => runGuarded(context, () async {
                      await ref.read(notificationServiceProvider).requestPermission();
                      await ref.read(notificationServiceProvider).showNow(
                            id: 4242,
                            title: 'WhereIsMyStuff',
                            body: 'Notifications are working. You’ll be reminded right on time.',
                          );
                    }, success: 'Test notification sent'),
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            'Reminders are scheduled on this device — no internet connection is needed. '
            'They are recalculated automatically whenever your data changes.',
            style: context.text.bodySmall,
          ),
        ],
      ),
    );
  }
}
