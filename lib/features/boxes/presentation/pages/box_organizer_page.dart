import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router/routes.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_dimens.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/utils/text_match.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_feedback.dart';
import '../../../../core/widgets/app_search_bar.dart';
import '../../../../core/widgets/location_path_text.dart';
import '../../../../core/widgets/state_widgets.dart';
import '../../../items/data/catalog_provider.dart';
import '../../../items/data/item_repository.dart';
import '../../../items/domain/catalog.dart';
import '../../../items/presentation/widgets/item_picker.dart';
import '../../../items/presentation/widgets/item_widgets.dart';
import '../../../locations/presentation/widgets/location_cards.dart';
import '../../../locations/presentation/widgets/location_editors.dart';
import '../../../locations/presentation/widgets/location_picker.dart';

/// Every storage box at a glance, with bulk moves between boxes.
class BoxOrganizerPage extends ConsumerStatefulWidget {
  const BoxOrganizerPage({super.key});

  @override
  ConsumerState<BoxOrganizerPage> createState() => _BoxOrganizerPageState();
}

class _BoxOrganizerPageState extends ConsumerState<BoxOrganizerPage> {
  final _search = TextEditingController();
  String _q = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _createBox() async {
    final p = await pickLocation(context, title: 'Which room is the box in?');
    if (p == null || p.roomId == null || !mounted) return;
    final id = await showSpotEditor(context, roomId: p.roomId, parentId: p.spotId, initialKind: 'box');
    if (id != null && mounted) AppFeedback.success(context, 'Box created');
  }

  Future<void> _moveBetween(Catalog catalog, List<StorageLocation> boxes) async {
    final withItems = boxes.where((b) => catalog.countInSpot(b.id) > 0).toList();
    if (withItems.isEmpty) {
      AppFeedback.info(context, 'None of your boxes contain items yet.');
      return;
    }
    final source = await showAppSheet<StorageLocation>(
      context,
      title: 'Move items from which box?',
      builder: (ctx) => Column(mainAxisSize: MainAxisSize.min, children: [
        for (final b in withItems)
          SettingsTile(
            icon: Icons.inventory_2_rounded,
            title: b.name,
            subtitle: '${Fmt.plural(catalog.countInSpot(b.id), 'item')} · ${catalog.locations.pathFor(catalog.locations.placeOfSpot(b.id)).join(' → ')}',
            onTap: () => Navigator.pop(ctx, b),
          ),
      ]),
    );
    if (source == null || !mounted) return;
    final inside = catalog.locations.descendantsOf(source.id);
    final ids = await pickItems(context, title: 'Items to move from ${source.name}', filter: (v) => inside.contains(v.item.storageLocationId));
    if (ids == null || ids.isEmpty || !mounted) return;
    final target = await pickLocation(context, title: 'Move ${ids.length} items to…', excludeSpotIds: {source.id});
    if (target == null || !target.isAssigned || !mounted) return;
    await runGuarded(
      context,
      () => ref.read(itemRepositoryProvider).move(ids, target),
      success: '${Fmt.plural(ids.length, 'item')} moved to ${catalog.locations.pathFor(target).lastOrNull ?? 'new place'}',
    );
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(catalogProvider);
    return async.when(
      loading: () => const Scaffold(body: SkeletonList()),
      error: (e, _) => Scaffold(appBar: AppBar(), body: const ErrorStateWidget(message: 'Couldn’t load your boxes.')),
      data: (catalog) {
        final idx = catalog.locations;
        final boxes = idx.spots.where((s) => s.kind == 'box').toList();
        final terms = tokenize(_q);
        final shown = boxes.where((b) {
          if (terms.isEmpty) return true;
          final tokens = tokenize('${idx.pathFor(idx.placeOfSpot(b.id)).join(' ')} ${catalog.itemsInSpot(b.id, includeNested: true).map((v) => v.name).join(' ')}');
          return terms.every((t) => tokens.any((x) => x.startsWith(t)));
        }).toList();
        final h = AppSpacing.screen(context);
        final totalItems = boxes.fold<int>(0, (n, b) => n + catalog.itemsInSpot(b.id).length);

        return Scaffold(
          appBar: AppBar(
            title: const Text('Box organizer'),
            actions: [
              IconButton(tooltip: 'Print box labels', icon: const Icon(Icons.print_rounded), onPressed: () => context.push('${Routes.qrLabels}?filter=boxes')),
              IconButton(
                tooltip: 'Move items between boxes',
                icon: const Icon(Icons.swap_horiz_rounded),
                onPressed: boxes.isEmpty ? null : () => _moveBetween(catalog, boxes),
              ),
            ],
          ),
          floatingActionButton: FloatingActionButton.extended(onPressed: _createBox, icon: const Icon(Icons.add_rounded), label: const Text('New box')),
          body: boxes.isEmpty
              ? EmptyStateWidget(
                  illustration: 'assets/illustrations/empty_box.svg',
                  title: 'No boxes yet',
                  message: 'Create a box, fill it with items and print a QR label — scanning it later shows everything inside.',
                  actionLabel: 'Create a box',
                  onAction: _createBox,
                )
              : ListView(
                  padding: EdgeInsets.fromLTRB(h, 0, h, 120),
                  children: [
                    Text('${Fmt.plural(boxes.length, 'box', 'boxes')} · ${Fmt.plural(totalItems, 'item')} packed', style: context.text.bodySmall),
                    const SizedBox(height: AppSpacing.sm),
                    AppSearchBar(controller: _search, heroTag: null, hint: 'Search boxes or what’s inside', onChanged: (v) => setState(() => _q = v)),
                    const SizedBox(height: AppSpacing.md),
                    if (shown.isEmpty)
                      const EmptyStateWidget(compact: true, illustration: 'assets/illustrations/empty_search.svg', title: 'No matching boxes', message: 'Try another word.')
                    else
                      for (final b in shown) ...[
                        _BoxCard(box: b, catalog: catalog),
                        const SizedBox(height: AppSpacing.sm),
                      ],
                  ],
                ),
        );
      },
    );
  }
}

class _BoxCard extends StatelessWidget {
  const _BoxCard({required this.box, required this.catalog});
  final StorageLocation box;
  final Catalog catalog;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final idx = catalog.locations;
    final items = catalog.itemsInSpot(box.id, includeNested: true);
    final path = idx.pathFor(idx.placeOfSpot(box.id));
    return AppCard(
      onTap: () => context.push(Routes.spotDetail(box.id)),
      semanticLabel: '${box.name}, ${Fmt.plural(items.length, 'item')}',
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          IconTile.tinted(Icons.inventory_2_rounded, c.warning, size: 44),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Flexible(child: Text(box.name, style: context.text.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis)),
                if (box.fragile) ...[const SizedBox(width: 6), StatusPill.warning(context, 'Fragile')],
              ]),
              LocationPathText(segments: path.length > 1 ? path.sublist(0, path.length - 1) : path),
            ]),
          ),
          IconButton(
            tooltip: 'QR label for ${box.name}',
            icon: Icon(Icons.qr_code_2_rounded, color: c.primary),
            onPressed: () => context.push(Routes.qrCode('location', box.id)),
          ),
        ]),
        const SizedBox(height: AppSpacing.sm),
        if (items.isEmpty)
          Text('Empty box', style: context.text.bodySmall)
        else
          SizedBox(
            height: 44,
            child: Row(children: [
              for (final v in items.take(5)) Padding(padding: const EdgeInsets.only(right: 6), child: ItemThumb(view: v, size: 44, radius: 10)),
              if (items.length > 5)
                Container(
                  width: 44,
                  height: 44,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: c.surfaceMuted, borderRadius: BorderRadius.circular(10)),
                  child: Text('+${items.length - 5}', style: context.text.labelMedium),
                ),
              const Spacer(),
              Text(Fmt.plural(items.length, 'item'), style: context.text.labelMedium),
            ]),
          ),
        if (box.capacity != null) ...[const SizedBox(height: AppSpacing.sm), CapacityBar(count: items.length, capacity: box.capacity!)],
      ]),
    );
  }
}
