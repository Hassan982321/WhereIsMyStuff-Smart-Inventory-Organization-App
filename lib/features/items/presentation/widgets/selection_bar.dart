import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_dimens.dart';
import '../../../../app/theme/app_effects.dart';

/// One action in the multi-select bar.
class SelectionAction {
  const SelectionAction(this.icon, this.label, this.onTap, {this.destructive = false});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool destructive;
}

/// Floating bar shown while items are multi-selected.
class SelectionBar extends StatelessWidget {
  const SelectionBar({super.key, required this.count, required this.actions, required this.onClose, required this.onSelectAll});

  final int count;
  final List<SelectionAction> actions;
  final VoidCallback onClose;
  final VoidCallback onSelectAll;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Material(
      color: c.textPrimary,
      borderRadius: AppRadius.lgAll,
      elevation: 0,
      child: Container(
        decoration: BoxDecoration(borderRadius: AppRadius.lgAll, boxShadow: AppShadows.lg(Theme.of(context).brightness)),
        padding: const EdgeInsets.fromLTRB(4, 6, 8, 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(children: [
              IconButton(tooltip: 'Cancel selection', onPressed: onClose, icon: Icon(Icons.close_rounded, color: c.background)),
              Expanded(child: Text('$count selected', style: context.text.titleSmall?.copyWith(color: c.background))),
              TextButton(onPressed: onSelectAll, child: Text('Select all', style: TextStyle(color: c.background))),
            ]),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                for (final a in actions)
                  Expanded(
                    child: InkWell(
                      borderRadius: AppRadius.mdAll,
                      onTap: count == 0 ? null : a.onTap,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Opacity(
                          opacity: count == 0 ? 0.4 : 1,
                          child: Column(children: [
                            Icon(a.icon, color: a.destructive ? c.error : c.background, size: 22),
                            const SizedBox(height: 2),
                            Text(a.label, style: context.text.labelSmall?.copyWith(color: c.background)),
                          ]),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
