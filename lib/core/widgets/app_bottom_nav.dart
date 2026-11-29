import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_dimens.dart';
import '../../app/theme/app_effects.dart';
import 'pressable_scale.dart';

class AppNavDestination {
  const AppNavDestination({required this.label, required this.icon, required this.selectedIcon});
  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

/// Bottom navigation with four tabs and a raised centre Scan button.
class AppBottomNav extends StatelessWidget {
  const AppBottomNav({super.key, required this.destinations, required this.selectedIndex, required this.onSelected, required this.onScan, this.scanLabel = 'Scan'})
      : assert(destinations.length == 4);

  final List<AppNavDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final VoidCallback onScan;
  final String scanLabel;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final b = Theme.of(context).brightness;
    final inset = MediaQuery.paddingOf(context).bottom;
    Widget tab(int i) => Expanded(child: _NavTab(d: destinations[i], selected: selectedIndex == i, onTap: () => onSelected(i)));
    return SizedBox(
      height: AppSizes.bottomNavHeight + inset + 20,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.bottomCenter,
        children: [
          Container(
            height: AppSizes.bottomNavHeight + inset,
            padding: EdgeInsets.only(bottom: inset),
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
              border: b == Brightness.dark ? Border(top: BorderSide(color: c.border)) : null,
              boxShadow: [BoxShadow(color: const Color(0xFF10392D).withValues(alpha: b == Brightness.dark ? 0 : 0.07), blurRadius: 24, offset: const Offset(0, -4))],
            ),
            child: Row(children: [tab(0), tab(1), SizedBox(width: AppSizes.scanButtonSize + AppSpacing.md, child: _ScanLabel(label: scanLabel)), tab(2), tab(3)]),
          ),
          Positioned(top: 0, child: _ScanButton(onTap: onScan, label: scanLabel)),
        ],
      ),
    );
  }
}

class _ScanLabel extends StatelessWidget {
  const _ScanLabel({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.bottomCenter,
        child: Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: ExcludeSemantics(child: Text(label, style: context.text.labelSmall?.copyWith(color: context.colors.primary, fontWeight: FontWeight.w600))),
        ),
      );
}

class _NavTab extends StatelessWidget {
  const _NavTab({required this.d, required this.selected, required this.onTap});
  final AppNavDestination d;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final dur = AppMotion.of(context, AppMotion.base);
    return Semantics(
      selected: selected,
      button: true,
      label: d.label,
      excludeSemantics: true,
      child: InkResponse(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        radius: 36,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedContainer(
              duration: dur,
              curve: AppMotion.enter,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              decoration: BoxDecoration(color: selected ? c.secondary : Colors.transparent, borderRadius: AppRadius.pillAll),
              child: Icon(selected ? d.selectedIcon : d.icon, color: selected ? c.primary : c.textSecondary, size: 24),
            ),
            const SizedBox(height: 4),
            AnimatedDefaultTextStyle(
              duration: dur,
              style: context.text.labelSmall!.copyWith(
                color: selected ? c.primary : c.textSecondaryStrong,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
              child: Text(d.label, maxLines: 1, overflow: TextOverflow.fade, softWrap: false),
            ),
          ],
        ),
      ),
    );
  }
}

class _ScanButton extends StatelessWidget {
  const _ScanButton({required this.onTap, required this.label});
  final VoidCallback onTap;
  final String label;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      button: true,
      label: 'Scan QR code',
      excludeSemantics: true,
      child: PressableScale(
        scale: 0.92,
        onTap: () {
          HapticFeedback.lightImpact();
          onTap();
        },
        child: Container(
          width: AppSizes.scanButtonSize,
          height: AppSizes.scanButtonSize,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [c.primary, c.primaryDark]),
            border: Border.all(color: c.surface, width: 4),
            boxShadow: AppShadows.lg(Theme.of(context).brightness),
          ),
          child: Icon(Icons.qr_code_scanner_rounded, color: c.onPrimary, size: 26),
        ),
      ),
    );
  }
}
