import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_dimens.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/app_buttons.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_icons.dart';
import '../../../../core/widgets/location_path_text.dart';
import '../../../locations/presentation/widgets/location_picker.dart';
import '../../data/catalog_provider.dart';
import '../state/items_filter.dart';

/// Filter sheet for My Items. Returns the new filter or null.
Future<ItemsFilter?> showItemsFilterSheet(BuildContext context, ItemsFilter current) {
  return showModalBottomSheet<ItemsFilter>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => FractionallySizedBox(heightFactor: 0.85, child: _FilterSheet(initial: current)),
  );
}

class _FilterSheet extends ConsumerStatefulWidget {
  const _FilterSheet({required this.initial});
  final ItemsFilter initial;

  @override
  ConsumerState<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends ConsumerState<_FilterSheet> {
  late ItemsFilter f = widget.initial;

  @override
  Widget build(BuildContext context) {
    final catalog = ref.watch(catalogValueProvider);
    final c = context.colors;
    final h = AppSpacing.screen(context);
    final usedCats = catalog.categories.where((cat) => catalog.active.any((v) => v.item.categoryId == cat.id)).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.symmetric(horizontal: h),
          child: Row(children: [
            Expanded(child: Text('Filters', style: context.text.titleLarge)),
            TextButton(onPressed: () => setState(() => f = f.clearSheet()), child: const Text('Reset')),
          ]),
        ),
        Expanded(
          child: ListView(
            padding: EdgeInsets.fromLTRB(h, AppSpacing.xs, h, AppSpacing.lg),
            children: [
              Text('Category', style: context.text.titleSmall),
              const SizedBox(height: AppSpacing.xs),
              if (usedCats.isEmpty) Text('No categories in use yet.', style: context.text.bodySmall),
              Wrap(spacing: AppSpacing.xs, runSpacing: AppSpacing.xs, children: [
                for (final cat in usedCats)
                  FilterChip(
                    avatar: Icon(AppIcons.of(cat.icon), size: 16, color: f.categoryIds.contains(cat.id) ? c.onPrimary : Color(cat.color)),
                    label: Text(cat.name),
                    selected: f.categoryIds.contains(cat.id),
                    labelStyle: context.text.labelMedium?.copyWith(color: f.categoryIds.contains(cat.id) ? c.onPrimary : c.textPrimary),
                    onSelected: (sel) => setState(() {
                      final s = {...f.categoryIds};
                      sel ? s.add(cat.id) : s.remove(cat.id);
                      f = f.copyWith(categoryIds: s);
                    }),
                  ),
              ]),
              const SizedBox(height: AppSpacing.lg),
              Text('Location', style: context.text.titleSmall),
              const SizedBox(height: AppSpacing.xs),
              AppCard(
                onTap: () async {
                  final p = await pickLocation(context, initial: f.place, title: 'Show items in…');
                  if (p != null && p.isAssigned) setState(() => f = f.copyWith(place: () => p));
                },
                child: Row(children: [
                  const IconTile(icon: Icons.place_rounded, size: 36),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: f.place == null
                        ? Text('Any location', style: context.text.bodyLarge?.copyWith(color: c.textSecondary))
                        : LocationPathText(segments: catalog.locations.pathFor(f.place!, withHome: true), showIcon: false, maxLines: 2),
                  ),
                  if (f.place != null)
                    IconButton(
                      tooltip: 'Clear location',
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => setState(() => f = f.copyWith(place: () => null)),
                    )
                  else
                    Icon(Icons.chevron_right_rounded, color: c.textSecondary),
                ]),
              ),
              const SizedBox(height: AppSpacing.lg),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Favorites only'),
                value: f.favoritesOnly,
                onChanged: (v) => setState(() => f = f.copyWith(favoritesOnly: v)),
              ),
              const SizedBox(height: AppSpacing.md),
              Text('Date added', style: context.text.titleSmall),
              const SizedBox(height: AppSpacing.xs),
              Wrap(spacing: AppSpacing.xs, runSpacing: AppSpacing.xs, children: [
                for (final (r, label) in const [
                  (DateRangeFilter.any, 'Any time'),
                  (DateRangeFilter.last7, 'Last 7 days'),
                  (DateRangeFilter.last30, 'Last 30 days'),
                  (DateRangeFilter.custom, 'Custom range'),
                ])
                  ChoiceChip(
                    label: Text(label),
                    selected: f.dateRange == r,
                    labelStyle: context.text.labelMedium?.copyWith(color: f.dateRange == r ? c.onPrimary : c.textPrimary),
                    onSelected: (_) async {
                      if (r != DateRangeFilter.custom) {
                        setState(() => f = f.copyWith(dateRange: r));
                        return;
                      }
                      final now = DateTime.now();
                      final range = await showDateRangePicker(context: context, firstDate: DateTime(2000), lastDate: now);
                      if (range != null) {
                        setState(() => f = f.copyWith(dateRange: r, from: () => range.start, to: () => range.end));
                      }
                    },
                  ),
              ]),
              if (f.dateRange == DateRangeFilter.custom && f.from != null)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.xs),
                  child: Text('${Fmt.date(f.from)} – ${Fmt.date(f.to)}', style: context.text.bodySmall),
                ),
            ],
          ),
        ),
        Container(
          decoration: BoxDecoration(border: Border(top: BorderSide(color: c.border))),
          padding: EdgeInsets.fromLTRB(h, AppSpacing.sm, h, AppSpacing.sm + MediaQuery.paddingOf(context).bottom),
          child: PrimaryButton(label: 'Show results', onPressed: () => Navigator.pop(context, f)),
        ),
      ],
    );
  }
}
