import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/routes.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_dimens.dart';
import '../../../core/database/app_database.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/app_icons.dart';
import '../../../core/widgets/app_top_bar.dart';
import '../../../core/widgets/state_widgets.dart';
import '../../items/data/catalog_provider.dart';
import '../../items/presentation/widgets/item_picker.dart';
import '../data/shopping_repository.dart';
import 'shopping_sheets.dart';

class ShoppingPage extends ConsumerWidget {
  const ShoppingPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final h = AppSpacing.screen(context);
    final repo = ref.read(shoppingRepositoryProvider);
    return Scaffold(
      appBar: AppTopBar(title: 'Shopping & replacements', actions: [
        IconButton(
          tooltip: 'Add from an item',
          icon: const Icon(Icons.playlist_add_rounded),
          onPressed: () async {
            final id = await pickItem(context, title: 'Which item needs replacing?');
            if (id == null || !context.mounted) return;
            final v = ref.read(catalogValueProvider).byId[id];
            if (v == null) return;
            await runGuarded(
              context,
              () => repo.save(title: v.name, reason: 'replacement', itemId: v.id, categoryId: v.item.categoryId),
              success: '${v.name} added to the list',
            );
          },
        ),
      ]),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showShoppingEditor(context),
        icon: const Icon(Icons.add_shopping_cart_rounded),
        label: const Text('Add to list'),
      ),
      body: AsyncView(
        value: ref.watch(shoppingItemsProvider),
        data: (all) {
          final toBuy = all.where((s) => s.purchasedAt == null).toList();
          final bought = all.where((s) => s.purchasedAt != null).toList()..sort((a, b) => b.purchasedAt!.compareTo(a.purchasedAt!));
          if (all.isEmpty) {
            return EmptyStateWidget(
              illustration: 'assets/illustrations/empty_box.svg',
              title: 'Your list is empty',
              message: 'Add things to buy, or mark missing and damaged belongings for replacement.',
              actionLabel: 'Add to list',
              onAction: () => showShoppingEditor(context),
            );
          }
          return ListView(
            padding: EdgeInsets.fromLTRB(h, AppSpacing.xs, h, 120),
            children: [
              SectionHeader(title: 'To buy', subtitle: Fmt.plural(toBuy.length, 'item')),
              if (toBuy.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
                  child: Text('All done — nothing left to buy 🎉', style: context.text.bodyMedium, textAlign: TextAlign.center),
                ),
              for (final s in toBuy) _ShoppingTile(entry: s),
              if (bought.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.lg),
                SectionHeader(
                  title: 'Purchased',
                  actionLabel: 'Clear',
                  onAction: () async {
                    final ok = await ConfirmationDialog.show(context,
                        title: 'Clear purchased?', message: 'Remove ${Fmt.plural(bought.length, 'purchased entry', 'purchased entries')} from the list. Inventory items are not affected.', confirmLabel: 'Clear');
                    if (ok && context.mounted) await runGuarded(context, repo.clearPurchased, success: 'Purchased entries cleared');
                  },
                ),
                for (final s in bought) _ShoppingTile(entry: s),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _ShoppingTile extends ConsumerWidget {
  const _ShoppingTile({required this.entry});
  final ShoppingItem entry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final s = entry;
    final done = s.purchasedAt != null;
    final category = ref.watch(catalogValueProvider).categoryById(s.categoryId);
    final linked = s.linkedItemId ?? s.itemId;
    final repo = ref.read(shoppingRepositoryProvider);
    final reasonPill = switch (s.reason) {
      'missing' => StatusPill.error(context, 'Missing'),
      'damaged' => StatusPill.warning(context, 'Damaged'),
      'replacement' => StatusPill.info(context, 'Replacement'),
      _ => null,
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: AppCard(
        onTap: () => showShoppingEditor(context, existing: s),
        padding: const EdgeInsets.fromLTRB(4, 6, 4, 6),
        child: Row(children: [
          Checkbox(
            value: done,
            onChanged: (_) async {
              if (done) {
                await runGuarded(context, () => repo.undoPurchased(s.id));
              } else {
                await showPurchaseSheet(context, s);
              }
            },
          ),
          IconTile.tinted(AppIcons.of(category?.icon ?? 'category'), Color(category?.color ?? 0xFF778078), size: 40),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(
                s.quantity > 1 ? '${s.title}  ×${s.quantity}' : s.title,
                style: context.text.titleSmall?.copyWith(decoration: done ? TextDecoration.lineThrough : null, color: done ? c.textSecondaryStrong : null),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 4),
              Wrap(spacing: 6, runSpacing: 4, children: [
                ?reasonPill,
                if (done) StatusPill.success(context, 'Bought ${Fmt.relative(s.purchasedAt)}', icon: Icons.check_rounded),
                if (s.notes != null) Text(s.notes!, style: context.text.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
              ]),
            ]),
          ),
          if (linked != null)
            IconButton(tooltip: 'Open item', icon: const Icon(Icons.open_in_new_rounded, size: 20), onPressed: () => context.push(Routes.item(linked))),
          IconButton(
            tooltip: 'Delete',
            icon: Icon(Icons.delete_outline_rounded, color: c.textSecondary, size: 20),
            onPressed: () async {
              final ok = await ConfirmationDialog.show(context, title: 'Remove from list?', message: '“${s.title}” will be removed.', confirmLabel: 'Remove', destructive: true);
              if (ok && context.mounted) await runGuarded(context, () => repo.delete(s.id), success: 'Removed from list');
            },
          ),
        ]),
      ),
    );
  }
}
