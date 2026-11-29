import 'package:flutter/material.dart';

import '../../../../../app/theme/app_colors.dart';
import '../../../../../app/theme/app_dimens.dart';
import '../../../../../core/widgets/app_card.dart';

/// Titled card grouping related form fields.
class FormSection extends StatelessWidget {
  const FormSection({super.key, required this.title, required this.children, this.icon, this.trailing, this.subtitle});
  final String title;
  final String? subtitle;
  final IconData? icon;
  final Widget? trailing;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: AppCard(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              if (icon != null) ...[IconTile(icon: icon!, size: 32), const SizedBox(width: AppSpacing.sm)],
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, style: context.text.titleMedium),
                  if (subtitle != null) Text(subtitle!, style: context.text.bodySmall),
                ]),
              ),
              ?trailing,
            ]),
            const SizedBox(height: AppSpacing.md),
            ..._spaced(children),
          ],
        ),
      ),
    );
  }

  List<Widget> _spaced(List<Widget> list) {
    final out = <Widget>[];
    for (var i = 0; i < list.length; i++) {
      if (i > 0) out.add(const SizedBox(height: AppSpacing.md));
      out.add(list[i]);
    }
    return out;
  }
}

/// − n + stepper for quantities.
class QuantityStepper extends StatelessWidget {
  const QuantityStepper({super.key, required this.value, required this.onChanged});
  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Row(children: [
      Expanded(child: Text('Quantity', style: context.text.labelMedium)),
      Container(
        decoration: BoxDecoration(border: Border.all(color: c.border), borderRadius: AppRadius.pillAll),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          IconButton(tooltip: 'Decrease quantity', onPressed: value > 1 ? () => onChanged(value - 1) : null, icon: const Icon(Icons.remove_rounded)),
          SizedBox(width: 36, child: Text('$value', textAlign: TextAlign.center, style: context.text.titleMedium)),
          IconButton(tooltip: 'Increase quantity', onPressed: value < 9999 ? () => onChanged(value + 1) : null, icon: const Icon(Icons.add_rounded)),
        ]),
      ),
    ]);
  }
}
