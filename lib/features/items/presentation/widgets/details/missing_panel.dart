import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../../app/router/routes.dart';
import '../../../../../app/theme/app_colors.dart';
import '../../../../../app/theme/app_dimens.dart';
import '../../../../../core/data/history_writer.dart';
import '../../../../../core/utils/formatters.dart';
import '../../../../../core/widgets/app_buttons.dart';
import '../../../../../core/widgets/app_feedback.dart';
import '../../../../../core/widgets/app_icons.dart';
import '../../../../history/data/history_providers.dart';
import '../../../../locations/presentation/widgets/location_picker.dart';
import '../../../data/catalog_provider.dart';
import '../../../data/item_repository.dart';
import '../../../domain/catalog.dart';

/// Missing-item recovery: last known spot, previous places, nearby containers.
/// Only shows stored information — it never claims the item was detected.
class MissingPanel extends ConsumerWidget {
  const MissingPanel({super.key, required this.view});
  final ItemView view;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final idx = ref.watch(locationIndexProvider);
    final history = ref.watch(itemHistoryProvider(view.id)).value ?? const [];
    final previous = history
        .where((e) => e.event == HistoryEvents.moved && e.fromPath != null && e.fromPath != 'Unassigned')
        .map((e) => e.fromPath!)
        .where((p) => p != view.pathText)
        .toSet()
        .take(3)
        .toList();
    final roomId = view.item.roomId;
    final nearby = roomId == null
        ? const []
        : idx.spotsOfRoom(roomId).where((s) => s.id != view.item.storageLocationId).take(4).toList();

    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.md),
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: c.warningContainer,
        borderRadius: AppRadius.lgAll,
        border: Border.all(color: c.warning.withValues(alpha: 0.5)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(Icons.travel_explore_rounded, color: c.onWarningContainer),
          const SizedBox(width: AppSpacing.xs),
          Expanded(child: Text('Missing since ${Fmt.date(view.item.missingSince)}', style: context.text.titleMedium?.copyWith(color: c.onWarningContainer))),
        ]),
        const SizedBox(height: AppSpacing.sm),
        _Hint(icon: Icons.place_rounded, title: 'Last known location', value: view.isAssigned ? view.pathText : 'No location saved', updated: Fmt.relative(view.item.updatedAt)),
        if (previous.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.sm),
          Text('It was previously in', style: context.text.labelMedium?.copyWith(color: c.onWarningContainer)),
          for (final p in previous) Padding(padding: const EdgeInsets.only(top: 4), child: Text('• $p', style: context.text.bodyMedium)),
        ],
        if (nearby.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.sm),
          Text('Also check nearby', style: context.text.labelMedium?.copyWith(color: c.onWarningContainer)),
          const SizedBox(height: 4),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final s in nearby)
              ActionChip(
                avatar: Icon(AppIcons.of(s.kind), size: 16),
                label: Text(s.name),
                onPressed: () => context.push(Routes.spotDetail(s.id)),
              ),
          ]),
        ],
        const SizedBox(height: AppSpacing.md),
        Row(children: [
          Expanded(
            child: PrimaryButton(
              compact: true,
              label: 'I found it',
              icon: Icons.check_rounded,
              onPressed: () => runGuarded(context, () => ref.read(itemRepositoryProvider).markFound(view.id), success: 'Great — marked as found'),
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: SecondaryButton(
              compact: true,
              label: 'Found elsewhere',
              onPressed: () async {
                final p = await pickLocation(context, title: 'Where did you find it?');
                if (p == null || !context.mounted) return;
                await runGuarded(context, () => ref.read(itemRepositoryProvider).markFound(view.id, at: p), success: 'Marked as found and moved');
              },
            ),
          ),
        ]),
      ]),
    );
  }
}

class _Hint extends StatelessWidget {
  const _Hint({required this.icon, required this.title, required this.value, required this.updated});
  final IconData icon;
  final String title;
  final String value;
  final String updated;

  @override
  Widget build(BuildContext context) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, size: 18, color: context.colors.onWarningContainer),
        const SizedBox(width: 8),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: context.text.labelSmall),
            Text(value, style: context.text.titleSmall),
            Text('Last updated $updated', style: context.text.bodySmall),
          ]),
        ),
      ]);
}
