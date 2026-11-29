import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_dimens.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/app_buttons.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_feedback.dart';
import '../../../../core/widgets/app_icons.dart';
import '../../../../core/widgets/app_top_bar.dart';
import '../../../items/data/catalog_provider.dart';
import '../../../items/data/category_repository.dart';

class CategoriesPage extends ConsumerWidget {
  const CategoriesPage({super.key});

  Future<void> _edit(BuildContext context, WidgetRef ref, [Category? cat]) async {
    final r = await showAppSheet<(String, String, int)>(
      context,
      title: cat == null ? 'New category' : 'Edit category',
      builder: (_) => _CategoryForm(initial: cat),
    );
    if (r == null || !context.mounted) return;
    final repo = ref.read(categoryRepositoryProvider);
    await runGuarded(
      context,
      () => cat == null
          ? repo.createCategory(name: r.$1, icon: r.$2, color: r.$3)
          : repo.updateCategory(cat.id, name: r.$1, icon: r.$2, color: r.$3),
      success: cat == null ? 'Category created' : 'Category updated',
    );
  }

  Future<void> _delete(BuildContext context, WidgetRef ref, Category cat, int count) async {
    final ok = await ConfirmationDialog.show(
      context,
      title: 'Delete “${cat.name}”?',
      message: count == 0
          ? 'This category is not used by any items.'
          : '${Fmt.plural(count, 'item')} will become uncategorized. The items themselves are kept.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (ok && context.mounted) {
      await runGuarded(context, () => ref.read(categoryRepositoryProvider).deleteCategory(cat.id), success: 'Category deleted');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final catalog = ref.watch(catalogValueProvider);
    final counts = <String, int>{};
    for (final v in catalog.active) {
      final id = v.item.categoryId;
      if (id != null) counts[id] = (counts[id] ?? 0) + 1;
    }
    final builtIn = catalog.categories.where((x) => x.ownerId == null).toList();
    final custom = catalog.categories.where((x) => x.ownerId != null).toList();

    Widget tile(Category cat, {required bool locked}) {
      final n = counts[cat.id] ?? 0;
      return ListTile(
        leading: IconTile.tinted(AppIcons.of(cat.icon), Color(cat.color), size: 40),
        title: Text(cat.name, style: context.text.titleSmall),
        subtitle: Text(Fmt.plural(n, 'item')),
        trailing: locked
            ? Tooltip(message: 'Built-in', child: Icon(Icons.lock_outline_rounded, size: 18, color: c.textSecondary))
            : PopupMenuButton<String>(
                tooltip: 'Category actions',
                onSelected: (a) => a == 'edit' ? _edit(context, ref, cat) : _delete(context, ref, cat, n),
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'edit', child: Text('Edit')),
                  PopupMenuItem(value: 'delete', child: Text('Delete')),
                ],
              ),
        onTap: locked ? null : () => _edit(context, ref, cat),
      );
    }

    return PageScaffold(
      title: 'Categories',
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(context, ref),
        icon: const Icon(Icons.add_rounded),
        label: const Text('New category'),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 100),
        children: [
          const SectionHeader(title: 'Your categories', padding: EdgeInsets.only(top: AppSpacing.sm, bottom: AppSpacing.sm)),
          if (custom.isEmpty)
            AppCard(
              child: Row(children: [
                IconTile.tinted(Icons.add_circle_outline_rounded, c.primary),
                const SizedBox(width: AppSpacing.md),
                Expanded(child: Text('Create categories that fit your home — e.g. “Camping gear” or “Baby clothes”.', style: context.text.bodySmall)),
              ]),
            )
          else
            AppCard(padding: const EdgeInsets.symmetric(vertical: 4), child: Column(children: [for (final x in custom) tile(x, locked: false)])),
          const SectionHeader(title: 'Built-in', padding: EdgeInsets.only(top: AppSpacing.lg, bottom: AppSpacing.sm)),
          AppCard(padding: const EdgeInsets.symmetric(vertical: 4), child: Column(children: [for (final x in builtIn) tile(x, locked: true)])),
        ],
      ),
    );
  }
}

class _CategoryForm extends StatefulWidget {
  const _CategoryForm({this.initial});
  final Category? initial;

  @override
  State<_CategoryForm> createState() => _CategoryFormState();
}

class _CategoryFormState extends State<_CategoryForm> {
  late final _name = TextEditingController(text: widget.initial?.name);
  late String _icon = widget.initial?.icon ?? 'category';
  late int _color = widget.initial?.color ?? AppIcons.palette[1];
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Center(child: IconTile.tinted(AppIcons.of(_icon), Color(_color), size: 64)),
      const SizedBox(height: AppSpacing.md),
      TextField(
        controller: _name,
        autofocus: widget.initial == null,
        textCapitalization: TextCapitalization.sentences,
        maxLength: 40,
        decoration: InputDecoration(hintText: 'Category name', errorText: _error, counterText: ''),
      ),
      const SizedBox(height: AppSpacing.md),
      Text('Color', style: context.text.labelMedium),
      const SizedBox(height: AppSpacing.xs),
      Wrap(spacing: 10, runSpacing: 10, children: [
        for (final col in AppIcons.palette)
          Semantics(
            button: true,
            selected: col == _color,
            label: 'Color',
            child: GestureDetector(
              onTap: () => setState(() => _color = col),
              child: Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: Color(col),
                  shape: BoxShape.circle,
                  border: Border.all(color: col == _color ? c.textPrimary : Colors.transparent, width: 3),
                ),
              ),
            ),
          ),
      ]),
      const SizedBox(height: AppSpacing.md),
      Text('Icon', style: context.text.labelMedium),
      const SizedBox(height: AppSpacing.xs),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final key in AppIcons.categoryChoices)
          Semantics(
            button: true,
            selected: key == _icon,
            label: key,
            child: InkWell(
              borderRadius: AppRadius.smAll,
              onTap: () => setState(() => _icon = key),
              child: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: key == _icon ? Color(_color).withValues(alpha: 0.16) : c.surfaceMuted,
                  borderRadius: AppRadius.smAll,
                  border: Border.all(color: key == _icon ? Color(_color) : Colors.transparent, width: 1.5),
                ),
                child: Icon(AppIcons.of(key), size: 22, color: key == _icon ? Color(_color) : c.textSecondary),
              ),
            ),
          ),
      ]),
      const SizedBox(height: AppSpacing.lg),
      PrimaryButton(
        label: 'Save',
        onPressed: () {
          if (_name.text.trim().isEmpty) {
            setState(() => _error = 'Please enter a name');
            return;
          }
          Navigator.pop(context, (_name.text.trim(), _icon, _color));
        },
      ),
    ]);
  }
}
