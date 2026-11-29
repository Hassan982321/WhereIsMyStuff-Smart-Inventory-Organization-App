import 'package:drift/drift.dart' show Variable;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_dimens.dart';
import '../../../../core/auth/session_controller.dart';
import '../../../../core/database/database_provider.dart';
import '../../../../core/errors/failure.dart';
import '../../../../core/sync/sync_service.dart';
import '../../../../core/widgets/app_buttons.dart';
import '../../../../core/widgets/app_feedback.dart';
import '../../../../core/widgets/state_widgets.dart';

/// Compares what is on this phone with what is stored in the cloud, so users
/// can see their data is safe, and re-uploads anything missing.
Future<void> showCloudBackupSheet(BuildContext context) => showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const _CloudBackupSheet(),
    );

typedef _Counts = ({Map<String, int> local, Map<String, int> cloud, List<(String, int)> problems, int pending});

final _backupCountsProvider = FutureProvider.autoDispose<_Counts>((ref) async {
  final uid = ref.watch(sessionProvider).userId;
  final db = ref.watch(databaseProvider);
  final cloud = await ref.read(syncProvider.notifier).cloudSummary();
  Future<int> count(String sql) async =>
      (await db.customSelect(sql, variables: [Variable(uid)]).getSingle()).data.values.first as int;
  final local = {
    'homes': await count('SELECT COUNT(*) FROM homes WHERE owner_id = ? AND deleted_at IS NULL'),
    'rooms': await count('SELECT COUNT(*) FROM rooms WHERE deleted_at IS NULL AND home_id IN '
        '(SELECT id FROM homes WHERE owner_id = ?)'),
    'locations': await count('SELECT COUNT(*) FROM storage_locations WHERE deleted_at IS NULL AND home_id IN '
        '(SELECT id FROM homes WHERE owner_id = ?)'),
    'items': await count('SELECT COUNT(*) FROM items WHERE owner_id = ? AND deleted_at IS NULL'),
    'photos': await count('SELECT COUNT(*) FROM item_images WHERE owner_id = ? AND deleted_at IS NULL'),
    'documents': await count('SELECT COUNT(*) FROM documents WHERE owner_id = ? AND deleted_at IS NULL'),
    'reminders': await count('SELECT COUNT(*) FROM reminders WHERE user_id = ? AND deleted_at IS NULL'),
  };
  // Changes still waiting to upload, grouped by their real error.
  final rows = await db
      .customSelect('SELECT last_error AS e, COUNT(*) AS n FROM sync_outbox '
          'WHERE last_error IS NOT NULL GROUP BY last_error ORDER BY n DESC LIMIT 4')
      .get();
  final pending = (await db.customSelect('SELECT COUNT(*) AS n FROM sync_outbox').getSingle()).data['n'] as int;
  return (
    local: local,
    cloud: cloud?.counts ?? const {},
    problems: [for (final r in rows) (r.data['e'] as String, r.data['n'] as int)],
    pending: pending,
  );
});

class _CloudBackupSheet extends ConsumerStatefulWidget {
  const _CloudBackupSheet();

  @override
  ConsumerState<_CloudBackupSheet> createState() => _CloudBackupSheetState();
}

class _CloudBackupSheetState extends ConsumerState<_CloudBackupSheet> {
  bool _busy = false;
  bool _restoring = false;

  Future<void> _discard() async {
    final ok = await ConfirmationDialog.show(
      context,
      title: 'Discard refused changes?',
      message: 'Changes the cloud refused for good (for example, no permission) are removed from this phone and the '
          'cloud version of those records is restored. Changes that are only waiting for the internet are kept.',
      confirmLabel: 'Discard',
      destructive: true,
      icon: Icons.undo_rounded,
    );
    if (!ok || !mounted) return;
    setState(() => _restoring = true);
    try {
      final n = await ref.read(syncProvider.notifier).discardRefused();
      ref.invalidate(_backupCountsProvider);
      if (mounted) AppFeedback.success(context, n == 0 ? 'Nothing to discard' : 'Restored the cloud version of $n change(s)');
    } catch (e) {
      if (mounted) AppFeedback.error(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _restoring = false);
    }
  }

  Future<void> _restore() async {
    setState(() => _restoring = true);
    try {
      final r = await ref.read(syncProvider.notifier).fullResync();
      ref.invalidate(_backupCountsProvider);
      if (mounted) {
        if (r == null) {
          AppFeedback.error(context, ref.read(syncProvider).message ?? 'Couldn’t reach the cloud. Try again when online.');
        } else {
          AppFeedback.success(context, r.pullErrors.isEmpty ? 'Downloaded ${r.pulled} record(s) from the cloud' : r.pullErrors.first);
        }
      }
    } finally {
      if (mounted) setState(() => _restoring = false);
    }
  }

  Future<void> _repair() async {
    setState(() => _busy = true);
    try {
      final n = await ref.read(syncProvider.notifier).repairUploads();
      ref.invalidate(_backupCountsProvider);
      if (mounted) {
        AppFeedback.success(context, n == null || n == 0 ? 'Everything is already in the cloud' : 'Uploading $n missing record(s)');
      }
    } catch (e) {
      if (mounted) AppFeedback.error(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final counts = ref.watch(_backupCountsProvider);
    final h = AppSpacing.screen(context);
    const labels = {
      'homes': 'Homes',
      'rooms': 'Rooms',
      'locations': 'Containers',
      'items': 'Items',
      'photos': 'Photos',
      'documents': 'Documents',
      'reminders': 'Reminders',
    };
    return Padding(
      padding: EdgeInsets.fromLTRB(h, 0, h, AppSpacing.lg + MediaQuery.viewPaddingOf(context).bottom),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Cloud backup', style: context.text.titleLarge),
        const SizedBox(height: 4),
        Text('Your data is stored in your account, so it comes back on a new phone or after reinstalling.',
            style: context.text.bodySmall),
        const SizedBox(height: AppSpacing.md),
        counts.when(
          loading: () => const Padding(padding: EdgeInsets.all(AppSpacing.lg), child: LoadingWidget(message: 'Checking the cloud…')),
          error: (e, _) => ErrorStateWidget(
            title: 'Couldn’t reach the cloud',
            message: friendlyError(e),
            onRetry: () => ref.invalidate(_backupCountsProvider),
          ),
          data: (d) {
            final missing = labels.keys.any((k) => (d.local[k] ?? 0) > (d.cloud[k] ?? 0));
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Table(
                columnWidths: const {0: FlexColumnWidth(2), 1: FlexColumnWidth(), 2: FlexColumnWidth()},
                children: [
                  TableRow(children: [
                    const SizedBox(),
                    Text('This phone', style: context.text.labelMedium, textAlign: TextAlign.end),
                    Text('Cloud', style: context.text.labelMedium, textAlign: TextAlign.end),
                  ]),
                  for (final e in labels.entries)
                    TableRow(children: [
                      Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Text(e.value)),
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Text('${d.local[e.key] ?? 0}', textAlign: TextAlign.end),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Text('${d.cloud[e.key] ?? 0}', textAlign: TextAlign.end),
                      ),
                    ]),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                missing
                    ? 'Some records on this phone are not in the cloud yet. Upload them now to keep them safe.'
                    : 'Everything on this phone is backed up. The cloud can hold more than this phone, for example items from shared homes or other devices.',
                style: context.text.bodySmall?.copyWith(color: missing ? context.colors.errorStrong : null),
              ),
              if (d.pending > 0) ...[
                const SizedBox(height: AppSpacing.md),
                Text('${d.pending} change(s) waiting to upload', style: context.text.titleSmall),
                for (final (msg, n) in d.problems)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text('• $msg${n > 1 ? '  (×$n)' : ''}', style: context.text.bodySmall),
                  ),
                if (d.problems.any((p) => !p.$1.startsWith('Waiting')))
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: _busy || _restoring ? null : _discard,
                      icon: const Icon(Icons.undo_rounded, size: 18),
                      label: const Text('Discard changes the cloud refused'),
                    ),
                  ),
              ],
            ]);
          },
        ),
        const SizedBox(height: AppSpacing.lg),
        PrimaryButton(label: 'Upload missing data', icon: Icons.cloud_upload_rounded, isLoading: _busy, onPressed: _repair),
        const SizedBox(height: AppSpacing.sm),
        SecondaryButton(
          label: 'Download everything again',
          icon: Icons.cloud_download_rounded,
          isLoading: _restoring,
          onPressed: _busy ? null : _restore,
        ),
      ]),
    );
  }
}
