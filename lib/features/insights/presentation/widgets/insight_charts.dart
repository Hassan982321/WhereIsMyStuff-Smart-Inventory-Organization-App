import 'dart:math';

import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_dimens.dart';
import '../../../../app/theme/app_effects.dart';
import '../../../../core/widgets/app_card.dart';
import '../../domain/inventory_insights.dart';

/// Horizontal bar list with animated bars (no chart package needed).
class HorizontalBars extends StatelessWidget {
  const HorizontalBars({super.key, required this.data, this.maxBars = 8, this.onTap});
  final List<BarDatum> data;
  final int maxBars;
  final void Function(BarDatum)? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    if (data.isEmpty) return Text('No data yet', style: context.text.bodySmall);
    final shown = data.take(maxBars).toList();
    final maxV = shown.map((d) => d.value).fold(1, max);
    return Column(children: [
      for (final d in shown)
        InkWell(
          onTap: onTap == null ? null : () => onTap!(d),
          borderRadius: AppRadius.smAll,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Semantics(
              label: '${d.label}: ${d.value}',
              excludeSemantics: true,
              child: Row(children: [
                SizedBox(
                  width: 104,
                  child: Text(d.label, style: context.text.bodySmall?.copyWith(color: c.textPrimary), maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, cons) => Stack(children: [
                      Container(height: 12, decoration: BoxDecoration(color: c.surfaceMuted, borderRadius: AppRadius.pillAll)),
                      TweenAnimationBuilder<double>(
                        tween: Tween(begin: 0, end: d.value / maxV),
                        duration: AppMotion.of(context, AppMotion.slow),
                        curve: AppMotion.enter,
                        builder: (_, v, _) => Container(
                          height: 12,
                          width: max(12, cons.maxWidth * v),
                          decoration: BoxDecoration(color: d.color != null ? Color(d.color!) : c.primary, borderRadius: AppRadius.pillAll),
                        ),
                      ),
                    ]),
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
                SizedBox(width: 32, child: Text('${d.value}', textAlign: TextAlign.end, style: context.text.labelMedium)),
              ]),
            ),
          ),
        ),
      if (data.length > maxBars)
        Align(alignment: Alignment.centerLeft, child: Text('+ ${data.length - maxBars} more', style: context.text.bodySmall)),
    ]);
  }
}

/// Circular progress ring with a centred percentage.
class ProgressRing extends StatelessWidget {
  const ProgressRing({super.key, required this.value, this.size = 96, this.stroke = 10, this.label});
  final double value;
  final double size;
  final double stroke;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final pct = (value * 100).round();
    return Semantics(
      label: '${label ?? 'Progress'} $pct percent',
      excludeSemantics: true,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: value.clamp(0, 1)),
        duration: AppMotion.of(context, AppMotion.slow),
        curve: AppMotion.enter,
        builder: (_, v, _) => SizedBox(
          width: size,
          height: size,
          child: CustomPaint(
            painter: _RingPainter(v, c.secondary, c.primary, stroke),
            child: Center(child: Text('$pct%', style: context.text.titleLarge)),
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.value, this.track, this.fill, this.stroke);
  final double value;
  final Color track;
  final Color fill;
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final r = rect.deflate(stroke / 2);
    final base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(r, 0, 2 * pi, false, base..color = track);
    if (value > 0) canvas.drawArc(r, -pi / 2, 2 * pi * value, false, base..color = fill);
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.value != value || old.fill != fill || old.track != track;
}

/// Compact statistic tile.
class InsightTile extends StatelessWidget {
  const InsightTile({super.key, required this.icon, required this.value, required this.label, this.accent, this.onTap});
  final IconData icon;
  final String value;
  final String label;
  final Color? accent;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final a = accent ?? context.colors.primary;
    return AppCard(
      onTap: onTap,
      semanticLabel: '$value $label',
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        IconTile.tinted(icon, a, size: 36),
        const SizedBox(height: AppSpacing.sm),
        FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(value, style: context.text.headlineSmall)),
        Text(label, style: context.text.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
      ]),
    );
  }
}
