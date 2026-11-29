import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router/routes.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_dimens.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_feedback.dart';
import '../../../../core/widgets/app_icons.dart';
import '../../../../core/widgets/state_widgets.dart';
import '../../../items/data/catalog_provider.dart';
import '../../../items/data/item_repository.dart';
import '../../../items/domain/catalog.dart';
import '../../../items/presentation/widgets/item_picker.dart';
import '../../../items/presentation/widgets/item_widgets.dart';
import '../../data/location_repository.dart';
import '../../domain/location_index.dart';
import '../widgets/delete_location_sheet.dart';
import '../widgets/location_cards.dart';
import '../widgets/location_editors.dart';
import '../widgets/location_picker.dart';
import '../widgets/place_header.dart';

class RoomDetailPage extends StatelessWidget {
  const RoomDetailPage({super.key, required this.roomId});
  final String roomId;
  @override
  Widget build(BuildContext context) => PlaceDetailPage(type: 'room', id: roomId);
}

class SpotDetailPage extends StatelessWidget {
  const SpotDetailPage({super.key, required this.spotId});
  final String spotId;
  @override
  Widget build(BuildContext context) => PlaceDetailPage(type: 'location', id: spotId);
}

class HomeDetailPage extends StatelessWidget {
  const HomeDetailPage({super.key, required this.homeId});
  final String homeId;
  @override
  Widget build(BuildContext context) => PlaceDetailPage(type: 'home', id: homeId);
}

/// Detail screen for a home, room or container (type: home | room | location).
class PlaceDetailPage extends ConsumerStatefulWidget {
  const PlaceDetailPage({super.key, required this.type, required this.id});
  final String type;
  final String id;

  @override
  ConsumerState<PlaceDetailPage> createState() => _PlaceDetailPageState();
}

class _PlaceDetailPageState extends ConsumerState<PlaceDetailPage> {
  bool _nested = true;
  final Set<String> _selected = {};
  bool get _selecting => _selected.isNotEmpty;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(locationRepositoryProvider).recordView('${widget.type}:${widget.id}').ignore();
    });
  }

  ItemPlace _placeOf(LocationIndex idx) => switch (widget.type) {
        'home' => ItemPlace(homeId: widget.id),
        'room' => idx.placeOfRoom(widget.id),
        _ => idx.placeOfSpot(widget.id),
      };

  List<ItemView> _items(Catalog c) => switch (widget.type) {
        'home' => _nested ? c.itemsInHome(widget.id) : c.itemsInHome(widget.id).where((v) => v.item.roomId == null).toList(),
        'room' => c.itemsInRoom(widget.id, directOnly: !_nested),
        _ => c.itemsInSpot(widget.id, includeNested: _nested),
      };

  String _newItemRoute(ItemPlace p) {
    final q = <String, String>{'home': ?p.homeId, 'room': ?p.roomId, 'spot': ?p.spotId};
    return Uri(path: Routes.newItem, queryParameters: q).toString();
  }

  Future<void> _showAddSheet(ItemPlace place, LocationIndex idx) async {
    final choice = await showAppSheet<String>(
      context,
      title: 'Add to this location',
      builder: (ctx) => Column(mainAxisSize: MainAxisSize.min, children: [
        SettingsTile(icon: Icons.add_a_photo_rounded, title: 'New item', subtitle: 'Photograph and save something here', onTap: () => Navigator.pop(ctx, 'item')),
        SettingsTile(icon: Icons.playlist_add_rounded, title: 'Existing items', subtitle: 'Move items you already saved into here', onTap: () => Navigator.pop(ctx, 'existing')),
        if (widget.type == 'home')
          SettingsTile(icon: Icons.meeting_room_rounded, title: 'Room', onTap: () => Navigator.pop(ctx, 'room'))
        else
          SettingsTile(icon: Icons.all_inbox_rounded, title: 'Container', subtitle: 'Cupboard, drawer, shelf, box…', onTap: () => Navigator.pop(ctx, 'spot')),
      ]),
    );
    if (!mounted || choice == null) return;
    switch (choice) {
      case 'item':
        await context.push(_newItemRoute(place));
      case 'existing':
        final ids = await pickItems(context, title: 'Move items here', filter: (v) => v.place != place);
        if (ids == null || ids.isEmpty || !mounted) return;
        await runGuarded(context, () => ref.read(itemRepositoryProvider).move(ids, place), success: '${ids.length} moved here');
      case 'room':
        final id = await showRoomEditor(context, homeId: widget.id);
        if (id != null && mounted) context.push(Routes.roomDetail(id)).ignore();
      case 'spot':
        await showSpotEditor(context, roomId: place.roomId, parentId: widget.type == 'location' ? widget.id : null);
    }
  }

  Future<void> _menu(String action, LocationIndex idx, String name) async {
    switch (action) {
      case 'edit':
        switch (widget.type) {
          case 'home':
            await showHomeEditor(context, home: idx.homeById[widget.id]);
          case 'room':
            await showRoomEditor(context, room: idx.roomById[widget.id]);
          default:
            await showSpotEditor(context, spot: idx.spotById[widget.id]);
        }
      case 'move':
        final p = await pickLocation(context, title: 'Move “$name” into…', excludeSpotIds: idx.descendantsOf(widget.id));
        if (p == null || !p.isAssigned || p.roomId == null || !mounted) return;
        await runGuarded(context, () => ref.read(locationRepositoryProvider).moveSpot(widget.id, roomId: p.roomId!, parentId: p.spotId), success: 'Moved');
      case 'labels':
        await context.push('${Routes.qrLabels}?select=${widget.type}:${widget.id}');
      case 'delete':
        final deleted = await confirmDeleteLocation(
          context,
          ref,
          homeId: widget.type == 'home' ? widget.id : null,
          roomId: widget.type == 'room' ? widget.id : null,
          spotId: widget.type == 'location' ? widget.id : null,
          name: name,
        );
        if (deleted && mounted) context.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final catalogAsync = ref.watch(catalogProvider);
    final catalog = catalogAsync.value;
    if (catalog == null) {
      return Scaffold(appBar: AppBar(), body: catalogAsync.hasError ? const ErrorStateWidget(message: 'Couldn’t load this location.') : const SkeletonList());
    }
    final idx = catalog.locations;
    final exists = switch (widget.type) {
      'home' => idx.homeById.containsKey(widget.id),
      'room' => idx.roomById.containsKey(widget.id),
      _ => idx.spotById.containsKey(widget.id),
    };
    if (!exists) {
      return Scaffold(
        appBar: AppBar(),
        body: EmptyStateWidget(
          icon: Icons.wrong_location_rounded,
          title: 'Location not found',
          message: 'It may have been deleted on another device.',
          actionLabel: 'Back to locations',
          onAction: () => context.go(Routes.locations),
        ),
      );
    }

    final c = context.colors;
    final place = _placeOf(idx);
    final items = _items(catalog)..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    final h = AppSpacing.screen(context);

    late final String name;
    late final IconData icon;
    late final Color accent;
    late final String kindLabel;
    String? notes;
    int? capacity;
    final badges = <Widget>[];
    late final List<Widget> childCards;
    late final int childCount;
    late final String childLabel;
    final crumbs = <(String, VoidCallback?)>[];

    switch (widget.type) {
      case 'home':
        final home = idx.homeById[widget.id]!;
        name = home.name;
        icon = AppIcons.of(home.icon);
        accent = c.primary;
        kindLabel = 'Home';
        notes = home.address;
        if (home.householdId != null) badges.add(StatusPill.info(context, 'Shared with household', icon: Icons.group_rounded));
        final rooms = idx.roomsOf(home.id);
        childCount = rooms.length;
        childLabel = rooms.length == 1 ? 'Room' : 'Rooms';
        childCards = [
          GridView.count(
            crossAxisCount: gridColumns(context),
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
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
                ),
            ],
          ),
        ];
      case 'room':
        final room = idx.roomById[widget.id]!;
        name = room.name;
        icon = AppIcons.of(room.icon);
        accent = roomColor(context, room);
        kindLabel = 'Room';
        final home = idx.homeById[room.homeId];
        if (home != null && idx.hasMultipleHomes) crumbs.add((home.name, () => context.push(Routes.homeDetail(home.id))));
        crumbs.add((room.name, null));
        final kids = idx.childrenOf(roomId: room.id);
        childCount = kids.length;
        childLabel = kids.length == 1 ? 'Container' : 'Containers';
        childCards = [for (final s in kids) _spotCard(s, catalog, idx)];
      default:
        final spot = idx.spotById[widget.id]!;
        name = spot.name;
        icon = AppIcons.of(spot.kind);
        accent = c.primary;
        kindLabel = SpotKinds.label(spot.kind);
        notes = spot.notes;
        capacity = spot.capacity;
        if (spot.fragile) badges.add(StatusPill.warning(context, 'Fragile', icon: Icons.warning_amber_rounded));
        if (spot.movingStatus != null) badges.add(StatusPill.info(context, 'Moving · ${spot.movingStatus}', icon: Icons.local_shipping_rounded));
        if (spot.destination != null) badges.add(StatusPill(label: '→ ${spot.destination}'));
        final home = idx.homeById[spot.homeId];
        final room = idx.roomById[spot.roomId];
        if (home != null && idx.hasMultipleHomes) crumbs.add((home.name, () => context.push(Routes.homeDetail(home.id))));
        if (room != null) crumbs.add((room.name, () => context.push(Routes.roomDetail(room.id))));
        for (final s in idx.spotChain(spot.id)) {
          crumbs.add((s.name, s.id == spot.id ? null : () => context.push(Routes.spotDetail(s.id))));
        }
        final kids = idx.childrenOf(roomId: spot.roomId, parentId: spot.id);
        childCount = kids.length;
        childLabel = kids.length == 1 ? 'Inner spot' : 'Inner spots';
        childCards = [for (final s in kids) _spotCard(s, catalog, idx)];
    }

    return PopScope(
      canPop: !_selecting,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(_selected.clear);
      },
      child: Scaffold(
        appBar: AppBar(
          actions: [
            IconButton(
              tooltip: 'QR label',
              icon: const Icon(Icons.qr_code_2_rounded),
              onPressed: () => context.push(Routes.qrCode(widget.type, widget.id)),
            ),
            PopupMenuButton<String>(
              tooltip: 'More',
              onSelected: (a) => _menu(a, idx, name),
              itemBuilder: (_) => [
                const PopupMenuItem(value: 'edit', child: ListTile(leading: Icon(Icons.edit_rounded), title: Text('Edit'))),
                if (widget.type == 'location')
                  const PopupMenuItem(value: 'move', child: ListTile(leading: Icon(Icons.drive_file_move_rounded), title: Text('Move container'))),
                const PopupMenuItem(value: 'labels', child: ListTile(leading: Icon(Icons.print_rounded), title: Text('Print label'))),
                const PopupMenuItem(value: 'delete', child: ListTile(leading: Icon(Icons.delete_outline_rounded), title: Text('Delete'))),
              ],
            ),
          ],
        ),
        floatingActionButton: _selecting
            ? null
            : FloatingActionButton.extended(
                onPressed: () => _showAddSheet(place, idx),
                icon: const Icon(Icons.add_rounded),
                label: const Text('Add'),
              ),
        bottomNavigationBar: _selecting
            ? SelectionActionBar(
                count: _selected.length,
                onCancel: () => setState(_selected.clear),
                actions: [
                  (Icons.drive_file_move_rounded, 'Move', () => _moveSelected()),
                  (Icons.remove_circle_outline_rounded, 'Remove', () => _removeSelected()),
                ],
              )
            : null,
        body: CustomScrollView(slivers: [
          SliverPadding(
            padding: EdgeInsets.fromLTRB(h, 0, h, AppSpacing.md),
            sliver: SliverToBoxAdapter(
              child: PlaceHeader(
                icon: icon,
                accent: accent,
                title: name,
                kindLabel: kindLabel,
                breadcrumb: crumbs,
                itemCount: items.length,
                childCount: childCount,
                childLabel: childLabel,
                capacity: capacity,
                notes: notes,
                badges: badges,
              ),
            ),
          ),
          if (childCards.isNotEmpty) ...[
            SliverPadding(
              padding: EdgeInsets.symmetric(horizontal: h),
              sliver: SliverToBoxAdapter(child: SectionHeader(title: widget.type == 'home' ? 'Rooms' : 'Inside')),
            ),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(h, 0, h, AppSpacing.md),
              sliver: SliverList.separated(
                itemCount: childCards.length,
                separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.sm),
                itemBuilder: (_, i) => childCards[i],
              ),
            ),
          ],
          SliverPadding(
            padding: EdgeInsets.symmetric(horizontal: h),
            sliver: SliverToBoxAdapter(
              child: Row(children: [
                Expanded(child: Text('Items here', style: context.text.titleLarge)),
                if (widget.type != 'location' || childCount > 0)
                  FilterChip(
                    label: const Text('Include nested'),
                    selected: _nested,
                    labelStyle: context.text.labelMedium?.copyWith(color: _nested ? c.onPrimary : c.textPrimary),
                    onSelected: (v) => setState(() => _nested = v),
                  ),
              ]),
            ),
          ),
          if (items.isEmpty)
            SliverToBoxAdapter(
              child: EmptyStateWidget(
                compact: true,
                illustration: 'assets/illustrations/empty_box.svg',
                title: 'Nothing stored here yet',
                message: 'Add a new item or move existing ones into $name.',
                actionLabel: 'Add item here',
                onAction: () => context.push(_newItemRoute(place)),
              ),
            )
          else
            SliverPadding(
              padding: EdgeInsets.symmetric(horizontal: h - 8),
              sliver: SliverList.builder(
                itemCount: items.length,
                itemBuilder: (_, i) {
                  final v = items[i];
                  return ItemListTile(
                    view: v,
                    selectionMode: _selecting,
                    selected: _selected.contains(v.id),
                    onTap: () => _selecting ? _toggle(v.id) : context.push(Routes.item(v.id)),
                    onLongPress: () => _toggle(v.id),
                  );
                },
              ),
            ),
          const SliverToBoxAdapter(child: SizedBox(height: 120)),
        ]),
      ),
    );
  }

  Widget _spotCard(StorageLocation s, Catalog catalog, LocationIndex idx) => SpotCard(
        spot: s,
        itemCount: catalog.countInSpot(s.id),
        childCount: idx.childrenOf(roomId: s.roomId, parentId: s.id).length,
        onTap: () => context.push(Routes.spotDetail(s.id)),
      );

  void _toggle(String id) => setState(() => _selected.contains(id) ? _selected.remove(id) : _selected.add(id));

  Future<void> _moveSelected() async {
    final ids = _selected.toList();
    final p = await pickLocation(context, title: 'Move ${ids.length} items to…', allowUnassigned: true);
    if (p == null || !mounted) return;
    final ok = await runGuarded(context, () => ref.read(itemRepositoryProvider).move(ids, p), success: '${ids.length} items moved');
    if (ok && mounted) setState(_selected.clear);
  }

  Future<void> _removeSelected() async {
    final ids = _selected.toList();
    final ok = await ConfirmationDialog.show(
      context,
      title: 'Remove ${ids.length} items from here?',
      message: 'They stay in your inventory as unassigned items, so you can give them a new spot later.',
      confirmLabel: 'Remove',
    );
    if (!ok || !mounted) return;
    final done = await runGuarded(context, () => ref.read(itemRepositoryProvider).move(ids, const ItemPlace.none()), success: 'Removed from this location');
    if (done && mounted) setState(_selected.clear);
  }
}
