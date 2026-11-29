import 'package:flutter/material.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_dimens.dart';
import '../../app/theme/app_effects.dart';
import 'pressable_scale.dart';

/// Premium surface card: soft shadow in light mode, hairline border in dark.
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.padding = const EdgeInsets.all(AppSpacing.md),
    this.radius = AppRadius.lgAll,
    this.color,
    this.borderColor,
    this.semanticLabel,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final EdgeInsetsGeometry padding;
  final BorderRadius radius;
  final Color? color;
  final Color? borderColor;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final b = Theme.of(context).brightness;
    final interactive = onTap != null || onLongPress != null;
    final card = DecoratedBox(
      decoration: BoxDecoration(
        color: color ?? c.surface,
        borderRadius: radius,
        border: borderColor != null
            ? Border.all(color: borderColor!, width: 1.5)
            : (b == Brightness.dark ? Border.all(color: c.border) : null),
        boxShadow: color == null ? AppShadows.sm(b) : null,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          onLongPress: onLongPress,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
    final wrapped = interactive ? PressableScale(child: card) : card;
    return semanticLabel == null ? wrapped : Semantics(button: interactive, label: semanticLabel, child: wrapped);
  }
}

/// Rounded square icon tile used inside cards and lists.
class IconTile extends StatelessWidget {
  const IconTile({super.key, required this.icon, this.size = AppSizes.iconTile, this.color, this.background, this.iconSize});

  final IconData icon;
  final double size;
  final Color? color;
  final Color? background;
  final double? iconSize;

  /// Tile tinted with an accent colour (e.g. a category colour).
  factory IconTile.tinted(IconData icon, Color accent, {double size = AppSizes.iconTile}) =>
      IconTile(icon: icon, size: size, color: accent, background: accent.withValues(alpha: 0.14));

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: background ?? c.secondary, borderRadius: BorderRadius.circular(size * 0.3)),
      alignment: Alignment.center,
      child: Icon(icon, size: iconSize ?? size * 0.5, color: color ?? c.onSecondary),
    );
  }
}

/// Small rounded label, e.g. "Missing", "Lent", "3 days".
class StatusPill extends StatelessWidget {
  const StatusPill({super.key, required this.label, this.icon, this.color, this.background, this.dense = false});

  final String label;
  final IconData? icon;
  final Color? color;
  final Color? background;
  final bool dense;

  factory StatusPill.warning(BuildContext context, String label, {IconData? icon}) =>
      StatusPill(label: label, icon: icon, color: context.colors.onWarningContainer, background: context.colors.warningContainer);
  factory StatusPill.error(BuildContext context, String label, {IconData? icon}) =>
      StatusPill(label: label, icon: icon, color: context.colors.errorStrong, background: context.colors.errorContainer);
  factory StatusPill.success(BuildContext context, String label, {IconData? icon}) =>
      StatusPill(label: label, icon: icon, color: context.colors.success, background: context.colors.successContainer);
  factory StatusPill.info(BuildContext context, String label, {IconData? icon}) =>
      StatusPill(label: label, icon: icon, color: context.colors.info, background: context.colors.infoContainer);

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final fg = color ?? c.onSecondary;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: dense ? 8 : 10, vertical: dense ? 3 : 5),
      decoration: BoxDecoration(color: background ?? c.secondary, borderRadius: AppRadius.pillAll),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: dense ? 12 : 14, color: fg), const SizedBox(width: 4)],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.text.labelSmall?.copyWith(color: fg, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

/// Section title with an optional trailing action ("See all").
class SectionHeader extends StatelessWidget {
  const SectionHeader({super.key, required this.title, this.actionLabel, this.onAction, this.subtitle, this.padding});

  final String title;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding ?? const EdgeInsets.only(bottom: AppSpacing.xs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(header: true, child: Text(title, style: context.text.titleLarge)),
                if (subtitle != null) Text(subtitle!, style: context.text.bodySmall),
              ],
            ),
          ),
          if (actionLabel != null && onAction != null) TextButton(onPressed: onAction, child: Text(actionLabel!)),
        ],
      ),
    );
  }
}

/// Label/value row used on detail screens.
class InfoRow extends StatelessWidget {
  const InfoRow({super.key, required this.icon, required this.label, required this.value, this.trailing, this.onTap, this.valueColor});

  final IconData icon;
  final String label;
  final String value;
  final Widget? trailing;
  final VoidCallback? onTap;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return InkWell(
      onTap: onTap,
      borderRadius: AppRadius.smAll,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            Icon(icon, size: 20, color: c.textSecondary),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: context.text.labelSmall),
                  const SizedBox(height: 2),
                  Text(value, style: context.text.bodyLarge?.copyWith(color: valueColor)),
                ],
              ),
            ),
            ?trailing,
          ],
        ),
      ),
    );
  }
}

/// A grouped list of settings-style rows inside one card.
class SettingsGroup extends StatelessWidget {
  const SettingsGroup({super.key, required this.children, this.title});
  final String? title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) rows.add(const Divider(indent: 64, height: 1));
      rows.add(children[i]);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (title != null)
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: AppSpacing.xs, top: AppSpacing.md),
            child: Text(title!.toUpperCase(), style: context.text.labelSmall?.copyWith(letterSpacing: 0.8)),
          ),
        AppCard(padding: const EdgeInsets.symmetric(vertical: 4), child: Column(children: rows)),
      ],
    );
  }
}

class SettingsTile extends StatelessWidget {
  const SettingsTile({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.onTap,
    this.trailing,
    this.accent,
    this.destructive = false,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;
  final Widget? trailing;
  final Color? accent;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final color = destructive ? c.errorStrong : (accent ?? c.primary);
    return ListTile(
      onTap: onTap,
      leading: IconTile.tinted(icon, color, size: 36),
      title: Text(title, style: context.text.titleSmall?.copyWith(color: destructive ? c.errorStrong : null)),
      subtitle: subtitle == null ? null : Text(subtitle!),
      trailing: trailing ?? (onTap == null ? null : Icon(Icons.chevron_right_rounded, color: c.textSecondary)),
    );
  }
}
