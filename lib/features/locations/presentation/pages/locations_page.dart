import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router/app_shell.dart';
import '../../../../app/router/routes.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_dimens.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/utils/text_match.dart';
import '../../../../core/widgets/app_buttons.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_feedback.dart';
import '../../../../core/widgets/app_icons.dart';
import '../../../../core/widgets/app_search_bar.dart';
import '../../../../core/widgets/location_path_text.dart';
import '../../../../core/widgets/state_widgets.dart';
import '../../../items/data/catalog_provider.dart';
import '../../../items/domain/catalog.dart';
import '../../data/location_repository.dart';
import '../widgets/location_cards.dart';
import '../widgets/location_editors.dart';
import '../widgets/location_picker.dart';

/// Locations tab: homes → rooms → containers.
class LocationsPage extends ConsumerStatefulWidget {
  const LocationsPage({super.key});

  @override
  ConsumerState<LocationsPage> createState() => _LocationsPageState();
}

class _LocationsPageState extends ConsumerState<LocationsPage> {
  final _search = TextEditingController();
  String _query = '';
  bool _reorder = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _add(String what, Catalog catalog) async {
    final idx = catalog.locations;
    switch (what) {
      case 'home':
        final id = await showHomeEditor(context);
        if (id != null && mounted) AppFeedback.success(context, 'Home created');
      case 'room':
        String? homeId = idx.homes.length == 1 ? idx.homes.first.id : null;
        if (idx.homes.length > 1) {
          homeId = await showAppSheet<String>(
            context,
            title: 'Add room to which home?',
            builder: (ctx) => Column(mainAxisSize: MainAxisSize.min, children: [
              for (final h in idx.homes) SettingsTile(icon: AppIcons.of(h.icon), title: h.name, onTap: () => Navigator.pop(ctx, h.id)),
            ]),
          );
          if (homeId == null) return;
        }
        if (!mounted) return;
        final id = await showRoomEditor(context, homeId: homeId);
        if (id != null && mounted) AppFeedback.success(context, 'Room created');
      case 'spot':
        if (idx.rooms.isEmpty) {
          AppFeedback.info(context, 'Create a room first, then add containers inside it.');
          return;
        }
        final p = await pickLocation(context, title: 'Where is the new container?');
        if (p == null || p.roomId == null || !mounted) return;
        final id = await showSpotEditor(context, roomId: p.roomId, parentId: p.spotId);
        if (id != null && mounted) context.push(Routes.spotDetail(id)).ignore();
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(catalogProvider);
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: async.when(
          loading: () => const SkeletonList(),
          error: (e, _) => ErrorStateWidget(message: 'Couldn’t load your locations.', onRetry: () => ref.invalidate(catalogProvider)),
          data: _content,
        ),
      ),
    );
  }

  Widget _content(Catalog catalog) {
    final idx = catalog.locations;
    final h = AppSpacing.screen(context);
    final c = context.colors;

    final header = Padding(
      padding: EdgeInsets.fromLTRB(h, AppSpacing.md, h - 4, AppSpacing.sm),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Semantics(header: true, child: Text('Locations', style: context.text.headlineSmall)),
            Text(
              '${Fmt.plural(idx.homes.length, 'home')} · ${Fmt.plural(idx.rooms.length, 'room')} · ${Fmt.plural(idx.spots.length, 'container')}',
              style: context.text.bodySmall,
            ),
          ]),
        ),
        if (idx.rooms.length > 1 || idx.homes.length > 1)
          CircleIconButton(
            icon: _reorder ? Icons.check_rounded : Icons.swap_vert_rounded,
            tooltip: _reorder ? 'Done reordering' : 'Reorder',
            background: _reorder ? c.primary : null,
            foreground: _reorder ? c.onPrimary : null,
            onPressed: () => setState(() => _reorder = !_reorder),
          ),
        PopupMenuButton<String>(
          tooltip: 'Add location',
          onSelected: (v) => _add(v, catalog),
          icon: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(color: c.primary, shape: BoxShape.circle),
            child: Icon(Icons.add_rounded, color: c.onPrimary),
          ),
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'room', child: ListTile(leading: Icon(Icons.meeting_room_rounded), title: Text('Add room'))),
            PopupMenuItem(value: 'spot', child: ListTile(leading: Icon(Icons.all_inbox_rounded), title: Text('Add container'))),
            PopupMenuItem(value: 'home', child: ListTile(leading: Icon(Icons.home_rounded), title: Text('Add home / property'))),
          ],
        ),
      ]),
    );

    if (idx.homes.isEmpty) {
      return Column(children: [
        header,
        Expanded(
          child: EmptyStateWidget(
            illustration: 'assets/illustrations/empty_rooms.svg',
            title: 'Map out your home',
            message: 'Create rooms, then add cupboards, drawers, shelves and boxes inside them.',
            actionLabel: 'Create your first room',
            onAction: () => _add('room', catalog),
            secondaryActionLabel: 'Add a home or property',
            onSecondaryAction: () => _add('home', catalog),
          ),
        ),
      ]);
    }

    if (_reorder) return Column(children: [header, Expanded(child: _ReorderList(catalog: catalog))]);

    final searching = _query.trim().isNotEmpty;
    return CustomScrollView(slivers: [
      SliverToBoxAdapter(child: header),
      SliverPadding(
        padding: EdgeInsets.fromLTRB(h, 0, h, AppSpacing.md),
        sliver: SliverToBoxAdapter(
          child: AppSearchBar(controller: _search, heroTag: null, hint: 'Find a room or container', onChanged: (v) => setState(() => _query = v)),
        ),
      ),
      if (searching) ..._searchResults(catalog, h) else ..._browse(catalog, h),
      SliverToBoxAdapter(child: SizedBox(height: AppShell.bottomClearance(context))),
    ]);
  }

  List<Widget> _searchResults(Catalog catalog, double h) {
    final terms = tokenize(_query);
    final results = catalog.locations.allPlaces().where((p) {
      final tokens = tokenize(p.path.join(' '));
      return terms.every((t) => tokens.any((x) => x.startsWith(t)));
    }).toList();
    if (results.isEmpty) {
      return [
        const SliverToBoxAdapter(
          child: EmptyStateWidget(compact: true, illustration: 'assets/illustrations/empty_search.svg', title: 'No matching locations', message: 'Try another name.'),
        ),
      ];
    }
    return [
      SliverPadding(
        padding: EdgeInsets.symmetric(horizontal: h),
        sliver: SliverList.separated(
          itemCount: results.length,
          separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.xs),
          itemBuilder: (_, i) {
            final r = results[i];
            final count = r.place.spotId != null ? catalog.countInSpot(r.place.spotId!) : catalog.countInRoom(r.place.roomId!);
            return AppCard(
              padding: const EdgeInsets.all(AppSpacing.sm),
              onTap: () => context.push(r.place.spotId != null ? Routes.spotDetail(r.place.spotId!) : Routes.roomDetail(r.place.roomId!)),
              child: Row(children: [
                IconTile(icon: AppIcons.of(r.kind), size: 40),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(r.path.last, style: context.text.titleSmall),
                    LocationPathText(segments: r.path, showIcon: false),
                  ]),
                ),
                Text('$count', style: context.text.labelMedium),
              ]),
            );
          },
        ),
      ),
    ];
  }

  List<Widget> _browse(Catalog catalog, double h) {
    final idx = catalog.locations;
    final out = <Widget>[
      SliverPadding(
        padding: EdgeInsets.fromLTRB(h, 0, h, AppSpacing.md),
        sliver: SliverToBoxAdapter(child: _ToolsRow()),
      ),
    ];
    for (final home in idx.homes) {
      final rooms = idx.roomsOf(home.id);
      out.add(SliverPadding(
        padding: EdgeInsets.fromLTRB(h, 0, h, AppSpacing.sm),
        sliver: SliverToBoxAdapter(
          child: HomeCard(
            home: home,
            roomCount: rooms.length,
            itemCount: catalog.itemsInHome(home.id).length,
            onTap: () => context.push(Routes.homeDetail(home.id)),
          ),
        ),
      ));
      out.add(SliverPadding(
        padding: EdgeInsets.fromLTRB(h, AppSpacing.xs, h, AppSpacing.lg),
        sliver: SliverGrid.count(
          crossAxisCount: gridColumns(context),
          mainAxisSpacing: AppSpacing.sm,
          crossAxisSpacing: AppSpacing.sm,
          childAspectRatio: gridCellAspect(context, 124 + 44 * MediaQuery.textScalerOf(context).scale(1)),
          children: [
            for (final r in rooms)
              RoomCard(
                room: r,
                items: catalog.itemsInRoom(r.id),
                containerCount: idx.spotsOfRoom(r.id).length,
                onTap: () => context.push(Routes.roomDetail(r.id)),
                onLongPress: () => showRoomEditor(context, room: r),
              ),
            _AddRoomTile(onTap: () async {
              final id = await showRoomEditor(context, homeId: home.id);
              if (id != null && mounted) AppFeedback.success(context, 'Room created');
            }),
          ],
        ),
      ));
    }
    return out;
  }
}

class _ToolsRow extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    Widget chip(IconData i, String label, String route) => Padding(
          padding: const EdgeInsets.only(right: AppSpacing.xs),
          child: ActionChip(avatar: Icon(i, size: 18), label: Text(label), onPressed: () => context.push(route)),
        );
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(children: [
        chip(Icons.inventory_2_rounded, 'Box organizer', Routes.boxes),
        chip(Icons.local_shipping_rounded, 'Moving mode', Routes.moving),
        chip(Icons.print_rounded, 'Print labels', Routes.qrLabels),
        chip(Icons.qr_code_scanner_rounded, 'Scan a label', Routes.scan),
      ]),
    );
  }
}

class _AddRoomTile extends StatelessWidget {
  const _AddRoomTile({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      button: true,
      label: 'Add room',
      child: InkWell(
        borderRadius: AppRadius.lgAll,
        onTap: onTap,
        child: DottedBorderBox(
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(Icons.add_rounded, color: c.primary, size: 28),
            const SizedBox(height: 4),
            Text('Add room', style: context.text.labelLarge?.copyWith(color: c.primary)),
          ]),
        ),
      ),
    );
  }
}

/// Soft dashed-look outline box (dotted effect via a translucent border).
class DottedBorderBox extends StatelessWidget {
  const DottedBorderBox({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
          borderRadius: AppRadius.lgAll,
          color: context.colors.secondary.withValues(alpha: 0.35),
          border: Border.all(color: context.colors.primary.withValues(alpha: 0.35), width: 1.5),
        ),
        child: child,
      );
}

/// Drag-to-reorder homes (multiple homes) or rooms (single home).
class _ReorderList extends ConsumerWidget {
  const _ReorderList({required this.catalog});
  final Catalog catalog;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final idx = catalog.locations;
    final multi = idx.homes.length > 1;
    final List<(String, String, IconData)> rows = multi
        ? [for (final Home h in idx.homes) (h.id, h.name, AppIcons.of(h.icon))]
        : [for (final Room r in idx.roomsOf(idx.homes.first.id)) (r.id, r.name, AppIcons.of(r.icon))];
    final h = AppSpacing.screen(context);
    return Column(children: [
      Padding(
        padding: EdgeInsets.symmetric(horizontal: h),
        child: Text(multi ? 'Drag homes to reorder them.' : 'Drag rooms to reorder them.', style: context.text.bodySmall),
      ),
      Expanded(
        child: ReorderableListView.builder(
          padding: EdgeInsets.fromLTRB(h, AppSpacing.sm, h, AppShell.bottomClearance(context)),
          itemCount: rows.length,
          onReorder: (from, to) {
            final ids = rows.map((r) => r.$1).toList();
            if (to > from) to -= 1;
            ids.insert(to, ids.removeAt(from));
            ref.read(locationRepositoryProvider).reorder(multi ? 'homes' : 'rooms', ids).ignore();
          },
          itemBuilder: (_, i) => Padding(
            key: ValueKey(rows[i].$1),
            padding: const EdgeInsets.only(bottom: AppSpacing.xs),
            child: AppCard(
              padding: const EdgeInsets.all(AppSpacing.sm),
              child: Row(children: [
                IconTile(icon: rows[i].$3, size: 40),
                const SizedBox(width: AppSpacing.md),
                Expanded(child: Text(rows[i].$2, style: context.text.titleSmall)),
                ReorderableDragStartListener(index: i, child: const Icon(Icons.drag_indicator_rounded)),
              ]),
            ),
          ),
        ),
      ),
    ]);
  }
}
