import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../../app/router/routes.dart';
import '../../../../../app/theme/app_colors.dart';
import '../../../../../app/theme/app_dimens.dart';
import '../../../../../core/data/history_writer.dart';
import '../../../../../core/services/app_settings.dart';
import '../../../../../core/utils/formatters.dart';
import '../../../../../core/widgets/app_card.dart';
import '../../../../../core/widgets/app_feedback.dart';
import '../../../../../core/widgets/app_icons.dart';
import '../../../../../core/widgets/location_path_text.dart';
import '../../../../history/data/history_providers.dart';
import '../../../domain/catalog.dart';
import '../../../domain/item_draft.dart';
import '../item_widgets.dart';

/// Prominent "where is it" card.
class LocationCard extends StatelessWidget {
  const LocationCard({super.key, required this.view});
  final ItemView view;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final i = view.item;
    final route = i.storageLocationId != null
        ? Routes.spotDetail(i.storageLocationId!)
        : i.roomId != null
            ? Routes.roomDetail(i.roomId!)
            : i.homeId != null
                ? Routes.homeDetail(i.homeId!)
                : null;
    return AppCard(
      color: view.isAssigned ? c.secondary : c.warningContainer,
      onTap: route == null ? null : () => context.push(route),
      semanticLabel: view.isAssigned ? 'Stored in ${view.path.join(', ')}' : 'No location saved',
      child: Row(children: [
        Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(color: view.isAssigned ? c.primary : c.warning, borderRadius: AppRadius.mdAll),
          child: Icon(view.isAssigned ? Icons.place_rounded : Icons.location_off_rounded, color: view.isAssigned ? c.onPrimary : Colors.white),
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(view.isAssigned ? 'STORED IN' : 'NO LOCATION', style: context.text.labelSmall?.copyWith(letterSpacing: 0.8)),
            const SizedBox(height: 2),
            if (view.isAssigned)
              LocationPathText(segments: view.path, showIcon: false, maxLines: 3, style: context.text.titleMedium)
            else
              Text('Tap Move to choose where it lives', style: context.text.bodyMedium),
          ]),
        ),
        if (route != null) Icon(Icons.chevron_right_rounded, color: c.textSecondary),
      ]),
    );
  }
}

/// Days-left pill for warranty / expiry dates.
Widget daysPill(BuildContext context, DateTime date) {
  final d = Fmt.daysUntil(date);
  if (d < 0) return StatusPill.error(context, 'Expired', icon: Icons.error_rounded);
  if (d <= 30) return StatusPill.warning(context, d == 0 ? 'Today' : '$d days left', icon: Icons.schedule_rounded);
  return StatusPill.success(context, '$d days left');
}

/// Information cards on the details page.
class ItemInfoSections extends ConsumerWidget {
  const ItemInfoSections({super.key, required this.view});
  final ItemView view;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i = view.item;
    final hide = ref.watch(hideValuesProvider);
    final c = context.colors;
    final history = ref.watch(itemHistoryProvider(view.id)).value ?? const [];
    final created = history.where((e) => e.event == HistoryEvents.created).lastOrNull;
    final updatedBy = history.isEmpty ? null : history.first.actorName;
    final attachments = view.images.where((x) => x.kind != 'photo').toList();

    final purchase = <Widget>[
      if (i.purchaseDate != null) InfoRow(icon: Icons.shopping_bag_outlined, label: 'Purchased', value: Fmt.date(i.purchaseDate)),
      if (i.purchasePrice != null)
        InfoRow(icon: Icons.payments_outlined, label: 'Price', value: hide ? '••••' : Fmt.money(i.purchasePrice, i.currency)),
      if (i.serialNumber != null)
        InfoRow(
          icon: Icons.qr_code_2_rounded,
          label: 'Serial number',
          value: hide ? '••••${i.serialNumber!.length > 4 ? i.serialNumber!.substring(i.serialNumber!.length - 4) : ''}' : i.serialNumber!,
          trailing: hide
              ? null
              : IconButton(
                  tooltip: 'Copy serial number',
                  icon: const Icon(Icons.copy_rounded, size: 18),
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: i.serialNumber!));
                    AppFeedback.success(context, 'Serial number copied');
                  },
                ),
        ),
      if (i.warrantyExpiresOn != null)
        InfoRow(icon: Icons.verified_user_outlined, label: 'Warranty until', value: Fmt.date(i.warrantyExpiresOn), trailing: daysPill(context, i.warrantyExpiresOn!)),
      if (i.expiresOn != null)
        InfoRow(icon: Icons.event_busy_outlined, label: 'Expires', value: Fmt.date(i.expiresOn), trailing: daysPill(context, i.expiresOn!)),
    ];

    Widget card(String title, List<Widget> children) => Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.md),
          child: AppCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: context.text.titleMedium),
              const SizedBox(height: 4),
              ...children,
            ]),
          ),
        );

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      card('Overview', [
        InfoRow(
          icon: AppIcons.of(view.category?.icon),
          label: 'Category',
          value: view.category?.name ?? 'Uncategorized',
        ),
        InfoRow(icon: Icons.numbers_rounded, label: 'Quantity', value: '${i.quantity}'),
        InfoRow(icon: Icons.health_and_safety_outlined, label: 'Condition', value: ItemConditions.label(i.condition)),
        if (i.description != null) InfoRow(icon: Icons.notes_rounded, label: 'Description', value: i.description!),
      ]),
      if (purchase.isNotEmpty) card('Purchase & warranty', purchase),
      if (view.tags.isNotEmpty)
        card('Tags', [
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final t in view.tags)
              ActionChip(
                label: Text('#${t.name}'),
                labelStyle: context.text.labelMedium?.copyWith(color: c.onSecondary),
                backgroundColor: c.secondary,
                side: BorderSide.none,
                onPressed: () => context.push('${Routes.search}?q=${Uri.encodeQueryComponent(t.name)}'),
              ),
          ]),
        ]),
      if (i.notes != null) card('Notes', [Padding(padding: const EdgeInsets.only(top: 6), child: Text(i.notes!, style: context.text.bodyLarge))]),
      if (attachments.isNotEmpty)
        card('Receipts & warranty', [
          const SizedBox(height: 8),
          SizedBox(
            height: 84,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: attachments.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (_, k) => ClipRRect(
                borderRadius: AppRadius.smAll,
                child: SizedBox(
                  width: 84,
                  child: StoredImage(
                    localPath: attachments[k].localPath,
                    storagePath: attachments[k].storagePath,
                    cacheWidth: 250,
                    placeholder: Container(color: c.surfaceMuted, child: Icon(Icons.receipt_long_rounded, color: c.textSecondary)),
                  ),
                ),
              ),
            ),
          ),
        ]),
      card('Record', [
        InfoRow(icon: Icons.add_circle_outline_rounded, label: 'Added', value: '${Fmt.dateTime(i.createdAt)}${created?.actorName != null ? ' · ${created!.actorName}' : ''}'),
        InfoRow(
          icon: Icons.update_rounded,
          label: 'Last updated',
          value: '${Fmt.relative(i.updatedAt)}${updatedBy != null ? ' · $updatedBy' : ''}',
          trailing: TextButton(onPressed: () => context.push(Routes.itemHistory(view.id)), child: const Text('History')),
        ),
      ]),
    ]);
  }
}
