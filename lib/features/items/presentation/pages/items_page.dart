import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router/app_shell.dart';
import '../../../../app/router/routes.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_dimens.dart';
import '../../../../app/theme/app_effects.dart';
import '../../../../core/services/app_settings.dart';
import '../../../../core/widgets/app_feedback.dart';
import '../../../../core/widgets/app_buttons.dart';
import '../../../../core/widgets/app_icons.dart';
import '../../../../core/widgets/app_search_bar.dart';
import '../../../../core/widgets/state_widgets.dart';
import '../../data/catalog_provider.dart';
import '../../data/item_repository.dart';
import '../../domain/catalog.dart';
import '../state/items_filter.dart';
import '../widgets/item_actions.dart';
import '../widgets/item_widgets.dart';
import '../widgets/items_filter_sheet.dart';
import '../widgets/selection_bar.dart';

/// My Items tab: search, filter, sort, grid/list and bulk actions.
class ItemsPage extends ConsumerStatefulWidget {
  const ItemsPage({super.key});

  @override
  ConsumerState<ItemsPage> createState() => _ItemsPageState();
}

class _ItemsPageState extends ConsumerState<ItemsPage> {
  final _search = TextEditingController();
  Timer? _debounce;
  final Set<String> _selected = {};
  bool _selecting = false;

  @override
  void initState() {
    super.initState();
    _search.text = ref.read(itemsFilterProvider).query;
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _setFilter(ItemsFilter f) => ref.read(itemsFilterProvider.notifier).set(f);

  void _onQuery(String q) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () => _setFilter(ref.read(itemsFilterProvider).copyWith(query: q)));
  }

  void _toggle(String id) => setState(() {
        _selected.contains(id) ? _selected.remove(id) : _selected.add(id);
        if (_selected.isEmpty) _selecting = false;
      });

  void _startSelect(String id) => setState(() {
        _selecting = true;
        _selected.add(id);
      });

  void _endSelect() => setState(() {
        _selecting = false;
        _selected.clear();
      });

  void _open(ItemView v) => _selecting ? _toggle(v.id) : context.push(Routes.item(v.id));

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(catalogProvider);
    final filter = ref.watch(itemsFilterProvider);
    final grid = ref.watch(itemsGridViewProvider);
    final c = context.colors;
    final h = AppSpacing.screen(context);
    final catalog = async.value;
    final results = catalog == null ? const <ItemView>[] : applyItemsFilter(catalog, filter);

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Stack(
          children: [
            CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(h, AppSpacing.md, h - 8, 0),
                  sliver: SliverToBoxAdapter(
                    child: Row(children: [
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Semantics(header: true, child: Text('My Items', style: context.text.headlineSmall)),
                          Text(
                            catalog == null ? ' ' : '${catalog.active.length} belongings${filter.isFiltering ? ' · ${results.length} shown' : ''}',
                            style: context.text.bodySmall,
                          ),
                        ]),
                      ),
                      CircleIconButton(
                        icon: grid ? Icons.view_list_rounded : Icons.grid_view_rounded,
                        tooltip: grid ? 'List view' : 'Grid view',
                        onPressed: () => ref.read(itemsGridViewProvider.notifier).set(!grid),
                      ),
                      _SortButton(sort: filter.sort, onChanged: (s) => _setFilter(filter.copyWith(sort: s))),
                      CircleIconButton(
                        icon: Icons.add_rounded,
                        tooltip: 'Add item',
                        background: c.primary,
                        foreground: c.onPrimary,
                        onPressed: () => context.push(Routes.newItem),
                      ),
                    ]),
                  ),
                ),
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(h, AppSpacing.md, h, AppSpacing.xs),
                  sliver: SliverToBoxAdapter(
                    child: Row(children: [
                      Expanded(child: AppSearchBar(controller: _search, heroTag: null, hint: 'Search name, tag, place, serial…', onChanged: _onQuery)),
                      const SizedBox(width: AppSpacing.xs),
                      Badge(
                        isLabelVisible: filter.activeCount > 0,
                        label: Text('${filter.activeCount}'),
                        backgroundColor: c.primary,
                        textColor: c.onPrimary,
                        child: CircleIconButton(
                          icon: Icons.tune_rounded,
                          tooltip: 'Filters',
                          size: 52,
                          onPressed: () async {
                            final f = await showItemsFilterSheet(context, filter);
                            if (f != null) _setFilter(f);
                          },
                        ),
                      ),
                    ]),
                  ),
                ),
                SliverToBoxAdapter(child: _QuickChips(filter: filter, catalog: catalog, onChanged: _setFilter)),
                if (catalog == null && async.isLoading)
                  const SliverFillRemaining(child: SkeletonList())
                else if (async.hasError && catalog == null)
                  SliverFillRemaining(child: ErrorStateWidget(message: 'We couldn’t load your items.', onRetry: () => ref.invalidate(catalogProvider)))
                else if (catalog!.active.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: EmptyStateWidget(
                      illustration: 'assets/illustrations/empty_box.svg',
                      title: 'No items yet',
                      message: 'Photograph your belongings and save where you keep them.',
                      actionLabel: 'Add your first item',
                      onAction: () => context.push(Routes.newItem),
                    ),
                  )
                else if (results.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: EmptyStateWidget(
                      illustration: 'assets/illustrations/empty_search.svg',
                      title: 'No matching items',
                      message: 'Try a different word or clear the filters.',
                      secondaryActionLabel: 'Clear filters',
                      onSecondaryAction: () {
                        _search.clear();
                        _setFilter(ItemsFilter(sort: filter.sort));
                      },
                    ),
                  )
                else if (grid)
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(h, AppSpacing.xs, h, 0),
                    sliver: SliverGrid.builder(
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: gridColumns(context),
                        mainAxisSpacing: AppSpacing.sm,
                        crossAxisSpacing: AppSpacing.sm,
                        childAspectRatio: itemGridCardAspect(context),
                      ),
                      itemCount: results.length,
                      itemBuilder: (_, i) {
                        final v = results[i];
                        return ItemGridCard(
                          key: ValueKey(v.id),
                          view: v,
                          selectionMode: _selecting,
                          selected: _selected.contains(v.id),
                          onTap: () => _open(v),
                          onLongPress: () => _startSelect(v.id),
                        );
                      },
                    ),
                  )
                else
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(h - 8, 0, h - 8, 0),
                    sliver: SliverList.builder(
                      itemCount: results.length,
                      itemBuilder: (_, i) {
                        final v = results[i];
                        return ItemListTile(
                          key: ValueKey(v.id),
                          view: v,
                          selectionMode: _selecting,
                          selected: _selected.contains(v.id),
                          onTap: () => _open(v),
                          onLongPress: () => _startSelect(v.id),
                        );
                      },
                    ),
                  ),
                SliverToBoxAdapter(child: SizedBox(height: AppShell.bottomClearance(context) + (_selecting ? 110 : 0))),
              ],
            ),
            Positioned(
              left: h,
              right: h,
              bottom: AppShell.bottomClearance(context) - 30,
              child: AnimatedSwitcher(
                duration: AppMotion.of(context, AppMotion.base),
                transitionBuilder: (child, a) => SlideTransition(
                  position: Tween(begin: const Offset(0, 0.4), end: Offset.zero).animate(a),
                  child: FadeTransition(opacity: a, child: child),
                ),
                child: !_selecting
                    ? const SizedBox.shrink()
                    : SelectionBar(
                        count: _selected.length,
                        onClose: _endSelect,
                        onSelectAll: () => setState(() => _selected.addAll(results.map((v) => v.id))),
                        actions: [
                          SelectionAction(Icons.drive_file_move_rounded, 'Move', () async {
                            if (await ItemActions.move(context, ref, _selected.toList())) _endSelect();
                          }),
                          SelectionAction(Icons.favorite_rounded, 'Favorite', () async {
                            final ids = _selected.toList();
                            final allFav = ids.every((id) => catalog?.byId[id]?.isFavorite ?? false);
                            final ok = await runGuarded(
                                context, () => ref.read(itemRepositoryProvider).setFavoriteMany(ids, !allFav));
                            if (ok) _endSelect();
                          }),
                          SelectionAction(Icons.archive_rounded, 'Archive', () async {
                            if (await ItemActions.archive(context, ref, _selected.toList(), true)) _endSelect();
                          }),
                          SelectionAction(Icons.delete_rounded, 'Delete', destructive: true, () async {
                            if (await ItemActions.delete(context, ref, _selected.toList())) _endSelect();
                          }),
                        ],
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SortButton extends StatelessWidget {
  const _SortButton({required this.sort, required this.onChanged});
  final ItemSort sort;
  final ValueChanged<ItemSort> onChanged;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<ItemSort>(
      tooltip: 'Sort',
      initialValue: sort,
      onSelected: onChanged,
      itemBuilder: (_) => [
        for (final s in ItemSort.values)
          CheckedPopupMenuItem(value: s, checked: s == sort, child: Text(s.label)),
      ],
      child: const IgnorePointer(child: CircleIconButton(icon: Icons.sort_rounded, tooltip: 'Sort', onPressed: null)),
    );
  }
}

class _QuickChips extends StatelessWidget {
  const _QuickChips({required this.filter, required this.catalog, required this.onChanged});
  final ItemsFilter filter;
  final Catalog? catalog;
  final ValueChanged<ItemsFilter> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final quick = <(QuickFilter, String, IconData?)>[
      (QuickFilter.all, 'All', null),
      (QuickFilter.favorites, 'Favorites', Icons.favorite_rounded),
      (QuickFilter.recentlyAdded, 'Recently added', Icons.fiber_new_rounded),
      (QuickFilter.recentlyUpdated, 'Recently updated', Icons.update_rounded),
      (QuickFilter.unassigned, 'Unassigned', Icons.location_off_rounded),
      (QuickFilter.missing, 'Missing', Icons.help_rounded),
      (QuickFilter.lent, 'Lent', Icons.handshake_rounded),
    ];
    final cats = catalog == null
        ? const []
        : catalog!.categories.where((cat) => catalog!.active.any((v) => v.item.categoryId == cat.id)).toList();
    Widget chip(String label, bool sel, VoidCallback onTap, {IconData? icon, Color? accent}) => Padding(
          padding: const EdgeInsets.only(right: AppSpacing.xs),
          child: ChoiceChip(
            avatar: icon == null ? null : Icon(icon, size: 16, color: sel ? c.onPrimary : (accent ?? c.textSecondary)),
            label: Text(label),
            selected: sel,
            labelStyle: context.text.labelMedium?.copyWith(color: sel ? c.onPrimary : c.textPrimary),
            onSelected: (_) => onTap(),
          ),
        );
    return SizedBox(
      height: 52,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.symmetric(horizontal: AppSpacing.screen(context), vertical: 6),
        children: [
          for (final (q, label, icon) in quick)
            chip(label, filter.quick == q && (q != QuickFilter.all || filter.categoryIds.isEmpty), () {
              onChanged(filter.copyWith(quick: q, categoryIds: q == QuickFilter.all ? const {} : null));
            }, icon: icon),
          for (final cat in cats)
            chip(cat.name, filter.categoryIds.length == 1 && filter.categoryIds.contains(cat.id), () {
              final sel = filter.categoryIds.length == 1 && filter.categoryIds.contains(cat.id);
              onChanged(filter.copyWith(categoryIds: sel ? const {} : {cat.id}));
            }, icon: AppIcons.of(cat.icon), accent: Color(cat.color)),
        ],
      ),
    );
  }
}
