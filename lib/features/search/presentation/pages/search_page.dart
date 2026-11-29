import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router/routes.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_dimens.dart';
import '../../../../core/widgets/app_buttons.dart';
import '../../../../core/widgets/app_feedback.dart';
import '../../../../core/widgets/app_search_bar.dart';
import '../../../../core/widgets/state_widgets.dart';
import '../../../items/data/catalog_provider.dart';
import '../../../items/presentation/widgets/item_widgets.dart';
import '../../data/search_history_repository.dart';
import '../../domain/search_engine.dart';
import '../providers/search_providers.dart';
import '../widgets/search_widgets.dart';

enum _Filter { all, items, places, favorites }

class SearchPage extends ConsumerStatefulWidget {
  const SearchPage({super.key, this.initialQuery = ''});
  final String initialQuery;

  @override
  ConsumerState<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends ConsumerState<SearchPage> {
  late final _ctrl = TextEditingController(text: widget.initialQuery);
  late String _query = widget.initialQuery;
  Timer? _debounce;
  _Filter _filter = _Filter.all;

  @override
  void dispose() {
    _debounce?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  void _onChanged(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 200), () {
      if (mounted) setState(() => _query = v);
    });
  }

  void _setQuery(String q) {
    _ctrl.text = q;
    _ctrl.selection = TextSelection.collapsed(offset: q.length);
    setState(() => _query = q);
    ref.read(searchHistoryRepositoryProvider).save(q);
  }

  void _open(String route) {
    ref.read(searchHistoryRepositoryProvider).save(_query);
    context.push(route);
  }

  @override
  Widget build(BuildContext context) {
    final h = AppSpacing.screen(context);
    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          Padding(
            padding: EdgeInsets.fromLTRB(h - 12, AppSpacing.sm, h, AppSpacing.xs),
            child: Row(children: [
              IconButton(tooltip: 'Back', icon: const Icon(Icons.arrow_back_rounded), onPressed: () => context.pop()),
              const SizedBox(width: 4),
              Expanded(
                child: AppSearchBar(
                  controller: _ctrl,
                  autofocus: widget.initialQuery.isEmpty,
                  hint: 'Try “where is my passport?”',
                  onChanged: _onChanged,
                  onSubmitted: (v) => _setQuery(v),
                ),
              ),
            ]),
          ),
          Expanded(child: _query.trim().isEmpty ? _emptyView(h) : _results(h)),
        ]),
      ),
    );
  }

  Widget _emptyView(double h) {
    final recent = ref.watch(recentSearchesProvider).value ?? const [];
    final catalog = ref.watch(catalogValueProvider);
    final c = context.colors;
    final suggestions = <String>{
      for (final cat in catalog.categories.where((cat) => catalog.active.any((v) => v.item.categoryId == cat.id)).take(3)) cat.name,
      for (final r in catalog.locations.rooms.take(2)) 'Everything in ${r.name}',
      for (final t in catalog.tags.take(2)) t.name,
      if (catalog.favorites.isNotEmpty) 'Show my favorite items',
      'Where is my passport?',
      'Find my charger',
    }.take(8).toList();

    return ListView(
      padding: EdgeInsets.fromLTRB(h, AppSpacing.sm, h, AppSpacing.xl),
      children: [
        if (recent.isNotEmpty) ...[
          Row(children: [
            Expanded(child: Text('Recent searches', style: context.text.titleMedium)),
            TextButton(
              onPressed: () async {
                final ok = await ConfirmationDialog.show(context,
                    title: 'Clear search history?', message: 'Your recent searches on this device will be removed.', confirmLabel: 'Clear', destructive: true);
                if (ok) await ref.read(searchHistoryRepositoryProvider).clear();
              },
              child: const Text('Clear all'),
            ),
          ]),
          for (final e in recent)
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 4),
              leading: Icon(Icons.history_rounded, color: c.textSecondary),
              title: Text(e.term, style: context.text.bodyLarge),
              onTap: () => _setQuery(e.term),
              trailing: IconButton(
                tooltip: 'Remove “${e.term}”',
                icon: Icon(Icons.close_rounded, size: 18, color: c.textSecondary),
                onPressed: () => ref.read(searchHistoryRepositoryProvider).remove(e.term),
              ),
            ),
          const SizedBox(height: AppSpacing.md),
        ],
        Text('Try searching for', style: context.text.titleMedium),
        const SizedBox(height: AppSpacing.sm),
        Wrap(spacing: AppSpacing.xs, runSpacing: AppSpacing.xs, children: [
          for (final s in suggestions)
            ActionChip(avatar: Icon(Icons.search_rounded, size: 16, color: c.textSecondary), label: Text(s), onPressed: () => _setQuery(s)),
        ]),
        const SizedBox(height: AppSpacing.lg),
        _AssistantCard(onTap: () => context.push(Routes.assistant)),
      ],
    );
  }

  Widget _results(double h) {
    final engine = ref.watch(searchEngineProvider);
    final catalog = ref.watch(catalogValueProvider);
    final r = engine.search(_query);
    var items = r.items;
    if (_filter == _Filter.favorites) items = items.where((v) => v.isFavorite).toList();
    final showItems = _filter != _Filter.places;
    final showPlaces = _filter == _Filter.all || _filter == _Filter.places;
    final empty = (showItems ? items.isEmpty : true) && (showPlaces ? r.places.isEmpty : true) && r.scope == null;

    int countFor(PlaceMatch p) => engine.itemsInPlace(p.place).length;

    return Column(children: [
      SizedBox(
        height: 48,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: EdgeInsets.symmetric(horizontal: h),
          children: [
            for (final f in _Filter.values)
              Padding(
                padding: const EdgeInsets.only(right: AppSpacing.xs),
                child: ChoiceChip(
                  label: Text(switch (f) {
                    _Filter.all => 'All',
                    _Filter.items => 'Items · ${r.items.length}',
                    _Filter.places => 'Places · ${r.places.length}',
                    _Filter.favorites => 'Favorites',
                  }),
                  selected: _filter == f,
                  labelStyle: context.text.labelMedium?.copyWith(color: _filter == f ? context.colors.onPrimary : context.colors.textPrimary),
                  onSelected: (_) => setState(() => _filter = f),
                ),
              ),
          ],
        ),
      ),
      Expanded(
        child: empty
            ? _noResults(r)
            : ListView(
                padding: EdgeInsets.fromLTRB(h - 8, 0, h - 8, AppSpacing.xl),
                children: [
                  if (r.scope != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: AppSpacing.xs),
                      child: ScopeBanner(scope: r.scope!, count: r.items.length, onOpen: () => _open(placeRoute(r.scope!.place))),
                    ),
                  if (showPlaces && r.places.isNotEmpty) ...[
                    ResultHeader('Places', count: r.places.length),
                    for (final p in r.places) PlaceResultTile(match: p, itemCount: countFor(p), onTap: () => _open(placeRoute(p.place))),
                  ],
                  if (showItems && items.isNotEmpty) ...[
                    ResultHeader('Items', count: items.length),
                    for (final v in items) ItemListTile(view: v, onTap: () => _open(Routes.item(v.id))),
                  ],
                  if (showItems && items.isEmpty && r.scope != null)
                    Padding(
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      child: Text('Nothing is stored in ${r.scope!.path.last} yet.', textAlign: TextAlign.center, style: context.text.bodyMedium),
                    ),
                  if (catalog.active.isEmpty)
                    const Padding(padding: EdgeInsets.all(AppSpacing.lg), child: Text('Your inventory is empty — add items to search them.')),
                ],
              ),
      ),
    ]);
  }

  Widget _noResults(SearchResult r) {
    final q = _query.trim();
    return ListView(padding: const EdgeInsets.all(AppSpacing.lg), children: [
      EmptyStateWidget(
        compact: true,
        illustration: 'assets/illustrations/empty_search.svg',
        title: 'No matches for “$q”',
        message: 'Check the spelling, try a shorter word, or ask the assistant.',
      ),
      if (r.suggestions.isNotEmpty) ...[
        Text('Did you mean', style: context.text.titleSmall, textAlign: TextAlign.center),
        const SizedBox(height: AppSpacing.xs),
        Wrap(alignment: WrapAlignment.center, spacing: AppSpacing.xs, children: [
          for (final s in r.suggestions) ActionChip(label: Text(s), onPressed: () => _setQuery(s)),
        ]),
        const SizedBox(height: AppSpacing.lg),
      ],
      PrimaryButton(
        label: 'Add “$q” as a new item',
        icon: Icons.add_rounded,
        onPressed: () => context.push('${Routes.newItem}?name=${Uri.encodeQueryComponent(q)}'),
      ),
      const SizedBox(height: AppSpacing.sm),
      SecondaryButton(label: 'Ask the assistant', icon: Icons.auto_awesome_rounded, onPressed: () => context.push(Routes.assistant)),
    ]);
  }
}

class _AssistantCard extends StatelessWidget {
  const _AssistantCard({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Material(
      color: c.primary,
      borderRadius: AppRadius.lgAll,
      child: InkWell(
        borderRadius: AppRadius.lgAll,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Row(children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(color: c.onPrimary.withValues(alpha: 0.15), borderRadius: AppRadius.smAll),
              child: Icon(Icons.auto_awesome_rounded, color: c.onPrimary),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Where Is It? Assistant', style: context.text.titleSmall?.copyWith(color: c.onPrimary)),
                Text('Ask in your own words — answers come from your inventory.',
                    style: context.text.bodySmall?.copyWith(color: c.onPrimary.withValues(alpha: 0.85))),
              ]),
            ),
            Icon(Icons.arrow_forward_rounded, color: c.onPrimary),
          ]),
        ),
      ),
    );
  }
}
