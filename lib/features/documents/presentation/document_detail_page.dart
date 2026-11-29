import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:printing/printing.dart';

import '../../../app/router/routes.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_dimens.dart';
import '../../../core/database/app_database.dart';
import '../../../core/services/remote_files.dart';
import '../../../core/sync/sync_tables.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/app_buttons.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/app_top_bar.dart';
import '../../../core/widgets/state_widgets.dart';
import '../../data_transfer/data/file_share.dart';
import '../../items/data/catalog_provider.dart';
import '../../items/presentation/widgets/item_widgets.dart';
import '../../organizer/presentation/widgets/organizer_widgets.dart';
import '../../reminders/data/reminder_repository.dart';
import '../data/document_repository.dart';
import 'documents_page.dart';
import 'vault_gate.dart';

class DocumentDetailPage extends ConsumerWidget {
  const DocumentDetailPage({super.key, required this.documentId});
  final String documentId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(documentProvider(documentId));
    final doc = async.value;
    return Scaffold(
      appBar: AppTopBar(
        title: doc?.title ?? 'Document',
        actions: [
          if (doc != null)
            IconButton(tooltip: 'Edit', icon: const Icon(Icons.edit_rounded), onPressed: () => context.push('${Routes.documentEdit}?id=${doc.id}')),
          if (doc != null)
            IconButton(
              tooltip: 'Delete',
              icon: const Icon(Icons.delete_outline_rounded),
              onPressed: () async {
                final ok = await ConfirmationDialog.show(context,
                    title: 'Delete document?', message: '“${doc.title}” and its file will be removed from your vault on all devices.', confirmLabel: 'Delete', destructive: true);
                if (!ok || !context.mounted) return;
                final done = await runGuarded(context, () => ref.read(documentRepositoryProvider).delete(doc.id), success: 'Document deleted');
                if (done && context.mounted) context.pop();
              },
            ),
        ],
      ),
      body: VaultGate(
        child: AsyncView(
          value: async,
          data: (d) => d == null
              ? const EmptyStateWidget(icon: Icons.search_off_rounded, title: 'Document not found', message: 'It may have been deleted.')
              : _Body(doc: d),
        ),
      ),
    );
  }
}

class _Body extends ConsumerStatefulWidget {
  const _Body({required this.doc});
  final VaultDocument doc;

  @override
  ConsumerState<_Body> createState() => _BodyState();
}

class _BodyState extends ConsumerState<_Body> {
  bool _busy = false;

  bool get _isPdf => widget.doc.mimeType == 'application/pdf';
  bool get _hasFile => widget.doc.localPath != null || widget.doc.storagePath != null;

  /// Local file bytes, or downloaded from private storage via a signed URL.
  Future<List<int>?> _bytes() async {
    final d = widget.doc;
    if (d.localPath != null && File(d.localPath!).existsSync()) return File(d.localPath!).readAsBytes();
    if (d.storagePath == null) return null;
    final url = await ref.read(remoteFilesProvider).signedUrl(StorageBuckets.documents, d.storagePath!);
    if (url == null) return null;
    final client = HttpClient();
    try {
      final req = await client.getUrl(Uri.parse(url));
      final res = await req.close();
      if (res.statusCode != 200) return null;
      final builder = BytesBuilder(copy: false);
      await for (final chunk in res) {
        builder.add(chunk);
      }
      return builder.takeBytes();
    } finally {
      client.close();
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
    } catch (e) {
      if (mounted) AppFeedback.error(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openPdf() => _run(() async {
        final b = await _bytes();
        if (b == null) throw Exception('missing');
        await Printing.layoutPdf(onLayout: (_) async => Uint8List.fromList(b), name: widget.doc.title);
      });

  Future<void> _share() => _run(() async {
        final d = widget.doc;
        if (d.localPath != null && File(d.localPath!).existsSync()) {
          await shareExistingFile(d.localPath!, mimeType: d.mimeType);
          return;
        }
        final b = await _bytes();
        if (b == null) throw Exception('missing');
        await shareTempFile(b, '${d.title}${_isPdf ? '.pdf' : '.jpg'}', mimeType: d.mimeType);
      });

  Future<void> _renewalReminder() async {
    final d = widget.doc;
    if (d.expiresOn == null) return;
    final exp = d.expiresOn!.toLocal();
    await runGuarded(context, () async {
      await ref.read(reminderRepositoryProvider).save(
            type: ReminderTypes.document,
            title: 'Renew ${d.title}',
            itemId: d.itemId,
            remindAt: DateTime(exp.year, exp.month, exp.day, 9),
            leadDays: 30,
            notes: 'Expires ${Fmt.date(d.expiresOn)}',
          );
    }, success: 'You’ll be reminded 30 days before it expires');
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.doc;
    final c = context.colors;
    final item = d.itemId == null ? null : ref.watch(itemViewProvider(d.itemId!));
    return ListView(
      padding: EdgeInsets.fromLTRB(AppSpacing.screen(context), AppSpacing.xs, AppSpacing.screen(context), AppSpacing.xxl),
      children: [
        if (_hasFile)
          GestureDetector(
            onTap: _isPdf ? _openPdf : () => _viewImage(context),
            child: ClipRRect(
              borderRadius: AppRadius.lgAll,
              child: AspectRatio(
                aspectRatio: 4 / 3,
                child: _isPdf
                    ? Container(
                        color: c.surfaceMuted,
                        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                          Icon(Icons.picture_as_pdf_rounded, size: 72, color: c.errorStrong),
                          const SizedBox(height: AppSpacing.xs),
                          Text('Tap to open PDF', style: context.text.labelMedium),
                        ]),
                      )
                    : StoredImage(
                        localPath: d.localPath,
                        storagePath: d.storagePath,
                        bucket: StorageBuckets.documents,
                        placeholder: Container(color: c.surfaceMuted, child: Icon(docIcon(d.docType), size: 64, color: c.textSecondary)),
                      ),
              ),
            ),
          )
        else
          AppCard(
            color: c.surfaceMuted,
            child: Row(children: [
              Icon(Icons.attach_file_rounded, color: c.textSecondary),
              const SizedBox(width: AppSpacing.sm),
              Expanded(child: Text('No file attached. Edit the document to add a photo or PDF.', style: context.text.bodySmall)),
            ]),
          ),
        const SizedBox(height: AppSpacing.md),
        if (_busy) const LinearProgressIndicator(),
        Row(children: [
          if (_hasFile) Expanded(child: TonalButton(label: 'Share', icon: Icons.ios_share_rounded, compact: true, onPressed: _busy ? null : _share)),
          if (_hasFile && _isPdf) ...[
            const SizedBox(width: AppSpacing.sm),
            Expanded(child: TonalButton(label: 'Open / print', icon: Icons.print_rounded, compact: true, onPressed: _busy ? null : _openPdf)),
          ],
        ]),
        const SizedBox(height: AppSpacing.md),
        AppCard(
          child: Column(children: [
            InfoRow(icon: docIcon(d.docType), label: 'Type', value: DocTypes.label(d.docType)),
            if (d.numberHint != null) InfoRow(icon: Icons.pin_rounded, label: 'Number', value: '•••• ${d.numberHint}'),
            if (d.issuedOn != null) InfoRow(icon: Icons.event_available_rounded, label: 'Issued', value: Fmt.date(d.issuedOn)),
            if (d.expiresOn != null)
              InfoRow(
                icon: Icons.event_busy_rounded,
                label: 'Expires',
                value: Fmt.date(d.expiresOn),
                trailing: DuePill(due: d.expiresOn!, soonDays: 60),
              ),
            if (d.notes != null) InfoRow(icon: Icons.notes_rounded, label: 'Notes', value: d.notes!),
            InfoRow(icon: Icons.update_rounded, label: 'Last updated', value: Fmt.dateTime(d.updatedAt)),
          ]),
        ),
        if (item != null) ...[
          const SizedBox(height: AppSpacing.md),
          const SectionHeader(title: 'Related item'),
          AppCard(padding: const EdgeInsets.all(4), child: ItemListTile(view: item, onTap: () => context.push(Routes.item(item.id)))),
        ],
        if (d.expiresOn != null) ...[
          const SizedBox(height: AppSpacing.lg),
          SecondaryButton(label: 'Set renewal reminder', icon: Icons.notification_add_rounded, onPressed: _renewalReminder),
        ],
      ],
    );
  }

  void _viewImage(BuildContext context) {
    final d = widget.doc;
    Navigator.of(context).push(MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white, title: Text(d.title)),
        body: InteractiveViewer(
          maxScale: 5,
          child: Center(
            child: StoredImage(
              localPath: d.localPath,
              storagePath: d.storagePath,
              bucket: StorageBuckets.documents,
              fit: BoxFit.contain,
              placeholder: const SizedBox.shrink(),
            ),
          ),
        ),
      ),
    ));
  }
}
