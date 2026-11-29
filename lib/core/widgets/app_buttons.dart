import 'package:flutter/material.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_dimens.dart';
import 'pressable_scale.dart';

enum AppButtonVariant { primary, secondary, tonal, destructive }

/// Design-system button. While [isLoading] it shows a spinner and ignores
/// taps, preventing duplicate submissions.
class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.variant = AppButtonVariant.primary,
    this.icon,
    this.isLoading = false,
    this.expanded = true,
    this.compact = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final AppButtonVariant variant;
  final IconData? icon;
  final bool isLoading;
  final bool expanded;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final enabled = onPressed != null && !isLoading;
    final (Color bg, Color fg, BorderSide? side) = switch (variant) {
      AppButtonVariant.primary => (c.primary, c.onPrimary, null),
      AppButtonVariant.secondary => (Colors.transparent, c.primary, BorderSide(color: c.primary, width: 1.5)),
      AppButtonVariant.tonal => (c.secondary, c.onSecondary, null),
      AppButtonVariant.destructive => (c.errorStrong, Theme.of(context).colorScheme.onError, null),
    };
    final height = compact ? 44.0 : AppSizes.buttonHeight;

    final content = AnimatedSwitcher(
      duration: const Duration(milliseconds: 150),
      child: isLoading
          ? SizedBox(
              key: const ValueKey('l'),
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2.2, color: fg),
            )
          : Row(
              key: const ValueKey('t'),
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[Icon(icon, size: 20), const SizedBox(width: AppSpacing.xs)],
                Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis)),
              ],
            ),
    );

    return Semantics(
      button: true,
      enabled: enabled,
      label: isLoading ? '$label, loading' : null,
      excludeSemantics: isLoading,
      child: IgnorePointer(
        ignoring: isLoading,
        child: PressableScale(
          enabled: enabled,
          scale: 0.98,
          child: FilledButton(
            onPressed: onPressed,
            style: FilledButton.styleFrom(
              backgroundColor: bg,
              foregroundColor: fg,
              disabledBackgroundColor:
                  variant == AppButtonVariant.secondary ? Colors.transparent : bg.withValues(alpha: 0.4),
              disabledForegroundColor: fg.withValues(alpha: 0.6),
              side: side,
              padding: EdgeInsets.symmetric(horizontal: compact ? AppSpacing.md : AppSpacing.lg),
              minimumSize: Size(expanded ? double.infinity : AppSizes.minTouchTarget, height),
            ),
            child: content,
          ),
        ),
      ),
    );
  }
}

class PrimaryButton extends AppButton {
  const PrimaryButton({super.key, required super.label, required super.onPressed, super.icon, super.isLoading, super.expanded, super.compact});
}

class SecondaryButton extends AppButton {
  const SecondaryButton({super.key, required super.label, required super.onPressed, super.icon, super.isLoading, super.expanded, super.compact})
      : super(variant: AppButtonVariant.secondary);
}

class TonalButton extends AppButton {
  const TonalButton({super.key, required super.label, required super.onPressed, super.icon, super.isLoading, super.expanded, super.compact})
      : super(variant: AppButtonVariant.tonal);
}

class DestructiveButton extends AppButton {
  const DestructiveButton({super.key, required super.label, required super.onPressed, super.icon, super.isLoading, super.expanded, super.compact})
      : super(variant: AppButtonVariant.destructive);
}

/// Round icon button with a tinted background (used in headers and cards).
class CircleIconButton extends StatelessWidget {
  const CircleIconButton({super.key, required this.icon, required this.onPressed, required this.tooltip, this.background, this.foreground, this.size = 44, this.badge});

  final IconData icon;
  final VoidCallback? onPressed;
  final String tooltip;
  final Color? background;
  final Color? foreground;
  final double size;
  final int? badge;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        excludeSemantics: true,
        child: SizedBox(
          width: 48,
          height: 48,
          child: Center(
            child: Material(
              color: background ?? c.surface,
              shape: CircleBorder(side: background == null ? BorderSide(color: c.border) : BorderSide.none),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: onPressed,
                child: SizedBox(
                  width: size,
                  height: size,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Icon(icon, size: 22, color: foreground ?? c.textPrimary),
                      if (badge != null && badge! > 0)
                        Positioned(
                          top: 6,
                          right: 6,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
                            decoration: BoxDecoration(color: c.error, borderRadius: AppRadius.pillAll),
                            alignment: Alignment.center,
                            child: Text(
                              badge! > 9 ? '9+' : '$badge',
                              style: context.text.labelSmall?.copyWith(color: Colors.white, fontSize: 10, height: 1.2),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
