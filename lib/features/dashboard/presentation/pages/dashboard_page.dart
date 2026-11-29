import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router/app_shell.dart';
import '../../../../app/router/routes.dart';
import '../../../../app/theme/app_dimens.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_effects.dart';
import '../../../../core/widgets/system_bars.dart';
import '../../../../core/auth/session_controller.dart';
import '../../../../core/data/alerts.dart';
import '../../../../core/sync/sync_service.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/state_widgets.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../items/data/catalog_provider.dart';
import '../../../items/domain/catalog.dart';
import '../../../household/presentation/widgets/invitation_banner.dart';
import '../widgets/cloud_sync_banner.dart';
import '../widgets/dashboard_header.dart';
import '../widgets/dashboard_sections.dart';
import '../widgets/dashboard_tools.dart';

/// Home dashboard (shell tab root).
class DashboardPage extends ConsumerStatefulWidget {
  const DashboardPage({super.key});

  @override
  ConsumerState<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends ConsumerState<DashboardPage> {
  /// True once the dark hero header has scrolled out from under the status bar.
  bool _scrolledPastHero = false;

  /// Roughly where the hero's dark gradient ends.
  static const _heroHeight = 200.0;

  bool _onScroll(ScrollNotification n) {
    if (n.depth != 0 || n.metrics.axis != Axis.vertical) return false;
    final past = n.metrics.pixels > _heroHeight;
    if (past != _scrolledPastHero) setState(() => _scrolledPastHero = past);
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(catalogProvider);
    final c = context.colors;
    final top = MediaQuery.paddingOf(context).top;
    // Light icons over the dark hero; theme-coloured icons over light content.
    final style = _scrolledPastHero
        ? AppSystemBars.forTheme(Theme.of(context).brightness)
        : AppSystemBars.over(Brightness.dark, navBackground: Theme.of(context).brightness);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: style,
      child: Scaffold(
        body: Stack(
          children: [
            NotificationListener<ScrollNotification>(
              onNotification: _onScroll,
              child: RefreshIndicator(
                edgeOffset: MediaQuery.paddingOf(context).top,
                onRefresh: () async => ref.read(syncProvider.notifier).syncNow(manual: true),
                child: async.when(
                  loading: () => const _DashboardSkeleton(),
                  error: (e, _) => ListView(
                    children: [
                      const SizedBox(height: 120),
                      ErrorStateWidget(
                        message: 'We couldn’t load your inventory.',
                        onRetry: () => ref.invalidate(catalogProvider),
                      ),
                    ],
                  ),
                  data: (catalog) => _DashboardBody(catalog: catalog),
                ),
              ),
            ),
            // Solid status-bar background once content scrolls underneath it.
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: top,
              child: IgnorePointer(
                child: AnimatedOpacity(
                  opacity: _scrolledPastHero ? 1 : 0,
                  duration: AppMotion.of(context, AppMotion.fast),
                  child: ColoredBox(color: c.background.withValues(alpha: 0.96)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DashboardBody extends ConsumerWidget {
  const _DashboardBody({required this.catalog});
  final Catalog catalog;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final session = ref.watch(sessionProvider);
    final alerts = (ref.watch(alertsProvider).value ?? const <AppAlert>[])
        .where((a) => a.severity != AlertSeverity.info)
        .take(3)
        .toList();
    final h = AppSpacing.screen(context);
    final isNew = catalog.active.isEmpty;

    final sections = <Widget>[
      if (session.isGuest) const GuestBanner(),
      if (session.isSignedIn) const CloudSyncBanner(),
      if (session.isSignedIn) const InvitationBanner(),
      StatsRow(
        items: catalog.active.length,
        rooms: catalog.locations.rooms.length,
        containers: catalog.locations.spots.length,
        labels: (l.statItems, l.statRooms, l.statContainers),
      ),
      const QuickActionsRow(),
      if (isNew && !ref.watch(syncProvider.select((s) => s.restoring))) GettingStartedCard(catalog: catalog),
      if (alerts.isNotEmpty) AttentionCard(alerts: alerts),
      if (!isNew) ProgressCard(catalog: catalog),
    ];

    final carousels = <Widget>[
      if (catalog.favorites.isNotEmpty)
        ItemCarouselSection(
          title: l.favorites,
          items: catalog.favorites.take(10).toList(),
          seeAllLabel: l.actionSeeAll,
          onSeeAll: () => context.push(Routes.favorites),
        ),
      if (catalog.recentlyAdded.isNotEmpty)
        ItemCarouselSection(
          title: l.recentlyAdded,
          items: catalog.recentlyAdded.take(10).toList(),
          seeAllLabel: l.actionSeeAll,
          onSeeAll: () => context.go(Routes.items),
        ),
      if (catalog.frequentlyAccessed.isNotEmpty)
        ItemCarouselSection(title: l.frequentlyUsed, items: catalog.frequentlyAccessed.take(10).toList()),
      RecentPlacesSection(catalog: catalog),
    ];

    final children = <Widget>[
      DashboardHeader(itemCount: catalog.active.length),
      const SizedBox(height: AppSpacing.lg),
      for (final s in sections) Padding(padding: EdgeInsets.fromLTRB(h, 0, h, AppSpacing.lg), child: s),
      ...carousels.map(
        (w) => Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.md),
          child: w,
        ),
      ),
      Padding(
        padding: EdgeInsets.fromLTRB(h, 0, h, AppSpacing.sm),
        child: const SectionHeader(title: 'All tools'),
      ),
      Padding(
        padding: EdgeInsets.symmetric(horizontal: h),
        child: const ToolsGrid(),
      ),
      SizedBox(height: AppShell.bottomClearance(context)),
    ];

    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.zero,
      itemCount: children.length,
      itemBuilder: (_, i) => _FadeIn(index: i, child: children[i]),
    );
  }
}

/// Staggered entrance on first build; instant with reduced motion.
class _FadeIn extends StatelessWidget {
  const _FadeIn({required this.index, required this.child});
  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (AppMotion.reduced(context) || index > 8) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 260 + index * 45),
      curve: Curves.easeOutCubic,
      builder: (_, v, c) => Opacity(
        opacity: v,
        child: Transform.translate(offset: Offset(0, (1 - v) * 14), child: c),
      ),
      child: child,
    );
  }
}

class _DashboardSkeleton extends StatelessWidget {
  const _DashboardSkeleton();

  @override
  Widget build(BuildContext context) {
    final h = AppSpacing.screen(context);
    return Shimmer(
      child: ListView(
        padding: EdgeInsets.fromLTRB(h, MediaQuery.paddingOf(context).top + AppSpacing.lg, h, 0),
        children: const [
          SkeletonBox(width: 120, height: 14),
          SizedBox(height: 12),
          SkeletonBox(width: 240, height: 28),
          SizedBox(height: 32),
          SkeletonBox(height: 52, radius: AppRadius.md),
          SizedBox(height: 24),
          Row(
            children: [
              Expanded(child: SkeletonBox(height: 104, radius: AppRadius.lg)),
              SizedBox(width: 12),
              Expanded(child: SkeletonBox(height: 104, radius: AppRadius.lg)),
              SizedBox(width: 12),
              Expanded(child: SkeletonBox(height: 104, radius: AppRadius.lg)),
            ],
          ),
          SizedBox(height: 24),
          SkeletonBox(height: 160, radius: AppRadius.lg),
        ],
      ),
    );
  }
}
