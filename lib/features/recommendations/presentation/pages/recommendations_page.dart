import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router/routes.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_dimens.dart';
import '../../../../core/widgets/app_buttons.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_feedback.dart';
import '../../../../core/widgets/app_top_bar.dart';
import '../../../../core/widgets/location_path_text.dart';
import '../../../../core/widgets/state_widgets.dart';
import '../../../items/data/catalog_provider.dart';
import '../../../items/data/item_repository.dart';
import '../../../items/presentation/widgets/item_widgets.dart';
import '../../domain/recommendation_engine.dart';

/// Tips dismissed during this app session.
final _dismissedProvider = NotifierProvider<_Dismissed, Set<String>>(_Dismissed.new);

class _Dismissed extends Notifier<Set<String>> {
  @override
  Set<String> build() => {};
  void add(String id) => state = {...state, id};
}

class RecommendationsPage extends ConsumerWidget {
  const RecommendationsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(catalogProvider);
    final dismissed = ref.watch(_dismissedProvider);
    final h = AppSpacing.screen(context);
    return Scaffold(
      appBar: const AppTopBar(title: 'Smart tips', subtitle: 'Based on your own inventory'),
      body: AsyncView(
        value: async,
        data: (catalog) {
          final recs = RecommendationEngine.build(catalog).where((r) => !dismissed.contains(r.id)).toList();
          if (recs.isEmpty) {
            return EmptyStateWidget(
              icon: Icons.verified_rounded,
              title: catalog.active.isEmpty ? 'Nothing to suggest yet' : 'Everything looks organized',
              message: catalog.active.isEmpty
                  ? 'Add items and rooms — tips appear as your inventory grows.'
                  : 'No suggestions right now. Tips update automatically as you add and move things.',
            );
          }
          return ListView.separated(
            padding: EdgeInsets.fromLTRB(h, AppSpacing.xs, h, AppSpacing.xxl),
            itemCount: recs.length,
            separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.md),
            itemBuilder: (_, i) => _RecCard(rec: recs[i]),
          );
        },
      ),
    );
  }
}

class _RecCard extends ConsumerWidget {
  const _RecCard({required this.rec});
  final Recommendation rec;

  (IconData, Color) _style(BuildContext context) {
    final c = context.colors;
    return switch (rec.kind) {
      RecommendationKind.consolidate => (Icons.merge_type_rounded, c.primary),
      RecommendationKind.easierAccess => (Icons.bolt_rounded, c.warning),
      RecommendationKind.assignLocation => (Icons.add_location_alt_rounded, c.info),
      RecommendationKind.overCapacity => (Icons.warning_amber_rounded, c.error),
      RecommendationKind.missingReceipt => (Icons.receipt_long_rounded, c.success),
    };
  }

  Future<void> _apply(BuildContext context, WidgetRef ref) async {
    final ok = await ConfirmationDialog.show(
      context,
      title: 'Move ${rec.items.length} ${rec.items.length == 1 ? 'item' : 'items'}?',
      message: 'They will be moved to ${rec.targetPath.join(' → ')}. Each move is recorded in item history.',
      confirmLabel: 'Move',
      icon: Icons.drive_file_move_rounded,
    );
    if (!ok || !context.mounted) return;
    final done = await runGuarded(context, () => ref.read(itemRepositoryProvider).move(rec.items.map((v) => v.id), rec.target!),
        success: 'Moved ${rec.items.length} ${rec.items.length == 1 ? 'item' : 'items'}');
    if (done) ref.read(_dismissedProvider.notifier).add(rec.id);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (icon, accent) = _style(context);
    final shown = rec.items.take(3).toList();
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          IconTile.tinted(icon, accent),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(rec.title, style: context.text.titleMedium),
              const SizedBox(height: 4),
              Text(rec.reason, style: context.text.bodySmall),
            ]),
          ),
        ]),
        if (shown.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.sm),
          for (final v in shown)
            ItemListTile(view: v, onTap: () => context.push(Routes.item(v.id)), trailing: const SizedBox.shrink()),
          if (rec.items.length > shown.length)
            Padding(padding: const EdgeInsets.only(left: 8), child: Text('+ ${rec.items.length - shown.length} more', style: context.text.bodySmall)),
        ],
        if (rec.canApplyMove) ...[
          const SizedBox(height: AppSpacing.sm),
          Row(children: [
            Icon(Icons.subdirectory_arrow_right_rounded, size: 18, color: context.colors.textSecondary),
            const SizedBox(width: 4),
            Expanded(child: LocationPathText(segments: rec.targetPath, showIcon: false)),
          ]),
        ],
        const SizedBox(height: AppSpacing.md),
        Row(children: [
          TextButton(onPressed: () => ref.read(_dismissedProvider.notifier).add(rec.id), child: const Text('Dismiss')),
          const Spacer(),
          if (rec.canApplyMove)
            PrimaryButton(label: 'Apply', icon: Icons.check_rounded, expanded: false, compact: true, onPressed: () => _apply(context, ref))
          else if (rec.spotId != null)
            TonalButton(label: 'Open container', expanded: false, compact: true, onPressed: () => context.push(Routes.spotDetail(rec.spotId!)))
          else if (rec.items.isNotEmpty)
            TonalButton(label: 'Open item', expanded: false, compact: true, onPressed: () => context.push(Routes.item(rec.items.first.id))),
        ]),
      ]),
    );
  }
}
