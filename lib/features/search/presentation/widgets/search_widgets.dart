import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_dimens.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_icons.dart';
import '../../../../core/widgets/location_path_text.dart';
import '../../domain/search_engine.dart';

/// Row for a matching room / container / home.
class PlaceResultTile extends StatelessWidget {
  const PlaceResultTile({super.key, required this.match, required this.itemCount, required this.onTap});
  final PlaceMatch match;
  final int itemCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      button: true,
      label: '${match.path.join(', ')}, $itemCount items',
      excludeSemantics: true,
      child: InkWell(
        borderRadius: AppRadius.mdAll,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
          child: Row(children: [
            IconTile(icon: AppIcons.of(match.kind), size: 48),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(match.path.last, style: context.text.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 4),
                LocationPathText(segments: match.path, showIcon: false),
              ]),
            ),
            StatusPill(label: '$itemCount', dense: true),
            Icon(Icons.chevron_right_rounded, color: c.textSecondary),
          ]),
        ),
      ),
    );
  }
}

/// Banner shown when a query is scoped to a place ("Everything in Garage").
class ScopeBanner extends StatelessWidget {
  const ScopeBanner({super.key, required this.scope, required this.count, required this.onOpen});
  final PlaceMatch scope;
  final int count;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AppCard(
      color: c.secondary,
      onTap: onOpen,
      child: Row(children: [
        Icon(AppIcons.of(scope.kind), color: c.onSecondary),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Everything in ${scope.path.last}', style: context.text.titleSmall?.copyWith(color: c.onSecondary)),
            Text('$count ${count == 1 ? 'item' : 'items'} · ${scope.path.join(' → ')}',
                style: context.text.bodySmall?.copyWith(color: c.onSecondary), maxLines: 1, overflow: TextOverflow.ellipsis),
          ]),
        ),
        Text('Open', style: context.text.labelLarge?.copyWith(color: c.onSecondary)),
      ]),
    );
  }
}

/// Small header label inside result lists.
class ResultHeader extends StatelessWidget {
  const ResultHeader(this.label, {super.key, this.count});
  final String label;
  final int? count;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, AppSpacing.md, 4, AppSpacing.xs),
        child: Text(count == null ? label.toUpperCase() : '${label.toUpperCase()} · $count',
            style: context.text.labelSmall?.copyWith(letterSpacing: 0.8)),
      );
}
