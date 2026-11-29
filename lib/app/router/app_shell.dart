import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/widgets/app_bottom_nav.dart';
import '../../features/subscription/data/subscription_repository.dart';
import '../../l10n/app_localizations.dart';
import 'routes.dart';

/// Scaffold for the four shell tabs plus the centre Scan action.
class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.navigationShell});
  final StatefulNavigationShell navigationShell;

  static const profileTab = 3;

  /// Bottom space content must leave for the floating nav bar.
  static double bottomClearance(BuildContext context) => 68 + MediaQuery.paddingOf(context).bottom + 40;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Scaffold(
      extendBody: true,
      body: navigationShell,
      bottomNavigationBar: AppBottomNav(
        scanLabel: l.navScan,
        destinations: [
          AppNavDestination(label: l.navHome, icon: Icons.home_outlined, selectedIcon: Icons.home_rounded),
          AppNavDestination(
            label: l.navItems,
            icon: Icons.inventory_2_outlined,
            selectedIcon: Icons.inventory_2_rounded,
          ),
          AppNavDestination(
            label: l.navLocations,
            icon: Icons.meeting_room_outlined,
            selectedIcon: Icons.meeting_room_rounded,
          ),
          AppNavDestination(
            label: l.navProfile,
            icon: Icons.person_outline_rounded,
            selectedIcon: Icons.person_rounded,
          ),
        ],
        selectedIndex: navigationShell.currentIndex,
        onSelected: (i) {
          // Opening Profile asks the server again whether this account is a
          // payment admin and what its Premium status is.
          if (i == profileTab) {
            final container = ProviderScope.containerOf(context, listen: false);
            container.invalidate(isAppAdminProvider);
            container.read(subscriptionProvider.notifier).refresh().ignore();
          }
          navigationShell.goBranch(i, initialLocation: i == navigationShell.currentIndex);
        },
        onScan: () => context.push(Routes.scan),
      ),
    );
  }
}
