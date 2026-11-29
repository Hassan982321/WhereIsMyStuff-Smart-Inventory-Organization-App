import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../app/theme/app_colors.dart';
import '../../../../../app/theme/app_dimens.dart';
import '../../../../../core/database/app_database.dart';
import '../../../../../core/widgets/app_buttons.dart';
import '../../../../../core/widgets/app_feedback.dart';
import '../../../../../core/widgets/app_icons.dart';
import '../../../data/category_repository.dart';

/// Category chips with a "+ New" option that creates a custom category.
class CategorySelector extends ConsumerWidget {
  const CategorySelector({super.key, required this.categories, required this.value, required this.onChanged});
  final List<Category> categories;
  final String? value;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Category', style: context.text.labelMedium),
      const SizedBox(height: AppSpacing.xs),
      Wrap(spacing: AppSpacing.xs, runSpacing: AppSpacing.xs, children: [
        for (final cat in categories)
          ChoiceChip(
            avatar: Icon(AppIcons.of(cat.icon), size: 16, color: value == cat.id ? c.onPrimary : Color(cat.color)),
            label: Text(cat.name),
            selected: value == cat.id,
            labelStyle: context.text.labelMedium?.copyWith(color: value == cat.id ? c.onPrimary : c.textPrimary),
            onSelected: (sel) => onChanged(sel ? cat.id : null),
          ),
        ActionChip(
          avatar: Icon(Icons.add_rounded, size: 16, color: c.primary),
          label: const Text('New'),
          labelStyle: context.text.labelMedium?.copyWith(color: c.primary),
          onPressed: () async {
            final id = await showNewCategorySheet(context, ref);
            if (id != null) onChanged(id);
          },
        ),
      ]),
    ]);
  }
}

/// Creates a custom category and returns its id.
Future<String?> showNewCategorySheet(BuildContext context, WidgetRef ref) {
  return showAppSheet<String>(context, title: 'New category', builder: (_) => const _NewCategoryForm());
}

class _NewCategoryForm extends ConsumerStatefulWidget {
  const _NewCategoryForm();

  @override
  ConsumerState<_NewCategoryForm> createState() => _NewCategoryFormState();
}

class _NewCategoryFormState extends ConsumerState<_NewCategoryForm> {
  final _name = TextEditingController();
  String _icon = 'category';
  int _color = AppIcons.palette.first;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final id = await ref.read(categoryRepositoryProvider).createCategory(name: _name.text, icon: _icon, color: _color);
      if (mounted) Navigator.pop(context, id);
    } catch (e) {
      if (mounted) AppFeedback.error(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      TextField(
        controller: _name,
        autofocus: true,
        textCapitalization: TextCapitalization.words,
        decoration: InputDecoration(hintText: 'e.g. Camping gear', prefixIcon: Icon(AppIcons.of(_icon), color: Color(_color))),
      ),
      const SizedBox(height: AppSpacing.md),
      Text('Icon', style: context.text.labelMedium),
      const SizedBox(height: AppSpacing.xs),
      Wrap(spacing: 6, runSpacing: 6, children: [
        for (final i in AppIcons.categoryChoices)
          InkWell(
            borderRadius: AppRadius.smAll,
            onTap: () => setState(() => _icon = i),
            child: Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: _icon == i ? Color(_color).withValues(alpha: 0.18) : c.surfaceMuted,
                borderRadius: AppRadius.smAll,
                border: Border.all(color: _icon == i ? Color(_color) : Colors.transparent, width: 1.5),
              ),
              child: Icon(AppIcons.of(i), size: 22, color: _icon == i ? Color(_color) : c.textSecondary),
            ),
          ),
      ]),
      const SizedBox(height: AppSpacing.md),
      Text('Colour', style: context.text.labelMedium),
      const SizedBox(height: AppSpacing.xs),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final col in AppIcons.palette)
          Semantics(
            button: true,
            selected: _color == col,
            label: 'Colour',
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () => setState(() => _color = col),
              child: Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: Color(col),
                  shape: BoxShape.circle,
                  border: Border.all(color: _color == col ? c.textPrimary : Colors.transparent, width: 2.5),
                ),
                child: _color == col ? const Icon(Icons.check_rounded, size: 18, color: Colors.white) : null,
              ),
            ),
          ),
      ]),
      const SizedBox(height: AppSpacing.lg),
      PrimaryButton(label: 'Create category', isLoading: _saving, onPressed: _save),
    ]);
  }
}
