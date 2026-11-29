import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_dimens.dart';
import '../../../core/auth/session_controller.dart';
import '../../../core/data/write_context.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/app_buttons.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/app_top_bar.dart';
import '../data/backup_service.dart';
import '../data/file_share.dart';

const _tableLabels = {
  'homes': 'Homes',
  'rooms': 'Rooms',
  'storage_locations': 'Containers',
  'categories': 'Custom categories',
  'tags': 'Tags',
  'items': 'Items',
  'item_images': 'Photos',
  'item_history': 'History entries',
  'reminders': 'Reminders',
  'loans': 'Lending records',
  'shopping_items': 'Shopping list',
  'documents': 'Documents',
  'maintenance_tasks': 'Maintenance tasks',
  'maintenance_logs': 'Service logs',
  'moving_tasks': 'Moving checklist',
  'qr_codes': 'QR labels',
  'favorites': 'Favorites',
  'item_tags': 'Tag links',
};

class BackupPage extends ConsumerStatefulWidget {
  const BackupPage({super.key});

  @override
  ConsumerState<BackupPage> createState() => _BackupPageState();
}

class _BackupPageState extends ConsumerState<BackupPage> {
  bool _creating = false;
  bool _restoring = false;

  Future<void> _create() async {
    setState(() => _creating = true);
    try {
      final ctx = ref.read(writeContextProvider);
      final bytes = await createBackupZip(ctx.db, userId: ctx.userId);
      final d = DateTime.now();
      final name = 'whereismystuff-backup-${d.year}${d.month.toString().padLeft(2, '0')}${d.day.toString().padLeft(2, '0')}.zip';
      await shareTempFile(bytes, name, mimeType: 'application/zip', text: 'WhereIsMyStuff backup');
      if (mounted) AppFeedback.success(context, 'Backup created (${(bytes.length / 1024).ceil()} KB)');
    } catch (e) {
      if (mounted) AppFeedback.error(context, e);
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  Future<void> _restore() async {
    final files = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ['zip']);
    final path = files.isEmpty ? null : files.first.path;
    if (path == null || !mounted) return;
    setState(() => _restoring = true);
    try {
      final contents = parseBackupZip(await File(path).readAsBytes());
      if (!mounted) return;
      final replace = await showAppSheet<bool>(context, title: 'Restore backup', builder: (_) => _RestorePreview(contents: contents));
      if (replace == null || !mounted) return;
      if (replace) {
        final ok = await ConfirmationDialog.show(context,
            title: 'Replace matching records?',
            message: 'Records in the backup will overwrite records with the same ID on this device. Nothing else is deleted.',
            confirmLabel: 'Replace',
            destructive: true);
        if (!ok || !mounted) return;
      }
      final docs = await getApplicationDocumentsDirectory();
      final report = await restoreBackup(ref.read(writeContextProvider), contents, replace: replace, filesDir: p.join(docs.path, 'restored'));
      if (!mounted) return;
      AppFeedback.success(
        context,
        'Restored ${report.inserted} new${report.replaced > 0 ? ', replaced ${report.replaced}' : ''}${report.skipped > 0 ? ', kept ${report.skipped} existing' : ''}.',
      );
    } catch (e) {
      if (mounted) AppFeedback.error(context, e);
    } finally {
      if (mounted) setState(() => _restoring = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final signedIn = ref.watch(sessionProvider.select((s) => s.isSignedIn));
    final h = AppSpacing.screen(context);
    return Scaffold(
      appBar: const AppTopBar(title: 'Backup & restore'),
      body: ListView(
        padding: EdgeInsets.fromLTRB(h, AppSpacing.xs, h, AppSpacing.xl),
        children: [
          AppCard(
            color: signedIn ? c.successContainer : c.infoContainer,
            child: Row(children: [
              Icon(signedIn ? Icons.cloud_done_rounded : Icons.phone_android_rounded, color: signedIn ? c.success : c.info),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  signedIn
                      ? 'Your data is also synced to your private cloud. Backups are an extra offline copy you control.'
                      : 'Guest mode: your data lives only on this phone. Create a backup regularly so you never lose it.',
                  style: context.text.bodySmall?.copyWith(color: signedIn ? c.success : c.info),
                ),
              ),
            ]),
          ),
          const SizedBox(height: AppSpacing.lg),
          _ActionCard(
            icon: Icons.archive_rounded,
            title: 'Create backup',
            body: 'Everything — homes, rooms, items, photos, documents, reminders and more — in one ZIP file you can save anywhere.',
            button: PrimaryButton(label: 'Create & share backup', icon: Icons.ios_share_rounded, isLoading: _creating, onPressed: _restoring ? null : _create),
          ),
          const SizedBox(height: AppSpacing.md),
          _ActionCard(
            icon: Icons.unarchive_rounded,
            title: 'Restore from backup',
            body: 'Choose a WhereIsMyStuff backup ZIP. You’ll see what it contains before anything changes. Existing data is never deleted.',
            button: SecondaryButton(label: 'Choose backup file', icon: Icons.folder_open_rounded, isLoading: _restoring, onPressed: _creating ? null : _restore),
          ),
        ],
      ),
    );
  }
}

class _ActionCard extends StatelessWidget {
  const _ActionCard({required this.icon, required this.title, required this.body, required this.button});
  final IconData icon;
  final String title;
  final String body;
  final Widget button;

  @override
  Widget build(BuildContext context) => AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [IconTile(icon: icon), const SizedBox(width: AppSpacing.md), Text(title, style: context.text.titleMedium)]),
          const SizedBox(height: AppSpacing.sm),
          Text(body, style: context.text.bodyMedium?.copyWith(color: context.colors.textSecondaryStrong)),
          const SizedBox(height: AppSpacing.md),
          button,
        ]),
      );
}

class _RestorePreview extends StatefulWidget {
  const _RestorePreview({required this.contents});
  final BackupContents contents;

  @override
  State<_RestorePreview> createState() => _RestorePreviewState();
}

class _RestorePreviewState extends State<_RestorePreview> {
  bool _replace = false;

  @override
  Widget build(BuildContext context) {
    final counts = widget.contents.counts;
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('Backup from ${Fmt.dateTime(widget.contents.exportedAt)}', style: context.text.bodyMedium),
      const SizedBox(height: AppSpacing.sm),
      AppCard(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.xs),
        child: Column(children: [
          for (final e in counts.entries.where((e) => _tableLabels.containsKey(e.key)))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(children: [
                Expanded(child: Text(_tableLabels[e.key]!, style: context.text.bodyMedium)),
                Text('${e.value}', style: context.text.titleSmall),
              ]),
            ),
          if (counts.isEmpty) const Padding(padding: EdgeInsets.all(8), child: Text('This backup is empty.')),
        ]),
      ),
      const SizedBox(height: AppSpacing.md),
      RadioGroup<bool>(
        groupValue: _replace,
        onChanged: (v) => setState(() => _replace = v ?? false),
        child: const Column(children: [
          RadioListTile<bool>(value: false, title: Text('Merge (recommended)'), subtitle: Text('Add only records that are missing on this device')),
          RadioListTile<bool>(value: true, title: Text('Replace matching'), subtitle: Text('Overwrite records with the same ID; keep everything else')),
        ]),
      ),
      const SizedBox(height: AppSpacing.md),
      PrimaryButton(label: 'Restore', icon: Icons.restore_rounded, onPressed: counts.isEmpty ? null : () => Navigator.pop(context, _replace)),
    ]);
  }
}
