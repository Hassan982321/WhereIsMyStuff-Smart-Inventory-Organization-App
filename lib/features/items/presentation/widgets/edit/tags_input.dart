import 'package:flutter/material.dart';

import '../../../../../app/theme/app_colors.dart';
import '../../../../../app/theme/app_dimens.dart';

/// Chip-based tags input with suggestions from existing tags.
class TagsInput extends StatefulWidget {
  const TagsInput({super.key, required this.tags, required this.suggestions, required this.onChanged});
  final List<String> tags;
  final List<String> suggestions;
  final ValueChanged<List<String>> onChanged;

  @override
  State<TagsInput> createState() => _TagsInputState();
}

class _TagsInputState extends State<TagsInput> {
  final _ctrl = TextEditingController();
  String _text = '';

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _add(String raw) {
    final t = raw.trim().replaceAll(',', '');
    if (t.isEmpty) return;
    if (!widget.tags.any((x) => x.toLowerCase() == t.toLowerCase())) widget.onChanged([...widget.tags, t]);
    _ctrl.clear();
    setState(() => _text = '');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final lower = widget.tags.map((t) => t.toLowerCase()).toSet();
    final sugg = widget.suggestions
        .where((s) => !lower.contains(s.toLowerCase()) && (_text.isEmpty || s.toLowerCase().contains(_text.toLowerCase())))
        .take(8)
        .toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Tags', style: context.text.labelMedium),
      const SizedBox(height: AppSpacing.xs),
      if (widget.tags.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.xs),
          child: Wrap(spacing: 6, runSpacing: 6, children: [
            for (final t in widget.tags)
              InputChip(
                label: Text('#$t'),
                labelStyle: context.text.labelMedium?.copyWith(color: c.onSecondary),
                backgroundColor: c.secondary,
                side: BorderSide.none,
                onDeleted: () => widget.onChanged(widget.tags.where((x) => x != t).toList()),
                deleteButtonTooltipMessage: 'Remove tag $t',
              ),
          ]),
        ),
      TextField(
        controller: _ctrl,
        textInputAction: TextInputAction.done,
        decoration: InputDecoration(
          hintText: 'Add a tag, e.g. winter',
          prefixIcon: const Icon(Icons.sell_outlined, size: 20),
          suffixIcon: _text.isEmpty ? null : IconButton(tooltip: 'Add tag', icon: const Icon(Icons.add_rounded), onPressed: () => _add(_ctrl.text)),
        ),
        onChanged: (v) {
          if (v.endsWith(',')) {
            _add(v);
          } else {
            setState(() => _text = v);
          }
        },
        onSubmitted: _add,
      ),
      if (sugg.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: AppSpacing.xs),
          child: Wrap(spacing: 6, runSpacing: 6, children: [
            for (final s in sugg)
              ActionChip(label: Text('+ $s'), labelStyle: context.text.labelSmall, onPressed: () => _add(s)),
          ]),
        ),
    ]);
  }
}
