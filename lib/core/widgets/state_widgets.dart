import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_dimens.dart';
import '../../app/theme/app_effects.dart';
import '../errors/failure.dart';
import 'app_buttons.dart';

/// Friendly empty state with an illustration (SVG asset) or icon.
class EmptyStateWidget extends StatelessWidget {
  const EmptyStateWidget({
    super.key,
    required this.title,
    required this.message,
    this.illustration,
    this.icon,
    this.actionLabel,
    this.onAction,
    this.secondaryActionLabel,
    this.onSecondaryAction,
    this.compact = false,
  });

  final String title;
  final String message;
  final String? illustration;
  final IconData? icon;
  final String? actionLabel;
  final VoidCallback? onAction;
  final String? secondaryActionLabel;
  final VoidCallback? onSecondaryAction;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final art = illustration != null
        ? SvgPicture.asset(illustration!, height: compact ? 110 : 160, excludeFromSemantics: true)
        : Container(
            width: compact ? 72 : 96,
            height: compact ? 72 : 96,
            decoration: BoxDecoration(color: c.secondary, shape: BoxShape.circle),
            child: Icon(icon ?? Icons.inventory_2_rounded, size: compact ? 32 : 44, color: c.onSecondary),
          );
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              art,
              SizedBox(height: compact ? AppSpacing.md : AppSpacing.lg),
              Text(title, style: context.text.titleLarge, textAlign: TextAlign.center),
              const SizedBox(height: AppSpacing.xs),
              Text(message, style: context.text.bodyMedium?.copyWith(color: c.textSecondaryStrong), textAlign: TextAlign.center),
              if (actionLabel != null && onAction != null) ...[
                const SizedBox(height: AppSpacing.lg),
                PrimaryButton(label: actionLabel!, onPressed: onAction, expanded: false, icon: Icons.add_rounded),
              ],
              if (secondaryActionLabel != null && onSecondaryAction != null) ...[
                const SizedBox(height: AppSpacing.xs),
                TextButton(onPressed: onSecondaryAction, child: Text(secondaryActionLabel!)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class ErrorStateWidget extends StatelessWidget {
  const ErrorStateWidget({super.key, this.title = 'Something went wrong', required this.message, this.onRetry});

  final String title;
  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(color: c.errorContainer, shape: BoxShape.circle),
              child: Icon(Icons.error_outline_rounded, size: 36, color: c.errorStrong),
            ),
            const SizedBox(height: AppSpacing.md),
            Text(title, style: context.text.titleLarge, textAlign: TextAlign.center),
            const SizedBox(height: AppSpacing.xs),
            Text(message, style: context.text.bodyMedium?.copyWith(color: c.textSecondaryStrong), textAlign: TextAlign.center),
            if (onRetry != null) ...[
              const SizedBox(height: AppSpacing.lg),
              SecondaryButton(label: 'Try again', icon: Icons.refresh_rounded, onPressed: onRetry, expanded: false),
            ],
          ],
        ),
      ),
    );
  }
}

class LoadingWidget extends StatelessWidget {
  const LoadingWidget({super.key, this.message});
  final String? message;

  @override
  Widget build(BuildContext context) => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 2.6)),
            if (message != null) ...[const SizedBox(height: AppSpacing.md), Text(message!, style: context.text.bodySmall)],
          ],
        ),
      );
}

/// Renders an AsyncValue with consistent loading / error / data states.
class AsyncView<T> extends StatelessWidget {
  const AsyncView({super.key, required this.value, required this.data, this.loading, this.onRetry});

  final AsyncValue<T> value;
  final Widget Function(T data) data;
  final Widget? loading;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => value.when(
        data: data,
        loading: () => loading ?? const SkeletonList(),
        error: (e, _) => ErrorStateWidget(message: friendlyError(e), onRetry: onRetry),
      );
}

/// Shimmer sweep over [SkeletonBox] descendants (static with reduced motion).
class Shimmer extends StatefulWidget {
  const Shimmer({super.key, required this.child});
  final Widget child;

  @override
  State<Shimmer> createState() => _ShimmerState();
}

class _ShimmerState extends State<Shimmer> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (AppMotion.reduced(context)) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final hi = Color.lerp(c.surfaceMuted, c.surface, 0.7)!;
    return AnimatedBuilder(
      animation: _c,
      child: widget.child,
      builder: (context, child) => ShaderMask(
        blendMode: BlendMode.srcATop,
        shaderCallback: (r) => LinearGradient(
          begin: Alignment(-1.5 + 3 * _c.value, -0.3),
          end: Alignment(-0.5 + 3 * _c.value, 0.3),
          colors: [c.surfaceMuted, hi, c.surfaceMuted],
        ).createShader(r),
        child: child,
      ),
    );
  }
}

class SkeletonBox extends StatelessWidget {
  const SkeletonBox({super.key, this.width, this.height = 16, this.radius = AppRadius.xs});
  final double? width;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) => Container(
        width: width,
        height: height,
        decoration: BoxDecoration(color: context.colors.surfaceMuted, borderRadius: BorderRadius.circular(radius)),
      );
}

class SkeletonList extends StatelessWidget {
  const SkeletonList({super.key, this.itemCount = 6});
  final int itemCount;

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Loading',
        child: Shimmer(
          child: ListView.separated(
            physics: const NeverScrollableScrollPhysics(),
            padding: const EdgeInsets.all(AppSpacing.lg),
            itemCount: itemCount,
            separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.md),
            itemBuilder: (_, _) => const Row(
              children: [
                SkeletonBox(width: 56, height: 56, radius: AppRadius.sm),
                SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SkeletonBox(width: 160, height: 14),
                      SizedBox(height: AppSpacing.xs),
                      SkeletonBox(width: 220, height: 12),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}
