import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../../app/router/routes.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_dimens.dart';
import '../../../../core/auth/session_controller.dart';
import '../../../../core/data/alerts.dart';
import '../../../../core/sync/sync_service.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/app_buttons.dart';
import '../../../../core/widgets/app_search_bar.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../search/presentation/widgets/command_palette.dart';

/// Greeting for the given time of day.
String greetingFor(AppLocalizations l, DateTime now) {
  final h = now.hour;
  if (h >= 5 && h < 12) return l.greetingMorning;
  if (h >= 12 && h < 17) return l.greetingAfternoon;
  return l.greetingEvening;
}

/// Curved gradient hero with greeting, avatar, alerts bell and the floating
/// search bar that overlaps its bottom edge.
class DashboardHeader extends ConsumerWidget {
  const DashboardHeader({super.key, required this.itemCount});
  final int itemCount;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final session = ref.watch(sessionProvider);
    final unread = ref.watch(unreadAlertCountProvider);
    final c = context.colors;
    final h = AppSpacing.screen(context);
    final top = MediaQuery.paddingOf(context).top;
    const onHero = Colors.white;
    final initials = session.firstName.isEmpty ? '?' : session.firstName.characters.first.toUpperCase();

    // The search bar overlaps the hero by 26 dp. The Stack reserves that space
    // (bottom padding) so the whole bar stays inside its bounds and tappable.
    return Stack(
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 26),
          child: Container(
            width: double.infinity,
            padding: EdgeInsets.fromLTRB(h, top + AppSpacing.md, h - 4, AppSpacing.xxxl + 8),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: context.isDark
                    ? [const Color(0xFF16302A), const Color(0xFF10392D)]
                    : [c.primaryDark, c.primary],
              ),
              borderRadius: const BorderRadius.vertical(bottom: Radius.circular(32)),
            ),
            child: Stack(
              children: [
                const Positioned(right: -40, top: -30, child: _Glow(160)),
                const Positioned(right: 60, bottom: -60, child: _Glow(110)),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Semantics(
                          button: true,
                          label: 'Profile',
                          excludeSemantics: true,
                          child: GestureDetector(
                            onTap: () => context.go(Routes.profile),
                            child: CircleAvatar(
                              radius: 22,
                              backgroundColor: onHero.withValues(alpha: 0.18),
                              child: Text(initials, style: context.text.titleMedium?.copyWith(color: onHero)),
                            ),
                          ),
                        ),
                        const Spacer(),
                        CircleIconButton(
                          icon: Icons.bolt_rounded,
                          tooltip: 'Command palette',
                          background: onHero.withValues(alpha: 0.14),
                          foreground: onHero,
                          onPressed: () => showCommandPalette(context),
                        ),
                        CircleIconButton(
                          icon: Icons.notifications_none_rounded,
                          tooltip: 'Notifications',
                          background: onHero.withValues(alpha: 0.14),
                          foreground: onHero,
                          badge: unread,
                          onPressed: () => context.push(Routes.notifications),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    Text(
                      DateFormat.MMMMEEEEd().format(DateTime.now()).toUpperCase(),
                      style: context.text.labelSmall?.copyWith(color: onHero.withValues(alpha: 0.7), letterSpacing: 1),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${greetingFor(l, DateTime.now())}, ${session.firstName}',
                      style: context.text.headlineMedium?.copyWith(color: onHero),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      itemCount == 0 ? l.tagline : 'You’re keeping track of ${Fmt.plural(itemCount, 'belonging')}',
                      style: context.text.bodyMedium?.copyWith(color: onHero.withValues(alpha: 0.82)),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    const _SyncPill(),
                  ],
                ),
              ],
            ),
          ),
        ),
        Positioned(
          left: h,
          right: h,
          bottom: 0,
          child: AppSearchBar(
            hint: l.searchHint,
            onTap: () => context.push(Routes.search),
            trailing: IconButton(
              tooltip: 'Ask the assistant',
              icon: Icon(Icons.auto_awesome_rounded, color: c.primary),
              onPressed: () => context.push(Routes.assistant),
            ),
          ),
        ),
      ],
    );
  }
}

class _Glow extends StatelessWidget {
  const _Glow(this.size);
  final double size;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: Container(
      width: size,
      height: size,
      decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: 0.06)),
    ),
  );
}

/// Sync status for signed-in users; "on this device" for guests.
class _SyncPill extends ConsumerWidget {
  const _SyncPill();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);
    final sync = ref.watch(syncProvider);
    final pending = ref.watch(pendingChangesProvider).value ?? 0;
    final (IconData icon, String label) = switch (sync.phase) {
      _ when session.isGuest => (Icons.phone_android_rounded, 'Saved on this device'),
      SyncPhase.disabled => (Icons.cloud_off_rounded, 'Local only'),
      SyncPhase.syncing => (Icons.sync_rounded, 'Syncing…'),
      SyncPhase.offline => (Icons.wifi_off_rounded, pending > 0 ? 'Offline · $pending waiting' : 'Offline'),
      SyncPhase.error => (Icons.sync_problem_rounded, pending > 0 ? '$pending changes to retry' : 'Sync paused'),
      SyncPhase.idle =>
        pending > 0
            ? (Icons.cloud_upload_rounded, '$pending changes waiting')
            : (
                Icons.cloud_done_rounded,
                sync.lastSyncAt == null ? 'Synced' : 'Synced ${Fmt.relative(sync.lastSyncAt)}',
              ),
    };
    return Semantics(
      button: session.isSignedIn,
      label: label,
      excludeSemantics: true,
      child: InkWell(
        borderRadius: AppRadius.pillAll,
        onTap: session.isSignedIn ? () => ref.read(syncProvider.notifier).syncNow(manual: true) : null,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.14), borderRadius: AppRadius.pillAll),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 14, color: Colors.white),
              const SizedBox(width: 6),
              Text(label, style: context.text.labelSmall?.copyWith(color: Colors.white)),
            ],
          ),
        ),
      ),
    );
  }
}
