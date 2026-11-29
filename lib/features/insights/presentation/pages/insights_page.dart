import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router/routes.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_dimens.dart';
import '../../../../core/data/alerts.dart';
import '../../../../core/database/database_provider.dart';
import '../../../../core/services/app_settings.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_top_bar.dart';
import '../../../../core/widgets/state_widgets.dart';
import '../../../items/data/catalog_provider.dart';
import '../../../items/domain/item_draft.dart';
import '../../../items/presentation/widgets/item_widgets.dart';
import '../../domain/inventory_insights.dart';
import '../widgets/insight_charts.dart';

final _documentCountProvider = StreamProvider<int>((ref) {
  final db = ref.watch(databaseProvider);
  return (db.select(db.documents)..where((t) => t.deletedAt.isNull())).watch().map((l) => l.length);
});

class InsightsPage extends ConsumerWidget {
  const InsightsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(catalogProvider);
    final hide = ref.watch(hideValuesProvider);
    final alerts = ref.watch(alertsProvider).value ?? const <AppAlert>[];
    final docs = ref.watch(_documentCountProvider).value ?? 0;
    final c = context.colors;
    final h = AppSpacing.screen(context);

    return Scaffold(
      appBar: const AppTopBar(title: 'Insights', subtitle: 'Your inventory at a glance'),
      body: AsyncView(
        value: async,
        onRetry: () => ref.invalidate(catalogProvider),
        data: (catalog) {
          if (catalog.active.isEmpty) {
            return EmptyStateWidget(
              illustration: 'assets/illustrations/empty_box.svg',
              title: 'No insights yet',
              message: 'Add a few items and we’ll show statistics about your belongings.',
              actionLabel: 'Add item',
              onAction: () => context.push(Routes.newItem),
            );
          }
          final ins = InventoryInsights(catalog);
          final value = ins.estimatedValue;
          final upcoming = alerts.where((a) => a.severity != AlertSeverity.info).take(5).toList();
          Widget section(String title, Widget child, {String? subtitle}) => Padding(
                padding: const EdgeInsets.only(top: AppSpacing.lg),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SectionHeader(title: title, subtitle: subtitle),
                  AppCard(child: child),
                ]),
              );

          return ListView(
            padding: EdgeInsets.fromLTRB(h, AppSpacing.xs, h, AppSpacing.xxl),
            children: [
              GridView.count(
                crossAxisCount: gridColumns(context),
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: AppSpacing.sm,
                crossAxisSpacing: AppSpacing.sm,
                childAspectRatio: gridCellAspect(context, 90 + 54 * MediaQuery.textScalerOf(context).scale(1)),
                children: [
                  InsightTile(icon: Icons.inventory_2_rounded, value: '${ins.itemCount}', label: 'Items · ${ins.totalQuantity} pieces', onTap: () => context.go(Routes.items)),
                  InsightTile(
                    icon: Icons.payments_rounded,
                    accent: c.success,
                    value: hide ? '••••' : (ins.pricedCount == 0 ? '—' : Fmt.money(value, ins.currency)),
                    label: hide ? 'Value hidden' : 'Estimated value (${ins.pricedCount} priced)',
                  ),
                  InsightTile(icon: Icons.folder_special_rounded, accent: c.info, value: '$docs', label: 'Documents', onTap: () => context.push(Routes.documents)),
                  InsightTile(icon: Icons.handshake_rounded, accent: c.warning, value: '${catalog.lent.length}', label: 'Lent out', onTap: () => context.push(Routes.loans)),
                ],
              ),
              section(
                'Organization',
                Row(children: [
                  ProgressRing(value: catalog.organizedRatio, label: 'Organized'),
                  const SizedBox(width: AppSpacing.lg),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${catalog.active.length - catalog.unassigned.length} of ${catalog.active.length} items have a location',
                          style: context.text.titleSmall),
                      const SizedBox(height: 4),
                      Text('${ins.addedThisMonth.length} added this month · ${catalog.missing.length} missing', style: context.text.bodySmall),
                      if (catalog.unassigned.isNotEmpty)
                        TextButton(onPressed: () => context.push(Routes.recommendations), child: Text('Place ${catalog.unassigned.length} unassigned')),
                    ]),
                  ),
                ]),
              ),
              section('By category', HorizontalBars(data: ins.byCategory)),
              section('By room', HorizontalBars(
                data: ins.byRoom,
                onTap: (d) => d.id == null ? context.go(Routes.items) : context.push(Routes.roomDetail(d.id!)),
              )),
              section(
                'Condition',
                HorizontalBars(data: [
                  for (final cond in ItemConditions.all)
                    if ((ins.byCondition[cond] ?? 0) > 0) BarDatum(ItemConditions.label(cond), ins.byCondition[cond]!),
                ]),
              ),
              if (ins.warrantyWatch.isNotEmpty)
                section(
                  'Warranties',
                  subtitle: '${ins.expiredWarranties.length} recently expired',
                  Column(children: [
                    for (final v in ins.warrantyWatch.take(6))
                      ItemListTile(
                        view: v,
                        onTap: () => context.push(Routes.item(v.id)),
                        subtitle: Text(Fmt.due(v.item.warrantyExpiresOn!), style: context.text.bodySmall?.copyWith(
                          color: v.item.warrantyExpiresOn!.isBefore(DateTime.now()) ? c.errorStrong : c.onWarningContainer)),
                        trailing: const SizedBox.shrink(),
                      ),
                  ]),
                ),
              if (upcoming.isNotEmpty)
                section(
                  'Coming up',
                  Column(children: [
                    for (final a in upcoming)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(a.severity == AlertSeverity.overdue ? Icons.error_rounded : Icons.schedule_rounded,
                            color: a.severity == AlertSeverity.overdue ? c.errorStrong : c.warning),
                        title: Text(a.title, style: context.text.titleSmall),
                        subtitle: Text('${a.subtitle}${a.due == null ? '' : ' · ${Fmt.due(a.due!)}'}'),
                        onTap: () => context.push(a.route),
                      ),
                  ]),
                ),
              if (ins.mostUsed.isNotEmpty)
                section(
                  'Most used',
                  Column(children: [
                    for (final v in ins.mostUsed)
                      ItemListTile(
                        view: v,
                        onTap: () => context.push(Routes.item(v.id)),
                        trailing: StatusPill(label: '${v.viewCount}×', dense: true),
                      ),
                  ]),
                ),
              if (ins.fullest.isNotEmpty)
                section(
                  'Fullest containers',
                  Column(children: [
                    for (final f in ins.fullest)
                      InkWell(
                        onTap: () => context.push(Routes.spotDetail(f.spot.id)),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Row(children: [
                              Expanded(child: Text(f.spot.name, style: context.text.titleSmall)),
                              Text('${f.count}/${f.spot.capacity}', style: context.text.labelMedium?.copyWith(color: f.ratio > 1 ? c.errorStrong : null)),
                            ]),
                            const SizedBox(height: 6),
                            ClipRRect(
                              borderRadius: AppRadius.pillAll,
                              child: LinearProgressIndicator(
                                value: f.ratio.clamp(0, 1),
                                minHeight: 8,
                                color: f.ratio > 1 ? c.error : (f.ratio > 0.85 ? c.warning : c.primary),
                              ),
                            ),
                          ]),
                        ),
                      ),
                  ]),
                ),
            ],
          );
        },
      ),
    );
  }
}
