import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_dimens.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/app_buttons.dart';
import '../../../../core/widgets/app_card.dart';
import 'location_cards.dart';

/// Hero header for home/room/container detail pages.
class PlaceHeader extends StatelessWidget {
  const PlaceHeader({
    super.key,
    required this.icon,
    required this.accent,
    required this.title,
    required this.kindLabel,
    required this.breadcrumb,
    required this.itemCount,
    required this.childCount,
    required this.childLabel,
    this.capacity,
    this.notes,
    this.badges = const [],
  });

  final IconData icon;
  final Color accent;
  final String title;
  final String kindLabel;
  final List<(String, VoidCallback?)> breadcrumb;
  final int itemCount;
  final int childCount;
  final String childLabel;
  final int? capacity;
  final String? notes;
  final List<Widget> badges;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (breadcrumb.length > 1) PlaceBreadcrumb(segments: breadcrumb),
      const SizedBox(height: AppSpacing.xs),
      Row(children: [
        Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(color: accent.withValues(alpha: context.isDark ? 0.24 : 0.14), borderRadius: AppRadius.lgAll),
          child: Icon(icon, color: accent, size: 32),
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(kindLabel.toUpperCase(), style: context.text.labelSmall?.copyWith(letterSpacing: 1, color: accent)),
            Text(title, style: context.text.headlineSmall, maxLines: 2, overflow: TextOverflow.ellipsis),
            if (badges.isNotEmpty) ...[const SizedBox(height: 4), Wrap(spacing: 6, runSpacing: 4, children: badges)],
          ]),
        ),
      ]),
      const SizedBox(height: AppSpacing.md),
      Row(children: [
        Expanded(child: _Stat(value: '$itemCount', label: itemCount == 1 ? 'Item' : 'Items')),
        const SizedBox(width: AppSpacing.sm),
        Expanded(child: _Stat(value: '$childCount', label: childLabel)),
        if (capacity != null) ...[
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: AppCard(
              padding: const EdgeInsets.all(AppSpacing.sm),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Capacity', style: context.text.labelSmall),
                const SizedBox(height: 6),
                CapacityBar(count: itemCount, capacity: capacity!),
              ]),
            ),
          ),
        ],
      ]),
      if (notes != null && notes!.isNotEmpty) ...[
        const SizedBox(height: AppSpacing.sm),
        AppCard(
          padding: const EdgeInsets.all(AppSpacing.sm),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(Icons.sticky_note_2_outlined, size: 18, color: c.textSecondary),
            const SizedBox(width: AppSpacing.xs),
            Expanded(child: Text(notes!, style: context.text.bodyMedium)),
          ]),
        ),
      ],
    ]);
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label});
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) => AppCard(
        padding: const EdgeInsets.all(AppSpacing.sm),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(value, style: context.text.titleLarge),
          Text(label, style: context.text.labelSmall),
        ]),
      );
}

/// Bottom bar shown while items are multi-selected.
class SelectionActionBar extends StatelessWidget {
  const SelectionActionBar({super.key, required this.count, required this.onCancel, required this.actions});
  final int count;
  final VoidCallback onCancel;
  final List<(IconData, String, VoidCallback)> actions;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      decoration: BoxDecoration(color: c.surface, border: Border(top: BorderSide(color: c.border))),
      padding: EdgeInsets.fromLTRB(AppSpacing.sm, AppSpacing.xs, AppSpacing.sm, AppSpacing.xs + MediaQuery.paddingOf(context).bottom),
      child: Row(children: [
        IconButton(tooltip: 'Cancel selection', icon: const Icon(Icons.close_rounded), onPressed: onCancel),
        Expanded(child: Text('${Fmt.plural(count, 'item')} selected', style: context.text.titleSmall)),
        for (final (icon, label, onTap) in actions)
          Padding(
            padding: const EdgeInsets.only(left: 4),
            child: TonalButton(label: label, icon: icon, onPressed: count == 0 ? null : onTap, expanded: false, compact: true),
          ),
      ]),
    );
  }
}
