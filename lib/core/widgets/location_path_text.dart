import 'package:flutter/material.dart';

import '../../app/theme/app_colors.dart';

/// Renders "Bedroom → Wardrobe → Top Drawer" with the last segment emphasised.
class LocationPathText extends StatelessWidget {
  const LocationPathText({super.key, required this.segments, this.maxLines = 1, this.showIcon = true, this.style, this.emptyLabel = 'No location'});

  final List<String> segments;
  final int maxLines;
  final bool showIcon;
  final TextStyle? style;
  final String emptyLabel;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final base = style ?? context.text.bodySmall!;
    final InlineSpan span = segments.isEmpty
        ? TextSpan(text: emptyLabel, style: base.copyWith(color: c.onWarningContainer, fontStyle: FontStyle.italic))
        : TextSpan(children: [
            for (var i = 0; i < segments.length; i++) ...[
              if (i > 0) TextSpan(text: ' → ', style: base.copyWith(color: c.textSecondary)),
              TextSpan(
                text: segments[i],
                style: i == segments.length - 1
                    ? base.copyWith(color: c.textPrimary, fontWeight: FontWeight.w600)
                    : base.copyWith(color: c.textSecondaryStrong),
              ),
            ],
          ]);
    return Semantics(
      label: segments.isEmpty ? emptyLabel : 'Location: ${segments.join(', ')}',
      excludeSemantics: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (showIcon) ...[
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Icon(segments.isEmpty ? Icons.location_off_rounded : Icons.place_rounded, size: 14, color: c.textSecondary),
            ),
            const SizedBox(width: 4),
          ],
          Flexible(child: Text.rich(span, maxLines: maxLines, overflow: TextOverflow.ellipsis)),
        ],
      ),
    );
  }
}
