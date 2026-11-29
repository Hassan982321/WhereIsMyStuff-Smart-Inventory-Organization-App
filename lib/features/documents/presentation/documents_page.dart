import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/routes.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_dimens.dart';
import '../../../core/database/app_database.dart';
import '../../../core/services/app_settings.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_top_bar.dart';
import '../../../core/widgets/state_widgets.dart';
import '../../organizer/presentation/widgets/organizer_widgets.dart';
import '../data/document_repository.dart';
import 'vault_gate.dart';

IconData docIcon(String type) => switch (type) {
      'passport' => Icons.travel_explore_rounded,
      'id_card' => Icons.badge_rounded,
      'certificate' => Icons.workspace_premium_rounded,
      'receipt' => Icons.receipt_long_rounded,
      'warranty' => Icons.verified_user_rounded,
      'insurance' => Icons.health_and_safety_rounded,
      _ => Icons.description_rounded,
    };

class DocumentsPage extends ConsumerWidget {
  const DocumentsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unlocked = ref.watch(vaultUnlockedProvider);
    final h = AppSpacing.screen(context);
    return Scaffold(
      appBar: const AppTopBar(title: 'Documents vault', subtitle: 'Private · stored on your device and your cloud'),
      floatingActionButton: unlocked || !ref.watch(vaultLockEnabledProvider)
          ? FloatingActionButton.extended(
              onPressed: () => context.push(Routes.documentEdit),
              icon: const Icon(Icons.note_add_rounded),
              label: const Text('Add document'),
            )
          : null,
      body: VaultGate(
        child: AsyncView(
          value: ref.watch(documentsProvider),
          data: (docs) {
            if (docs.isEmpty) {
              return EmptyStateWidget(
                illustration: 'assets/illustrations/empty_documents.svg',
                title: 'Keep important documents safe',
                message: 'Save photos or PDFs of passports, certificates, receipts and warranties, and get reminded before they expire.',
                actionLabel: 'Add document',
                onAction: () => context.push(Routes.documentEdit),
              );
            }
            final byType = groupBy(docs, (VaultDocument d) => d.docType);
            final expiring = docs.where((d) => d.expiresOn != null && d.expiresOn!.difference(DateTime.now()).inDays <= 60).length;
            return ListView(
              padding: EdgeInsets.fromLTRB(h, AppSpacing.xs, h, 120),
              children: [
                if (expiring > 0)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.md),
                    child: AppCard(
                      color: context.colors.warningContainer,
                      child: Row(children: [
                        Icon(Icons.event_busy_rounded, color: context.colors.onWarningContainer),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: Text('$expiring document${expiring == 1 ? '' : 's'} expire within 60 days.',
                              style: context.text.bodyMedium?.copyWith(color: context.colors.onWarningContainer)),
                        ),
                      ]),
                    ),
                  ),
                for (final type in DocTypes.all)
                  if (byType[type] != null) ...[
                    SectionHeader(title: DocTypes.label(type), subtitle: '${byType[type]!.length}'),
                    for (final d in byType[type]!) Padding(padding: const EdgeInsets.only(bottom: AppSpacing.sm), child: _DocTile(doc: d)),
                    const SizedBox(height: AppSpacing.sm),
                  ],
              ],
            );
          },
        ),
      ),
    );
  }
}

class _DocTile extends StatelessWidget {
  const _DocTile({required this.doc});
  final VaultDocument doc;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final hasFile = doc.localPath != null || doc.storagePath != null;
    return AppCard(
      onTap: () => context.push(Routes.document(doc.id)),
      child: Row(children: [
        IconTile(icon: docIcon(doc.docType)),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(doc.title, style: context.text.titleSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
            const SizedBox(height: 4),
            Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
              if (doc.numberHint != null) Text('•••• ${doc.numberHint}', style: context.text.bodySmall),
              if (doc.expiresOn != null) DuePill(due: doc.expiresOn!, soonDays: 60, prefix: 'Expires'),
              if (hasFile) Icon(doc.mimeType == 'application/pdf' ? Icons.picture_as_pdf_rounded : Icons.image_rounded, size: 16, color: c.textSecondary),
            ]),
          ]),
        ),
        Icon(Icons.chevron_right_rounded, color: c.textSecondary),
      ]),
    );
  }
}
