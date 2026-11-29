import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_dimens.dart';
import '../../../core/database/app_database.dart';
import '../../../core/widgets/app_buttons.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/app_text_field.dart';
import '../../items/data/catalog_provider.dart';
import '../../items/presentation/widgets/item_picker.dart';
import '../../locations/presentation/widgets/location_picker.dart';
import '../../organizer/presentation/widgets/organizer_widgets.dart';
import '../data/shopping_repository.dart';

Future<void> showShoppingEditor(BuildContext context, {ShoppingItem? existing}) =>
    showAppSheet<void>(context, title: existing == null ? 'Add to shopping list' : 'Edit entry', builder: (_) => _ShoppingEditor(existing: existing));

class _ShoppingEditor extends ConsumerStatefulWidget {
  const _ShoppingEditor({this.existing});
  final ShoppingItem? existing;

  @override
  ConsumerState<_ShoppingEditor> createState() => _ShoppingEditorState();
}

class _ShoppingEditorState extends ConsumerState<_ShoppingEditor> {
  final _form = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.existing?.title);
  late final _notes = TextEditingController(text: widget.existing?.notes);
  late int _qty = widget.existing?.quantity ?? 1;
  late String _reason = widget.existing?.reason ?? 'new';
  late String? _itemId = widget.existing?.itemId;
  late String? _categoryId = widget.existing?.categoryId;
  bool _saving = false;

  @override
  void dispose() {
    _title.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    final ok = await runGuarded(
      context,
      () => ref.read(shoppingRepositoryProvider).save(
            id: widget.existing?.id,
            title: _title.text,
            quantity: _qty,
            reason: _reason,
            itemId: _itemId,
            categoryId: _categoryId,
            notes: _notes.text,
          ),
      success: widget.existing == null ? 'Added to your list' : 'Entry updated',
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final catalog = ref.watch(catalogValueProvider);
    final item = _itemId == null ? null : catalog.byId[_itemId];
    final c = context.colors;
    return Form(
      key: _form,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        AppTextField(
          label: 'What do you need?',
          requiredField: true,
          controller: _title,
          autofocus: widget.existing == null,
          textCapitalization: TextCapitalization.sentences,
          validator: (v) => (v ?? '').trim().isEmpty ? 'Please enter an item' : null,
        ),
        const SizedBox(height: AppSpacing.md),
        Row(children: [
          Text('Quantity', style: context.text.labelMedium),
          const Spacer(),
          IconButton.outlined(tooltip: 'Less', onPressed: _qty > 1 ? () => setState(() => _qty--) : null, icon: const Icon(Icons.remove_rounded)),
          SizedBox(width: 40, child: Text('$_qty', textAlign: TextAlign.center, style: context.text.titleMedium)),
          IconButton.outlined(tooltip: 'More', onPressed: () => setState(() => _qty++), icon: const Icon(Icons.add_rounded)),
        ]),
        const SizedBox(height: AppSpacing.md),
        ChoiceChips<String>(
          label: 'Reason',
          options: [for (final r in ShoppingReasons.all) (r, ShoppingReasons.label(r))],
          value: _reason,
          onChanged: (r) => setState(() => _reason = r),
        ),
        const SizedBox(height: AppSpacing.md),
        AppDropdown<String?>(
          label: 'Category (optional)',
          icon: Icons.category_rounded,
          value: _categoryId,
          items: [(null, 'No category'), for (final cat in catalog.categories) (cat.id, cat.name)],
          onChanged: (v) => setState(() => _categoryId = v),
        ),
        const SizedBox(height: AppSpacing.md),
        LinkedItemField(
          label: 'Replaces item (optional)',
          item: item,
          onPick: () async {
            final id = await pickItem(context, title: 'Which item does it replace?');
            if (id == null) return;
            setState(() {
              _itemId = id;
              _categoryId ??= catalog.byId[id]?.item.categoryId;
              if (_title.text.trim().isEmpty) _title.text = catalog.byId[id]?.name ?? '';
            });
          },
          onClear: () => setState(() => _itemId = null),
        ),
        const SizedBox(height: AppSpacing.md),
        AppTextField(label: 'Notes (optional)', controller: _notes, maxLength: 200, hint: 'Brand, size, shop…'),
        const SizedBox(height: AppSpacing.lg),
        PrimaryButton(label: widget.existing == null ? 'Add to list' : 'Save', isLoading: _saving, onPressed: _save),
        if (widget.existing == null) ...[
          const SizedBox(height: AppSpacing.xs),
          Text('Tip: tap the list icon at the top to add an item that needs replacing.', style: context.text.bodySmall?.copyWith(color: c.textSecondaryStrong), textAlign: TextAlign.center),
        ],
      ]),
    );
  }
}

/// Asks how to record a purchase (add to inventory, link, or just mark).
Future<void> showPurchaseSheet(BuildContext context, ShoppingItem s) =>
    showAppSheet<void>(context, title: 'Bought “${s.title}”?', builder: (_) => _PurchaseSheet(entry: s));

class _PurchaseSheet extends ConsumerWidget {
  const _PurchaseSheet({required this.entry});
  final ShoppingItem entry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(shoppingRepositoryProvider);
    Widget option(IconData icon, String title, String subtitle, Future<void> Function() action) => Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.sm),
          child: AppCard(
            onTap: action,
            child: Row(children: [
              IconTile(icon: icon),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, style: context.text.titleSmall),
                  Text(subtitle, style: context.text.bodySmall),
                ]),
              ),
              Icon(Icons.chevron_right_rounded, color: context.colors.textSecondary),
            ]),
          ),
        );
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      option(Icons.add_box_rounded, 'Add to my inventory', 'Create the item and choose where it’s stored', () async {
        final place = await pickLocation(context, allowUnassigned: true, title: 'Where will you keep it?');
        if (place == null || !context.mounted) return;
        final ok = await runGuarded(context, () => repo.purchaseIntoInventory(entry, place), success: '${entry.title} added to your inventory');
        if (ok && context.mounted) Navigator.pop(context);
      }),
      option(Icons.link_rounded, 'Link to an existing item', 'It’s already in your inventory', () async {
        final id = await pickItem(context, title: 'Link to which item?');
        if (id == null || !context.mounted) return;
        final ok = await runGuarded(context, () => repo.markPurchased(entry.id, linkedItemId: id), success: 'Marked as purchased');
        if (ok && context.mounted) Navigator.pop(context);
      }),
      option(Icons.check_circle_rounded, 'Just mark as purchased', 'Keep it off your inventory', () async {
        final ok = await runGuarded(context, () => repo.markPurchased(entry.id), success: 'Marked as purchased');
        if (ok && context.mounted) Navigator.pop(context);
      }),
    ]);
  }
}
