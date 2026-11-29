import 'package:flutter/material.dart';

import '../../../../../app/theme/app_colors.dart';
import '../../../../../app/theme/app_dimens.dart';
import '../../../../locations/domain/location_index.dart';
import '../../../../recommendations/domain/place_suggestions.dart';
import '../../../domain/catalog.dart';

/// "Suggested" storage places based on the user's own inventory.
class PlaceSuggestionsRow extends StatelessWidget {
  const PlaceSuggestionsRow({
    super.key,
    required this.catalog,
    required this.categoryId,
    required this.name,
    required this.current,
    required this.onPick,
  });

  final Catalog catalog;
  final String? categoryId;
  final String name;
  final ItemPlace current;
  final ValueChanged<ItemPlace> onPick;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final list = suggestPlacesFor(catalog, categoryId: categoryId, name: name).where((s) => s.place != current).toList();
    if (list.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Icon(Icons.auto_awesome_rounded, size: 16, color: c.warning),
        const SizedBox(width: 6),
        Text('Suggested', style: context.text.labelMedium),
      ]),
      const SizedBox(height: AppSpacing.xs),
      for (final s in list)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Material(
            color: c.secondary.withValues(alpha: 0.45),
            borderRadius: AppRadius.mdAll,
            child: InkWell(
              borderRadius: AppRadius.mdAll,
              onTap: () => onPick(s.place),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                child: Row(children: [
                  Icon(Icons.place_rounded, size: 18, color: c.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(s.path.join(' → '), style: context.text.titleSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
                      Text(s.reason, style: context.text.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
                    ]),
                  ),
                  Text('Use', style: context.text.labelMedium?.copyWith(color: c.primary)),
                ]),
              ),
            ),
          ),
        ),
    ]);
  }
}
