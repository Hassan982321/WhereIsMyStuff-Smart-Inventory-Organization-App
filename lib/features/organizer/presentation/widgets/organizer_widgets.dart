import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_dimens.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../items/domain/catalog.dart';
import '../../../items/presentation/widgets/item_widgets.dart';

/// Due-date pill: red when overdue, amber within [soonDays], neutral otherwise.
class DuePill extends StatelessWidget {
  const DuePill({super.key, required this.due, this.soonDays = 7, this.done = false, this.prefix});
  final DateTime due;
  final int soonDays;
  final bool done;
  final String? prefix;

  @override
  Widget build(BuildContext context) {
    final days = Fmt.daysUntil(due);
    final label = '${prefix == null ? '' : '$prefix '}${Fmt.due(due)}';
    if (done) return StatusPill.success(context, 'Done', icon: Icons.check_rounded);
    if (days < 0) return StatusPill.error(context, label, icon: Icons.warning_amber_rounded);
    if (days <= soonDays) return StatusPill.warning(context, label, icon: Icons.schedule_rounded);
    return StatusPill(label: label, icon: Icons.event_rounded);
  }
}

/// Single-select chip group.
class ChoiceChips<T> extends StatelessWidget {
  const ChoiceChips({super.key, required this.options, required this.value, required this.onChanged, this.label, this.icons});
  final List<(T, String)> options;
  final T value;
  final ValueChanged<T> onChanged;
  final String? label;
  final Map<T, IconData>? icons;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (label != null) Padding(padding: const EdgeInsets.only(bottom: AppSpacing.xs), child: Text(label!, style: context.text.labelMedium)),
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            for (final (v, l) in options)
              ChoiceChip(
                avatar: icons?[v] == null ? null : Icon(icons![v], size: 18, color: v == value ? c.onPrimary : c.textSecondary),
                label: Text(l),
                selected: v == value,
                labelStyle: context.text.labelMedium?.copyWith(color: v == value ? c.onPrimary : c.textPrimary),
                onSelected: (_) => onChanged(v),
              ),
          ],
        ),
      ],
    );
  }
}

/// Tappable time-of-day field styled like DateField.
class TimeField extends StatelessWidget {
  const TimeField({super.key, required this.label, required this.value, required this.onChanged});
  final String label;
  final TimeOfDay value;
  final ValueChanged<TimeOfDay> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(padding: const EdgeInsets.only(bottom: AppSpacing.xs), child: Text(label, style: context.text.labelMedium)),
        Material(
          color: c.surface,
          shape: RoundedRectangleBorder(borderRadius: AppRadius.mdAll, side: BorderSide(color: c.border)),
          child: InkWell(
            borderRadius: AppRadius.mdAll,
            onTap: () async {
              final t = await showTimePicker(context: context, initialTime: value);
              if (t != null) onChanged(t);
            },
            child: SizedBox(
              height: AppSizes.inputHeight,
              child: Row(children: [
                const SizedBox(width: AppSpacing.md),
                Icon(Icons.schedule_rounded, size: 20, color: c.textSecondary),
                const SizedBox(width: AppSpacing.sm),
                Text(value.format(context), style: context.text.bodyLarge),
              ]),
            ),
          ),
        ),
      ],
    );
  }
}

/// Section card with an icon title used in editor forms.
class FormSection extends StatelessWidget {
  const FormSection({super.key, required this.title, required this.children, this.icon});
  final String title;
  final IconData? icon;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              if (icon != null) ...[Icon(icon, size: 20, color: c.primary), const SizedBox(width: AppSpacing.xs)],
              Text(title, style: context.text.titleMedium),
            ]),
            const SizedBox(height: AppSpacing.md),
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) const SizedBox(height: AppSpacing.md),
              children[i],
            ],
          ],
        ),
      ),
    );
  }
}

/// Segmented filter tabs used at the top of list screens.
class FilterSegments<T> extends StatelessWidget {
  const FilterSegments({super.key, required this.segments, required this.value, required this.onChanged});
  final List<(T, String, int?)> segments;
  final T value;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: SegmentedButton<T>(
        showSelectedIcon: false,
        segments: [
          for (final (v, l, n) in segments)
            ButtonSegment(value: v, label: Text(n == null ? l : '$l ($n)', maxLines: 1, overflow: TextOverflow.ellipsis)),
        ],
        selected: {value},
        onSelectionChanged: (s) => onChanged(s.first),
      ),
    );
  }
}

/// Optional linked-item field (tap to pick, x to clear).
class LinkedItemField extends StatelessWidget {
  const LinkedItemField({super.key, required this.item, required this.onPick, required this.onClear, this.label = 'Linked item (optional)', this.locked = false});
  final ItemView? item;
  final VoidCallback onPick;
  final VoidCallback onClear;
  final String label;
  final bool locked;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final v = item;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(padding: const EdgeInsets.only(bottom: AppSpacing.xs), child: Text(label, style: context.text.labelMedium)),
      AppCard(
        onTap: locked ? null : onPick,
        borderColor: c.border,
        padding: const EdgeInsets.all(AppSpacing.sm),
        child: Row(children: [
          v != null ? ItemThumb(view: v, size: 40) : const IconTile(icon: Icons.link_rounded, size: 40),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(v?.name ?? 'Choose an item', style: context.text.bodyLarge?.copyWith(color: v == null ? c.textSecondary : null), maxLines: 1, overflow: TextOverflow.ellipsis),
              if (v != null) Text(v.pathText, style: context.text.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
            ]),
          ),
          if (v != null && !locked) IconButton(tooltip: 'Remove link', icon: const Icon(Icons.close_rounded), onPressed: onClear),
          if (v == null) Icon(Icons.chevron_right_rounded, color: c.textSecondary),
        ]),
      ),
    ]);
  }
}
