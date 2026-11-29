import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_dimens.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/state_widgets.dart';
import '../../../items/domain/catalog.dart';
import '../../data/moving_repository.dart';

class MovingSummaryTab extends ConsumerWidget {
  const MovingSummaryTab({super.key, required this.catalog});
  final Catalog catalog;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final boxes = catalog.locations.spots.where((s) => s.movingStatus != null).toList();
    if (boxes.isEmpty) {
      return const EmptyStateWidget(icon: Icons.insights_rounded, title: 'No moving boxes yet', message: 'Your packing summary appears here.');
    }
    int count(String s) => boxes.where((b) => b.movingStatus == s).length;
    final itemsTotal = boxes.fold<int>(0, (n, b) => n + catalog.itemsInSpot(b.id, includeNested: true).length);
    final byDestination = groupBy(boxes, (b) => b.destination?.trim().isNotEmpty == true ? b.destination!.trim() : 'No destination set');
    final tasks = ref.watch(movingTasksProvider).value ?? const [];
    final h = AppSpacing.screen(context);

    Widget stat(String label, int value, Color color, IconData icon) => Expanded(
          child: AppCard(
            padding: const EdgeInsets.all(AppSpacing.sm),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(icon, color: color),
              const SizedBox(height: AppSpacing.xs),
              Text('$value', style: context.text.headlineSmall),
              Text(label, style: context.text.labelSmall),
            ]),
          ),
        );

    return ListView(
      padding: EdgeInsets.fromLTRB(h, AppSpacing.md, h, AppSpacing.xxl),
      children: [
        Row(children: [
          stat('Packing', count(MovingStatus.packing), c.warning, Icons.inventory_2_outlined),
          const SizedBox(width: AppSpacing.sm),
          stat('Packed', count(MovingStatus.packed), c.info, Icons.inventory_2_rounded),
          const SizedBox(width: AppSpacing.sm),
          stat('Unpacked', count(MovingStatus.unpacked), c.success, Icons.check_circle_rounded),
        ]),
        const SizedBox(height: AppSpacing.sm),
        Row(children: [
          stat('Fragile', boxes.where((b) => b.fragile).length, c.error, Icons.warning_amber_rounded),
          const SizedBox(width: AppSpacing.sm),
          stat('Items packed', itemsTotal, c.primary, Icons.category_rounded),
          const SizedBox(width: AppSpacing.sm),
          stat('Tasks done', tasks.where((t) => t.isDone).length, c.primary, Icons.checklist_rounded),
        ]),
        const SizedBox(height: AppSpacing.lg),
        const SectionHeader(title: 'By destination room'),
        for (final e in byDestination.entries.sortedBy((e) => e.key)) ...[
          AppCard(
            padding: const EdgeInsets.all(AppSpacing.sm),
            child: Row(children: [
              const IconTile(icon: Icons.local_shipping_rounded, size: 40),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(e.key, style: context.text.titleSmall),
                  Text(
                    '${Fmt.plural(e.value.length, 'box', 'boxes')} · ${Fmt.plural(e.value.fold<int>(0, (n, b) => n + catalog.itemsInSpot(b.id, includeNested: true).length), 'item')}',
                    style: context.text.bodySmall,
                  ),
                ]),
              ),
              Text('${e.value.where((b) => b.movingStatus == MovingStatus.unpacked).length}/${e.value.length} unpacked', style: context.text.labelSmall),
            ]),
          ),
          const SizedBox(height: AppSpacing.xs),
        ],
      ],
    );
  }
}
