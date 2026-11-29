import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/config/env.dart';
import '../../../../app/router/routes.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_dimens.dart';
import '../../../../core/auth/session_controller.dart';
import '../../../../core/sync/sync_service.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/app_buttons.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../items/data/catalog_provider.dart';
import '../../data/profile_repository.dart';
import 'cloud_backup_sheet.dart';
import 'user_avatar.dart';

/// Gradient identity card at the top of the profile tab.
class ProfileHeaderCard extends ConsumerWidget {
  const ProfileHeaderCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final session = ref.watch(sessionProvider);
    final profile = ref.watch(myProfileProvider).value;
    final catalog = ref.watch(catalogValueProvider);
    final name = session.isGuest ? 'Guest' : (profile?.displayName.isNotEmpty ?? false ? profile!.displayName : session.actorName);
    final subtitle = session.isGuest ? 'Guest — data stays on this device' : (session.email ?? '');
    final onBrand = context.isDark ? c.onPrimary : Colors.white;

    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        borderRadius: AppRadius.xlAll,
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [c.primary, c.primaryDark]),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: onBrand.withValues(alpha: 0.5), width: 2)),
              child: const UserAvatar(radius: 30),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(name, style: context.text.titleLarge?.copyWith(color: onBrand), maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 2),
                Text(subtitle,
                    style: context.text.bodySmall?.copyWith(color: onBrand.withValues(alpha: 0.82)),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
              ]),
            ),
            StatusPill(label: 'Free', background: onBrand.withValues(alpha: 0.16), color: onBrand),
          ]),
          const SizedBox(height: AppSpacing.lg),
          Row(children: [
            _Stat(value: '${catalog.active.length}', label: 'Items', color: onBrand),
            _Stat(value: '${catalog.locations.rooms.length}', label: 'Rooms', color: onBrand),
            _Stat(value: '${catalog.favorites.length}', label: 'Favorites', color: onBrand),
          ]),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label, required this.color});
  final String value;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(value, style: context.text.titleLarge?.copyWith(color: color)),
          Text(label, style: context.text.labelSmall?.copyWith(color: color.withValues(alpha: 0.8))),
        ]),
      );
}

/// Sync status for signed-in users, or the "create account" prompt for guests.
class SyncStatusCard extends ConsumerWidget {
  const SyncStatusCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final session = ref.watch(sessionProvider);
    if (session.isGuest) {
      if (!Env.isSupabaseConfigured) {
        return AppCard(
          child: Row(children: [
            IconTile.tinted(Icons.phone_android_rounded, c.info),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Text('Everything is stored privately on this device. Use Backup & restore to keep a copy.',
                  style: context.text.bodySmall),
            ),
          ]),
        );
      }
      return AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            IconTile.tinted(Icons.cloud_upload_rounded, c.primary),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Back up & share', style: context.text.titleSmall),
                Text('Create a free account to sync across devices and share with family.', style: context.text.bodySmall),
              ]),
            ),
          ]),
          const SizedBox(height: AppSpacing.md),
          PrimaryButton(
            label: 'Create account',
            compact: true,
            // Keep guest mode until the account exists; Back returns here.
            onPressed: () => context.push(Routes.signup),
          ),
        ]),
      );
    }

    final sync = ref.watch(syncProvider);
    final pending = ref.watch(pendingChangesProvider).value ?? 0;
    final (IconData icon, Color color, String title) = switch (sync.phase) {
      SyncPhase.syncing => (Icons.sync_rounded, c.info, 'Syncing…'),
      SyncPhase.offline => (Icons.cloud_off_rounded, c.warning, 'Offline'),
      SyncPhase.error => (Icons.sync_problem_rounded, c.error, 'Sync needs attention'),
      SyncPhase.disabled => (Icons.cloud_off_rounded, c.textSecondary, 'Sync unavailable'),
      SyncPhase.idle => pending > 0
          ? (Icons.cloud_queue_rounded, c.warning, 'Changes waiting')
          : (Icons.cloud_done_rounded, c.success, 'All changes synced'),
    };
    final detail = [
      if (sync.lastSyncAt != null) 'Last synced ${Fmt.relative(sync.lastSyncAt)}',
      if (pending > 0) '${Fmt.plural(pending, 'change')} to upload',
      if (sync.message != null) sync.message!,
    ].join(' · ');

    return AppCard(
      onTap: () => showCloudBackupSheet(context),
      semanticLabel: 'Cloud backup details',
      child: Row(children: [
        IconTile.tinted(icon, color),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: context.text.titleSmall),
            if (detail.isNotEmpty) Text(detail, style: context.text.bodySmall, maxLines: 2, overflow: TextOverflow.ellipsis),
          ]),
        ),
        const SizedBox(width: AppSpacing.xs),
        TonalButton(
          label: 'Sync now',
          compact: true,
          expanded: false,
          isLoading: sync.phase == SyncPhase.syncing,
          onPressed: sync.phase == SyncPhase.disabled ? null : () => ref.read(syncProvider.notifier).syncNow(manual: true),
        ),
      ]),
    );
  }
}
