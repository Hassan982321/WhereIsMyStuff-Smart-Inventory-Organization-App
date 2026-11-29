import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_dimens.dart';
import '../../../../core/sync/sync_service.dart';
import '../../../../core/widgets/app_card.dart';

/// Shown on Home for signed-in users while data is being restored from the
/// cloud (new phone / reinstall), or when sync needs attention.
class CloudSyncBanner extends ConsumerWidget {
  const CloudSyncBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sync = ref.watch(syncProvider);
    final c = context.colors;
    final restoring = sync.restoring;

    final (IconData icon, Color accent, Color bg, String title, String body, bool busy) = switch (sync.phase) {
      SyncPhase.idle || SyncPhase.syncing when restoring => (
          Icons.cloud_download_rounded,
          c.info,
          c.infoContainer,
          'Restoring your data from the cloud…',
          'Your homes, items, photos and reminders are being downloaded. This can take a minute.',
          true,
        ),
      SyncPhase.offline when restoring => (
          Icons.cloud_off_rounded,
          c.warning,
          c.warningContainer,
          'Connect to restore your data',
          sync.message ?? 'You are offline. Your saved data will download as soon as you are online.',
          false,
        ),
      SyncPhase.error => (
          Icons.sync_problem_rounded,
          c.error,
          c.errorContainer,
          restoring ? 'Couldn’t restore your data yet' : 'Sync needs attention',
          sync.message ?? 'Some changes could not be synced. They are safe on this phone and will be retried.',
          false,
        ),
      _ => (Icons.check, c.success, c.successContainer, '', '', false),
    };
    if (title.isEmpty) return const SizedBox.shrink();

    return AppCard(
      color: bg,
      borderColor: Colors.transparent,
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, color: accent),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: context.text.titleSmall?.copyWith(color: c.textPrimary)),
            const SizedBox(height: 2),
            Text(body, style: context.text.bodySmall?.copyWith(color: c.textPrimary)),
            if (busy) ...[
              const SizedBox(height: AppSpacing.sm),
              const ClipRRect(borderRadius: AppRadius.mdAll, child: LinearProgressIndicator(minHeight: 4)),
            ],
          ]),
        ),
        if (!busy)
          TextButton(
            onPressed: () => ref.read(syncProvider.notifier).syncNow(manual: true),
            child: const Text('Retry'),
          ),
      ]),
    );
  }
}
