import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router/routes.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_dimens.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/app_buttons.dart';
import '../../../../core/widgets/app_feedback.dart';
import '../../../../core/widgets/app_top_bar.dart';
import '../../../../core/widgets/location_path_text.dart';
import '../../../../core/widgets/state_widgets.dart';
import '../../data/catalog_provider.dart';
import '../../data/item_repository.dart';
import '../../domain/catalog.dart';
import '../widgets/item_actions.dart';
import '../widgets/item_widgets.dart';

/// Shared layout for simple item collections.
class _CollectionScaffold extends ConsumerWidget {
  const _CollectionScaffold({required this.title, required this.select, required this.empty, this.builder, this.actions, this.subtitle, this.grid = false});

  final String title;
  final String? subtitle;
  final List<ItemView> Function(Catalog) select;
  final Widget empty;
  final Widget Function(BuildContext, ItemView)? builder;
  final List<Widget> Function(List<ItemView>)? actions;
  final bool grid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(catalogProvider);
    final list = async.value == null ? const <ItemView>[] : select(async.value!);
    final h = AppSpacing.screen(context);
    return Scaffold(
      appBar: AppTopBar(title: title, subtitle: subtitle ?? (async.value == null ? null : Fmt.plural(list.length, 'item')), actions: actions?.call(list)),
      body: async.value == null
          ? (async.hasError ? ErrorStateWidget(message: 'We couldn’t load your items.', onRetry: () => ref.invalidate(catalogProvider)) : const SkeletonList())
          : list.isEmpty
              ? empty
              : grid
                  ? GridView.builder(
                      padding: EdgeInsets.fromLTRB(h, AppSpacing.xs, h, AppSpacing.xxl),
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: gridColumns(context),
                        mainAxisSpacing: AppSpacing.sm,
                        crossAxisSpacing: AppSpacing.sm,
                        childAspectRatio: itemGridCardAspect(context),
                      ),
                      itemCount: list.length,
                      itemBuilder: (_, i) => ItemGridCard(view: list[i], onTap: () => context.push(Routes.item(list[i].id))),
                    )
                  : ListView.builder(
                      padding: EdgeInsets.fromLTRB(h - 8, AppSpacing.xs, h - 8, AppSpacing.xxl),
                      itemCount: list.length,
                      itemBuilder: (ctx, i) => builder?.call(ctx, list[i]) ?? ItemListTile(view: list[i], onTap: () => context.push(Routes.item(list[i].id))),
                    ),
    );
  }
}

class FavoritesPage extends StatelessWidget {
  const FavoritesPage({super.key});

  @override
  Widget build(BuildContext context) => _CollectionScaffold(
        title: 'Favorites',
        grid: true,
        select: (c) => c.favorites..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase())),
        empty: const EmptyStateWidget(
          icon: Icons.favorite_border_rounded,
          title: 'No favorites yet',
          message: 'Tap the heart on items you reach for often — they’ll appear here and on your dashboard.',
        ),
      );
}

class MissingItemsPage extends ConsumerWidget {
  const MissingItemsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => _CollectionScaffold(
        title: 'Missing items',
        select: (c) => c.missing,
        empty: const EmptyStateWidget(icon: Icons.verified_rounded, title: 'Nothing is missing', message: 'Items you mark as missing show up here with their last known location.'),
        builder: (ctx, v) => ItemListTile(
          view: v,
          onTap: () => ctx.push(Routes.item(v.id)),
          subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            LocationPathText(segments: v.path, emptyLabel: 'No last known location'),
            Text('Missing ${Fmt.relative(v.item.missingSince)}', style: ctx.text.bodySmall),
          ]),
          trailing: TextButton(
            onPressed: () => runGuarded(ctx, () => ref.read(itemRepositoryProvider).markFound(v.id), success: '${v.name} found'),
            child: const Text('Found'),
          ),
        ),
      );
}

class ArchivePage extends ConsumerWidget {
  const ArchivePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => _CollectionScaffold(
        title: 'Archive',
        select: (c) => c.archived,
        empty: const EmptyStateWidget(
          icon: Icons.archive_outlined,
          title: 'Archive is empty',
          message: 'Archive things you no longer use but want to keep a record of. They’re hidden from My Items and search.',
        ),
        builder: (ctx, v) => ItemListTile(
          view: v,
          onTap: () => ctx.push(Routes.item(v.id)),
          trailing: PopupMenuButton<String>(
            tooltip: 'Actions',
            onSelected: (a) {
              if (a == 'restore') ItemActions.archive(ctx, ref, [v.id], false);
              if (a == 'delete') ItemActions.delete(ctx, ref, [v.id]);
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'restore', child: Text('Move back to My Items')),
              PopupMenuItem(value: 'delete', child: Text('Delete')),
            ],
          ),
        ),
      );
}

class RecentlyDeletedPage extends ConsumerWidget {
  const RecentlyDeletedPage({super.key});

  Future<void> _purge(BuildContext context, WidgetRef ref, List<String> ids) async {
    final ok = await ConfirmationDialog.show(
      context,
      title: ids.length == 1 ? 'Delete forever?' : 'Delete ${ids.length} items forever?',
      message: 'Photos and history are removed from all your devices. This can’t be undone.',
      confirmLabel: 'Delete forever',
      destructive: true,
    );
    if (ok && context.mounted) {
      await runGuarded(context, () => ref.read(itemRepositoryProvider).purge(ids), success: 'Permanently deleted');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => _CollectionScaffold(
        title: 'Recently deleted',
        subtitle: 'Items are kept for 30 days',
        select: (c) => c.deleted,
        actions: (list) => [
          if (list.isNotEmpty) TextButton(onPressed: () => _purge(context, ref, list.map((v) => v.id).toList()), child: const Text('Empty')),
        ],
        empty: const EmptyStateWidget(icon: Icons.delete_outline_rounded, title: 'Nothing here', message: 'Deleted items stay here for 30 days so you can restore them.'),
        builder: (ctx, v) {
          final left = 30 - DateTime.now().toUtc().difference(v.item.deletedAt!).inDays;
          return ItemListTile(
            view: v,
            onTap: () {},
            subtitle: Text('${left.clamp(0, 30)} days left · was in ${v.pathText}', style: ctx.text.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              IconButton(
                tooltip: 'Restore',
                icon: Icon(Icons.restore_rounded, color: ctx.colors.primary),
                onPressed: () => runGuarded(ctx, () => ref.read(itemRepositoryProvider).restore([v.id]), success: '${v.name} restored'),
              ),
              IconButton(
                tooltip: 'Delete forever',
                icon: Icon(Icons.delete_forever_rounded, color: ctx.colors.errorStrong),
                onPressed: () => _purge(ctx, ref, [v.id]),
              ),
            ]),
          );
        },
      );
}

/// Small helper card used by profile links etc. (kept here for consistency).
class EmptyTrashButton extends StatelessWidget {
  const EmptyTrashButton({super.key, required this.onPressed});
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => DestructiveButton(label: 'Empty Recently deleted', onPressed: onPressed);
}
