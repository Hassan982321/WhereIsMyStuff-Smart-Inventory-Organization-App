import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router/routes.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_dimens.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/pressable_scale.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../subscription/presentation/premium_gate.dart';

class _Tool {
  const _Tool(this.label, this.icon, this.route, this.color, {this.premium = false});
  final String label;
  final IconData icon;
  final String route;
  final int color;

  /// Shows a lock for free users (the route itself is guarded too).
  final bool premium;
}

const _tools = [
  _Tool('Reminders', Icons.alarm_rounded, Routes.reminders, 0xFFD98545),
  _Tool('Lending', Icons.handshake_rounded, Routes.loans, 0xFF3E6FB0),
  _Tool('Shopping', Icons.shopping_cart_rounded, Routes.shopping, 0xFFC0587E),
  _Tool('Documents', Icons.folder_special_rounded, Routes.documents, 0xFF6A5ACD, premium: true),
  _Tool('Maintenance', Icons.build_circle_rounded, Routes.maintenance, 0xFF7A6A58),
  _Tool('Moving', Icons.local_shipping_rounded, Routes.moving, 0xFF2F8C8C, premium: true),
  _Tool('Boxes', Icons.inventory_2_rounded, Routes.boxes, 0xFFC9962E),
  _Tool('Insights', Icons.insights_rounded, Routes.insights, 0xFF34865C, premium: true),
  _Tool('Smart tips', Icons.tips_and_updates_rounded, Routes.recommendations, 0xFFE8AD54),
  _Tool('Household', Icons.groups_rounded, Routes.household, 0xFF174C3C),
  _Tool('Favorites', Icons.favorite_rounded, Routes.favorites, 0xFFD95C5C),
  _Tool('Export', Icons.ios_share_rounded, Routes.exportData, 0xFF778078, premium: true),
  _Tool('Premium', Icons.workspace_premium_rounded, Routes.premium, 0xFFC99A06),
];

/// The four primary quick actions.
class QuickActionsRow extends StatelessWidget {
  const QuickActionsRow({super.key});

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final actions = [
      (l.addItem, Icons.add_rounded, () => context.push(Routes.newItem)),
      (l.addLocation, Icons.add_home_work_rounded, () => context.go(Routes.locations)),
      (l.scanQr, Icons.qr_code_scanner_rounded, () => context.push(Routes.scan)),
      (l.searchItems, Icons.manage_search_rounded, () => context.push(Routes.search)),
    ];
    return Row(children: [
      for (final a in actions) Expanded(child: _QuickAction(label: a.$1, icon: a.$2, onTap: a.$3)),
    ]);
  }
}

class _QuickAction extends StatelessWidget {
  const _QuickAction({required this.label, required this.icon, required this.onTap});
  final String label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: PressableScale(
        onTap: onTap,
        child: Column(children: [
          Container(
            width: 60,
            height: 60,
            decoration: BoxDecoration(color: c.secondary, borderRadius: AppRadius.lgAll),
            child: Icon(icon, color: c.onSecondary, size: 26),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(label, style: context.text.labelMedium, textAlign: TextAlign.center, maxLines: 2),
        ]),
      ),
    );
  }
}

/// Grid of every tool in the app.
class ToolsGrid extends StatelessWidget {
  const ToolsGrid({super.key});

  @override
  Widget build(BuildContext context) {
    final cols = MediaQuery.sizeOf(context).width >= 600 ? 6 : 4;
    return AppCard(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.md, horizontal: AppSpacing.xs),
      child: GridView.count(
        crossAxisCount: cols,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: AppSpacing.md,
        childAspectRatio: 0.92,
        children: [
          for (final t in _tools)
            Semantics(
              button: true,
              label: t.premium ? '${t.label} (Premium)' : t.label,
              excludeSemantics: true,
              child: PressableScale(
                onTap: () => context.push(t.route),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Stack(clipBehavior: Clip.none, children: [
                    IconTile.tinted(t.icon, Color(t.color), size: 46),
                    if (t.premium) const Positioned(right: -4, top: -4, child: PremiumLock(size: 16)),
                  ]),
                  const SizedBox(height: 6),
                  Text(t.label, style: context.text.labelSmall?.copyWith(color: context.colors.textPrimary), maxLines: 1, overflow: TextOverflow.ellipsis),
                ]),
              ),
            ),
        ],
      ),
    );
  }
}
