import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router/routes.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_dimens.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/errors/failure.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/app_buttons.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_feedback.dart';
import '../../../../core/widgets/app_text_field.dart';
import '../../../../core/widgets/location_path_text.dart';
import '../../../../core/widgets/state_widgets.dart';
import '../../../items/data/catalog_provider.dart';
import '../../../items/data/item_repository.dart';
import '../../../items/domain/catalog.dart';
import '../../../items/presentation/widgets/item_picker.dart';
import '../../../items/presentation/widgets/item_widgets.dart';
import '../../../locations/data/location_repository.dart';
import '../../../locations/domain/location_index.dart';
import '../../../locations/presentation/widgets/location_picker.dart';
import '../../data/moving_repository.dart';

class MovingBoxesTab extends ConsumerStatefulWidget {
  const MovingBoxesTab({super.key, required this.catalog});
  final Catalog catalog;

  @override
  ConsumerState<MovingBoxesTab> createState() => _MovingBoxesTabState();
}

class _MovingBoxesTabState extends ConsumerState<MovingBoxesTab> {
  String _filter = 'all';

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final catalog = widget.catalog;
    final boxes = catalog.locations.spots.where((s) => s.movingStatus != null).toList();
    final shown = boxes.where((b) => switch (_filter) {
          'fragile' => b.fragile,
          'all' => true,
          _ => b.movingStatus == _filter,
        }).toList();
    final packed = boxes.where((b) => b.movingStatus != MovingStatus.packing).length;
    final h = AppSpacing.screen(context);

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'moving-add',
        onPressed: () => showAppSheet<void>(context, title: 'New moving box', builder: (_) => const _NewMovingBoxForm()),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Moving box'),
      ),
      body: boxes.isEmpty
          ? EmptyStateWidget(
              illustration: 'assets/illustrations/empty_box.svg',
              title: 'Start packing',
              message: 'Create moving boxes, put items in them and print QR labels. Track what’s packed, fragile and where each box goes.',
              actionLabel: 'Create first box',
              onAction: () => showAppSheet<void>(context, title: 'New moving box', builder: (_) => const _NewMovingBoxForm()),
            )
          : ListView(
              padding: EdgeInsets.fromLTRB(h, AppSpacing.md, h, 120),
              children: [
                AppCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Text('Packing progress', style: context.text.titleSmall),
                      const Spacer(),
                      Text('$packed / ${boxes.length} packed', style: context.text.labelMedium),
                    ]),
                    const SizedBox(height: AppSpacing.sm),
                    ClipRRect(
                      borderRadius: AppRadius.pillAll,
                      child: LinearProgressIndicator(value: boxes.isEmpty ? 0 : packed / boxes.length, minHeight: 8),
                    ),
                  ]),
                ),
                const SizedBox(height: AppSpacing.md),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(children: [
                    for (final (k, l) in const [('all', 'All'), ('packing', 'Packing'), ('packed', 'Packed'), ('unpacked', 'Unpacked'), ('fragile', 'Fragile')])
                      Padding(
                        padding: const EdgeInsets.only(right: AppSpacing.xs),
                        child: ChoiceChip(
                          label: Text(l),
                          selected: _filter == k,
                          labelStyle: context.text.labelMedium?.copyWith(color: _filter == k ? c.onPrimary : c.textPrimary),
                          onSelected: (_) => setState(() => _filter = k),
                        ),
                      ),
                  ]),
                ),
                const SizedBox(height: AppSpacing.sm),
                if (shown.isEmpty)
                  const EmptyStateWidget(compact: true, icon: Icons.filter_alt_off_rounded, title: 'No boxes here', message: 'Try another filter.')
                else
                  for (final b in shown) ...[MovingBoxCard(box: b, catalog: catalog), const SizedBox(height: AppSpacing.sm)],
              ],
            ),
    );
  }
}

class MovingBoxCard extends ConsumerWidget {
  const MovingBoxCard({super.key, required this.box, required this.catalog});
  final StorageLocation box;
  final Catalog catalog;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final idx = catalog.locations;
    final items = catalog.itemsInSpot(box.id, includeNested: true);
    final status = box.movingStatus;
    final repo = ref.read(locationRepositoryProvider);
    final color = switch (status) {
      MovingStatus.packed => c.info,
      MovingStatus.unpacked => c.success,
      _ => c.warning,
    };
    return AppCard(
      onTap: () => context.push(Routes.spotDetail(box.id)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          IconTile.tinted(Icons.inventory_2_rounded, color, size: 44),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(box.name, style: context.text.titleMedium),
              LocationPathText(segments: idx.pathFor(ItemPlace(homeId: box.homeId, roomId: box.roomId))),
            ]),
          ),
          IconButton(tooltip: 'QR label', icon: Icon(Icons.qr_code_2_rounded, color: c.primary), onPressed: () => context.push(Routes.qrCode('location', box.id))),
        ]),
        const SizedBox(height: AppSpacing.sm),
        Wrap(spacing: 6, runSpacing: 6, children: [
          StatusPill(label: MovingStatus.label(status), color: color, background: color.withValues(alpha: 0.14)),
          if (box.fragile) StatusPill.warning(context, 'Fragile', icon: Icons.warning_amber_rounded),
          if (box.destination != null) StatusPill(label: '→ ${box.destination}', icon: Icons.local_shipping_rounded),
          StatusPill(label: Fmt.plural(items.length, 'item'), background: c.surfaceMuted, color: c.textSecondaryStrong),
        ]),
        if (items.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.sm),
          SizedBox(
            height: 36,
            child: Row(children: [for (final v in items.take(6)) Padding(padding: const EdgeInsets.only(right: 6), child: ItemThumb(view: v, size: 36, radius: 9))]),
          ),
        ],
        const SizedBox(height: AppSpacing.sm),
        Row(children: [
          Expanded(
            child: TonalButton(
              compact: true,
              label: 'Add items',
              icon: Icons.playlist_add_rounded,
              onPressed: () async {
                final ids = await pickItems(context, title: 'Pack into ${box.name}', filter: (v) => v.item.storageLocationId != box.id);
                if (ids == null || ids.isEmpty || !context.mounted) return;
                await runGuarded(context, () => ref.read(itemRepositoryProvider).move(ids, idx.placeOfSpot(box.id)), success: '${Fmt.plural(ids.length, 'item')} packed');
              },
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: PrimaryButton(
              compact: true,
              label: status == MovingStatus.unpacked ? 'Unpacked ✓' : 'Mark ${MovingStatus.label(MovingStatus.next(status)).toLowerCase()}',
              onPressed: status == MovingStatus.unpacked ? null : () => runGuarded(context, () => repo.setMovingStatus(box.id, MovingStatus.next(status))),
            ),
          ),
          PopupMenuButton<String>(
            tooltip: 'More',
            onSelected: (v) async {
              switch (v) {
                case 'fragile':
                  await runGuarded(context, () => repo.setMovingStatus(box.id, status, fragile: !box.fragile));
                case 'destination':
                  final d = await promptText(context, title: 'Destination room', initial: box.destination, label: 'e.g. New kitchen');
                  if (d != null && context.mounted) await runGuarded(context, () => repo.setMovingStatus(box.id, status, destination: d));
                case 'packing':
                  await runGuarded(context, () => repo.setMovingStatus(box.id, MovingStatus.packing));
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(value: 'fragile', child: Text(box.fragile ? 'Not fragile' : 'Mark fragile')),
              const PopupMenuItem(value: 'destination', child: Text('Set destination room')),
              if (status != MovingStatus.packing) const PopupMenuItem(value: 'packing', child: Text('Back to packing')),
            ],
          ),
        ]),
      ]),
    );
  }
}

class _NewMovingBoxForm extends ConsumerStatefulWidget {
  const _NewMovingBoxForm();

  @override
  ConsumerState<_NewMovingBoxForm> createState() => _NewMovingBoxFormState();
}

class _NewMovingBoxFormState extends ConsumerState<_NewMovingBoxForm> {
  final _name = TextEditingController();
  final _destination = TextEditingController();
  ItemPlace _place = const ItemPlace.none();
  bool _fragile = false;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final n = ref.read(locationIndexProvider).spots.where((s) => s.movingStatus != null).length + 1;
    _name.text = 'Box ${n.toString().padLeft(2, '0')}';
  }

  @override
  void dispose() {
    _name.dispose();
    _destination.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_place.roomId == null) {
      setState(() => _error = 'Choose which room the box is in now.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(locationRepositoryProvider).createSpot(
            roomId: _place.roomId!,
            parentId: _place.spotId,
            name: _name.text,
            kind: 'box',
            fragile: _fragile,
            destination: _destination.text,
            movingStatus: MovingStatus.packing,
          );
      if (!mounted) return;
      AppFeedback.success(context, 'Moving box created');
      Navigator.pop(context);
    } catch (e) {
      setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        AppTextField(label: 'Box name', controller: _name, requiredField: true),
        const SizedBox(height: AppSpacing.md),
        PlaceField(label: 'Where is it now?', place: _place, allowUnassigned: false, onChanged: (p) => setState(() => _place = p)),
        const SizedBox(height: AppSpacing.md),
        AppTextField(label: 'Destination room', controller: _destination, hint: 'e.g. New bedroom', prefixIcon: Icons.local_shipping_outlined),
        SwitchListTile(contentPadding: EdgeInsets.zero, value: _fragile, onChanged: (v) => setState(() => _fragile = v), title: const Text('Fragile')),
        if (_error != null) Text(_error!, style: context.text.bodySmall?.copyWith(color: context.colors.errorStrong)),
        const SizedBox(height: AppSpacing.md),
        PrimaryButton(label: 'Create box', isLoading: _saving, onPressed: _save),
      ]);
}
