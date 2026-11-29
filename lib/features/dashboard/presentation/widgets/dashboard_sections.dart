import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/config/env.dart';
import '../../../../app/router/routes.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_dimens.dart';
import '../../../../app/theme/app_typography.dart';
import '../../../../core/data/alerts.dart';
import '../../../../core/services/preferences.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/app_buttons.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_icons.dart';
import '../../../items/domain/catalog.dart';
import '../../../items/presentation/widgets/item_widgets.dart';
import '../../../locations/data/location_repository.dart';
import '../../../notifications/presentation/pages/notifications_page.dart';

class StatsRow extends StatelessWidget {
  const StatsRow({super.key, required this.items, required this.rooms, required this.containers, required this.labels});
  final int items;
  final int rooms;
  final int containers;
  final (String, String, String) labels;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    Widget stat(IconData icon, int v, String label, VoidCallback onTap, Color accent) => Expanded(
          child: AppCard(
            onTap: onTap,
            semanticLabel: '$v $label',
            padding: const EdgeInsets.all(AppSpacing.sm + 2),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              IconTile.tinted(icon, accent, size: 34),
              const SizedBox(height: AppSpacing.sm),
              FittedBox(fit: BoxFit.scaleDown, child: Text('$v', style: AppTypography.stat(c))),
              Text(label, style: context.text.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
            ]),
          ),
        );
    return Row(children: [
      stat(Icons.inventory_2_rounded, items, labels.$1, () => context.go(Routes.items), c.primary),
      const SizedBox(width: AppSpacing.sm),
      stat(Icons.meeting_room_rounded, rooms, labels.$2, () => context.go(Routes.locations), c.info),
      const SizedBox(width: AppSpacing.sm),
      stat(Icons.all_inbox_rounded, containers, labels.$3, () => context.go(Routes.locations), c.warning),
    ]);
  }
}

/// Top alerts that need action.
class AttentionCard extends StatelessWidget {
  const AttentionCard({super.key, required this.alerts});
  final List<AppAlert> alerts;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AppCard(
      padding: const EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.sm, AppSpacing.xs, AppSpacing.xs),
      child: Column(children: [
        Row(children: [
          Icon(Icons.priority_high_rounded, color: c.errorStrong, size: 20),
          const SizedBox(width: 6),
          Expanded(child: Text('Needs attention', style: context.text.titleMedium)),
          TextButton(onPressed: () => context.push(Routes.notifications), child: const Text('All')),
        ]),
        for (final a in alerts)
          ListTile(
            dense: true,
            contentPadding: const EdgeInsets.only(right: 8),
            leading: Icon(NotificationsPage.iconFor(a.kind), color: a.severity == AlertSeverity.overdue ? c.errorStrong : c.onWarningContainer),
            title: Text(a.title, style: context.text.titleSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text(a.due == null ? a.subtitle : '${a.subtitle} · ${Fmt.due(a.due!)}'),
            onTap: () => context.push(a.route),
          ),
      ]),
    );
  }
}

class ProgressCard extends StatelessWidget {
  const ProgressCard({super.key, required this.catalog});
  final Catalog catalog;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final pct = (catalog.organizedRatio * 100).round();
    final unassigned = catalog.unassigned.length;
    return AppCard(
      onTap: () => context.push(unassigned > 0 ? Routes.recommendations : Routes.insights),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text('Organization progress', style: context.text.titleMedium)),
          Text('$pct%', style: context.text.titleLarge?.copyWith(color: c.primary)),
        ]),
        const SizedBox(height: AppSpacing.sm),
        ClipRRect(
          borderRadius: AppRadius.pillAll,
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: catalog.organizedRatio),
            duration: const Duration(milliseconds: 700),
            curve: Curves.easeOutCubic,
            builder: (_, v, _) => LinearProgressIndicator(value: v, minHeight: 10),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          unassigned == 0 ? 'Every item has a home. Nicely done!' : '${Fmt.plural(unassigned, 'item')} still need a location — tap for suggestions.',
          style: context.text.bodySmall,
        ),
      ]),
    );
  }
}

/// Horizontal list of item cards with a header.
class ItemCarouselSection extends StatelessWidget {
  const ItemCarouselSection({super.key, required this.title, required this.items, this.onSeeAll, this.seeAllLabel});
  final String title;
  final List<ItemView> items;
  final VoidCallback? onSeeAll;
  final String? seeAllLabel;

  @override
  Widget build(BuildContext context) {
    final h = AppSpacing.screen(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: EdgeInsets.symmetric(horizontal: h),
        child: SectionHeader(title: title, actionLabel: seeAllLabel, onAction: onSeeAll),
      ),
      SizedBox(
        height: 214,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: EdgeInsets.fromLTRB(h, 2, h, 12),
          itemCount: items.length,
          separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.sm),
          itemBuilder: (_, i) => ItemCarouselCard(view: items[i], onTap: () => context.push(Routes.item(items[i].id))),
        ),
      ),
    ]);
  }
}

/// Chips for the most recently opened rooms / containers.
class RecentPlacesSection extends ConsumerWidget {
  const RecentPlacesSection({super.key, required this.catalog});
  final Catalog catalog;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final views = ref.watch(recentLocationViewsProvider).value ?? const [];
    final idx = catalog.locations;
    final places = <(String, IconData, String, int)>[];
    for (final v in views) {
      final parts = v.locationKey.split(':');
      if (parts.length != 2) continue;
      final id = parts[1];
      switch (parts[0]) {
        case 'room':
          final r = idx.roomById[id];
          if (r != null) places.add((r.name, AppIcons.of(r.icon), Routes.roomDetail(id), catalog.countInRoom(id)));
        case 'location':
          final s = idx.spotById[id];
          if (s != null) places.add((s.name, AppIcons.of(s.kind), Routes.spotDetail(id), catalog.countInSpot(id)));
        case 'home':
          final h = idx.homeById[id];
          if (h != null) places.add((h.name, AppIcons.of(h.icon), Routes.homeDetail(id), catalog.itemsInHome(id).length));
      }
      if (places.length == 4) break;
    }
    if (places.isEmpty) return const SizedBox.shrink();
    final h = AppSpacing.screen(context);
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: h),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const SectionHeader(title: 'Recently viewed places'),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: AppSpacing.sm,
          crossAxisSpacing: AppSpacing.sm,
          childAspectRatio: 2.6,
          children: [
            for (final p in places)
              AppCard(
                onTap: () => context.push(p.$3),
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
                child: Row(children: [
                  IconTile(icon: p.$2, size: 36),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(p.$1, style: context.text.titleSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
                      Text(Fmt.plural(p.$4, 'item'), style: context.text.bodySmall),
                    ]),
                  ),
                ]),
              ),
          ],
        ),
      ]),
    );
  }
}

/// Reminds guests that data is local-only; offers account creation.
class GuestBanner extends ConsumerStatefulWidget {
  const GuestBanner({super.key});

  @override
  ConsumerState<GuestBanner> createState() => _GuestBannerState();
}

class _GuestBannerState extends ConsumerState<GuestBanner> {
  @override
  Widget build(BuildContext context) {
    final prefs = ref.watch(sharedPreferencesProvider);
    if (prefs.getBool(PrefKeys.guestBannerDismissed) ?? false) return const SizedBox.shrink();
    final c = context.colors;
    return AppCard(
      color: c.infoContainer,
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(Icons.phone_android_rounded, color: c.info),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Guest mode', style: context.text.titleSmall),
            const SizedBox(height: 2),
            Text(
              Env.isSupabaseConfigured
                  ? 'Your inventory is stored only on this phone. Create a free account to back it up and share with family.'
                  : 'Your inventory is stored only on this phone. Use Backup to keep a copy.',
              style: context.text.bodySmall,
            ),
            const SizedBox(height: AppSpacing.xs),
            Env.isSupabaseConfigured
                ? TonalButton(label: 'Create account', expanded: false, compact: true, onPressed: () => context.push(Routes.signup))
                : TonalButton(label: 'Backup', expanded: false, compact: true, onPressed: () => context.push(Routes.backup)),
          ]),
        ),
        IconButton(
          tooltip: 'Dismiss',
          icon: Icon(Icons.close_rounded, size: 18, color: c.textSecondary),
          onPressed: () async {
            await prefs.setBool(PrefKeys.guestBannerDismissed, true);
            setState(() {});
          },
        ),
      ]),
    );
  }
}

/// First-run checklist driven by real data.
class GettingStartedCard extends StatelessWidget {
  const GettingStartedCard({super.key, required this.catalog});
  final Catalog catalog;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final steps = [
      ('Create your first room', catalog.locations.rooms.isNotEmpty, Routes.locations, true),
      ('Add your first item', catalog.active.isNotEmpty, Routes.newItem, false),
      ('Print a QR label for a box', false, Routes.qrLabels, false),
      ('Ask “where is…?”', false, Routes.search, false),
    ];
    final done = steps.where((s) => s.$2).length;
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text('Let’s get you organized', style: context.text.titleLarge)),
          StatusPill(label: '$done/${steps.length}', dense: true),
        ]),
        const SizedBox(height: 4),
        Text('A few quick steps and you’ll never search for your things again.', style: context.text.bodySmall),
        const SizedBox(height: AppSpacing.sm),
        for (final s in steps)
          ListTile(
            contentPadding: EdgeInsets.zero,
            onTap: s.$2 ? null : () => s.$4 ? context.go(s.$3) : context.push(s.$3),
            leading: Icon(s.$2 ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded, color: s.$2 ? c.success : c.textSecondary),
            title: Text(s.$1, style: context.text.titleSmall?.copyWith(decoration: s.$2 ? TextDecoration.lineThrough : null, color: s.$2 ? c.textSecondaryStrong : null)),
            trailing: s.$2 ? null : Icon(Icons.chevron_right_rounded, color: c.textSecondary),
          ),
      ]),
    );
  }
}
