import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_dimens.dart';
import '../../../../app/theme/app_effects.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_icons.dart';
import '../../../items/domain/catalog.dart';
import '../../../items/presentation/widgets/item_widgets.dart';
import '../../domain/location_index.dart';

Color roomColor(BuildContext context, Room r) => r.color == null ? context.colors.primary : Color(r.color!);

/// Room tile for 2-column grids: tinted icon, counts and a photo mosaic.
class RoomCard extends StatelessWidget {
  const RoomCard({super.key, required this.room, required this.items, required this.containerCount, required this.onTap, this.onLongPress});
  final Room room;
  final List<ItemView> items;
  final int containerCount;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final accent = roomColor(context, room);
    final thumbs = (items.where((v) => v.cover != null).toList()..sort((a, b) => b.item.createdAt.compareTo(a.item.createdAt))).take(3).toList();
    return AppCard(
      onTap: onTap,
      onLongPress: onLongPress,
      padding: const EdgeInsets.all(AppSpacing.sm),
      semanticLabel: '${room.name}, ${Fmt.plural(items.length, 'item')}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            IconTile.tinted(AppIcons.of(room.icon), accent, size: 40),
            const Spacer(),
            Icon(Icons.chevron_right_rounded, color: context.colors.textSecondary),
          ]),
          const SizedBox(height: AppSpacing.sm),
          Text(room.name, style: context.text.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 2),
          Text('${Fmt.plural(items.length, 'item')} · ${Fmt.plural(containerCount, 'spot')}', style: context.text.bodySmall, maxLines: 1),
          const SizedBox(height: AppSpacing.sm),
          SizedBox(
            height: 34,
            child: thumbs.isEmpty
                ? Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      height: 6,
                      width: 48,
                      decoration: BoxDecoration(color: accent.withValues(alpha: 0.25), borderRadius: AppRadius.pillAll),
                    ),
                  )
                : Stack(children: [
                    for (var i = 0; i < thumbs.length; i++)
                      Positioned(
                        left: i * 24.0,
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: AppRadius.smAll,
                            border: Border.all(color: context.colors.surface, width: 2),
                          ),
                          child: ItemThumb(view: thumbs[i], size: 32, radius: 10),
                        ),
                      ),
                  ]),
          ),
        ],
      ),
    );
  }
}

/// Large card for a home/property.
class HomeCard extends StatelessWidget {
  const HomeCard({super.key, required this.home, required this.roomCount, required this.itemCount, required this.onTap, this.trailing});
  final Home home;
  final int roomCount;
  final int itemCount;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AppCard(
      onTap: onTap,
      semanticLabel: '${home.name}, ${Fmt.plural(roomCount, 'room')}, ${Fmt.plural(itemCount, 'item')}',
      child: Row(children: [
        Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: [c.primary, c.primaryDark], begin: Alignment.topLeft, end: Alignment.bottomRight),
            borderRadius: AppRadius.mdAll,
          ),
          child: Icon(AppIcons.of(home.icon), color: c.onPrimary, size: 28),
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Flexible(child: Text(home.name, style: context.text.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis)),
              if (home.householdId != null) ...[const SizedBox(width: 6), StatusPill.info(context, 'Shared', icon: Icons.group_rounded)],
            ]),
            if (home.address != null) Text(home.address!, style: context.text.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
            const SizedBox(height: 2),
            Text('${Fmt.plural(roomCount, 'room')} · ${Fmt.plural(itemCount, 'item')}', style: context.text.bodySmall),
          ]),
        ),
        trailing ?? Icon(Icons.chevron_right_rounded, color: c.textSecondary),
      ]),
    );
  }
}

/// Horizontal capacity indicator (items / capacity).
class CapacityBar extends StatelessWidget {
  const CapacityBar({super.key, required this.count, required this.capacity, this.showLabel = true});
  final int count;
  final int capacity;
  final bool showLabel;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final ratio = capacity <= 0 ? 0.0 : count / capacity;
    final color = ratio >= 1 ? c.error : (ratio >= 0.8 ? c.warning : c.success);
    return Semantics(
      label: '$count of $capacity capacity used',
      excludeSemantics: true,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        ClipRRect(
          borderRadius: AppRadius.pillAll,
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: ratio.clamp(0, 1)),
            duration: AppMotion.of(context, AppMotion.slow),
            curve: AppMotion.enter,
            builder: (_, v, _) => LinearProgressIndicator(value: v, minHeight: 6, color: color, backgroundColor: c.surfaceMuted),
          ),
        ),
        if (showLabel) ...[
          const SizedBox(height: 4),
          Text(
            ratio >= 1 ? 'Full · $count / $capacity' : '$count / $capacity used',
            style: context.text.labelSmall?.copyWith(color: ratio >= 1 ? c.errorStrong : null),
          ),
        ],
      ]),
    );
  }
}

/// Row card for a container (cupboard, drawer, box…).
class SpotCard extends StatelessWidget {
  const SpotCard({super.key, required this.spot, required this.itemCount, required this.childCount, required this.onTap, this.onLongPress, this.trailing});
  final StorageLocation spot;
  final int itemCount;
  final int childCount;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final meta = [
      SpotKinds.label(spot.kind),
      Fmt.plural(itemCount, 'item'),
      if (childCount > 0) Fmt.plural(childCount, 'inner spot'),
    ].join(' · ');
    return AppCard(
      onTap: onTap,
      onLongPress: onLongPress,
      padding: const EdgeInsets.all(AppSpacing.sm),
      semanticLabel: '${spot.name}, $meta',
      child: Row(children: [
        IconTile(icon: AppIcons.of(spot.kind), size: 44),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Flexible(child: Text(spot.name, style: context.text.titleSmall, maxLines: 1, overflow: TextOverflow.ellipsis)),
              if (spot.fragile) ...[const SizedBox(width: 6), StatusPill.warning(context, 'Fragile')],
            ]),
            const SizedBox(height: 2),
            Text(meta, style: context.text.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
            if (spot.capacity != null) ...[const SizedBox(height: 6), CapacityBar(count: itemCount, capacity: spot.capacity!, showLabel: false)],
          ]),
        ),
        trailing ?? Icon(Icons.chevron_right_rounded, color: c.textSecondary),
      ]),
    );
  }
}

/// Tappable breadcrumb of a location path.
class PlaceBreadcrumb extends StatelessWidget {
  const PlaceBreadcrumb({super.key, required this.segments});
  final List<(String, VoidCallback?)> segments;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (var i = 0; i < segments.length; i++) ...[
          if (i > 0) Icon(Icons.chevron_right_rounded, size: 16, color: c.textSecondary),
          InkWell(
            borderRadius: AppRadius.xsAll,
            onTap: segments[i].$2,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
              child: Text(
                segments[i].$1,
                style: context.text.labelMedium?.copyWith(
                  color: segments[i].$2 == null ? c.textPrimary : c.primary,
                  fontWeight: segments[i].$2 == null ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}
