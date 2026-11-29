import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../../app/router/routes.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_dimens.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/widgets/app_buttons.dart';
import '../../../../core/widgets/app_feedback.dart';
import '../../../../core/widgets/app_text_field.dart';
import '../../../../core/widgets/app_top_bar.dart';
import '../../../../core/widgets/state_widgets.dart';
import '../../../locations/domain/location_index.dart';
import '../../../locations/presentation/widgets/location_picker.dart';
import '../../data/catalog_provider.dart';
import '../../data/item_repository.dart';
import '../../domain/catalog.dart';
import '../../domain/item_draft.dart';
import '../widgets/edit/category_selector.dart';
import '../widgets/edit/details_section.dart';
import '../widgets/edit/duplicate_sheet.dart';
import '../widgets/edit/form_section.dart';
import '../widgets/edit/photo_section.dart';
import '../widgets/edit/place_suggestions_row.dart';

/// Create (itemId == null) or edit an item.
class ItemEditPage extends ConsumerStatefulWidget {
  const ItemEditPage({super.key, this.itemId, this.initialPlace, this.initialName, this.initialCategoryId});
  final String? itemId;
  final ItemPlace? initialPlace;
  final String? initialName;
  final String? initialCategoryId;

  @override
  ConsumerState<ItemEditPage> createState() => _ItemEditPageState();
}

class _ItemEditPageState extends ConsumerState<ItemEditPage> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _description = TextEditingController();
  late final DetailsControllers _details = DetailsControllers();

  ItemView? _original;
  bool _loaded = false;
  bool _saving = false;
  bool _dirty = false;

  String? _categoryId;
  ItemPlace _place = const ItemPlace.none();
  int _quantity = 1;
  String _condition = 'good';
  bool _favorite = false;
  List<String> _tags = [];
  final List<NewImage> _newImages = [];
  final Set<String> _removedImages = {};

  bool get _isNew => widget.itemId == null;

  @override
  void initState() {
    super.initState();
    for (final c in [_name, _description, ..._details.all]) {
      c.addListener(_markDirty);
    }
  }

  void _markDirty() {
    if (_loaded && !_dirty) setState(() => _dirty = true);
  }

  void _load(Catalog catalog) {
    if (_loaded) return;
    if (_isNew) {
      _name.text = widget.initialName ?? '';
      _place = widget.initialPlace ?? const ItemPlace.none();
      _categoryId = widget.initialCategoryId;
      _details.currency.text = NumberFormat.simpleCurrency().currencyName ?? '';
    } else {
      final v = catalog.byId[widget.itemId];
      if (v == null) return;
      _original = v;
      final i = v.item;
      _name.text = i.name;
      _description.text = i.description ?? '';
      _categoryId = i.categoryId;
      _place = v.place;
      _quantity = i.quantity;
      _condition = i.condition;
      _favorite = v.isFavorite;
      _tags = v.tags.map((t) => t.name).toList();
      _details.load(i);
    }
    _loaded = true;
  }

  @override
  void dispose() {
    for (final c in [_name, _description]) {
      c.dispose();
    }
    _details.dispose();
    super.dispose();
  }

  void _set(VoidCallback fn) => setState(() {
        fn();
        _dirty = true;
      });

  ItemDraft _draft() => ItemDraft(
        id: widget.itemId,
        name: _name.text,
        description: _description.text,
        categoryId: _categoryId,
        place: _place,
        quantity: _quantity,
        condition: _condition,
        purchaseDate: _details.purchaseDate,
        purchasePrice: double.tryParse(_details.price.text.replaceAll(',', '.').trim()),
        currency: _details.currency.text,
        serialNumber: _details.serial.text,
        warrantyExpiresOn: _details.warranty,
        expiresOn: _details.expiry,
        notes: _details.notes.text,
        tags: _tags,
        favorite: _favorite,
        newImages: _newImages,
        removedImageIds: _removedImages.toList(),
      );

  Future<void> _save() async {
    if (_saving) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final draft = _draft();
    final err = draft.validate();
    if (err != null) {
      AppFeedback.error(context, err);
      return;
    }
    final catalog = ref.read(catalogValueProvider);
    if (_isNew) {
      final dups = findPossibleDuplicates(catalog, name: draft.name, categoryId: draft.categoryId, serialNumber: draft.serialNumber);
      if (dups.isNotEmpty) {
        final choice = await showDuplicateSheet(context, dups);
        if (!mounted || choice == null) return;
        if (choice.$1 == DuplicateChoice.viewExisting) {
          context.push(Routes.item(choice.$2!.id));
          return;
        }
      }
    }
    var place = _place;
    if (!place.isAssigned) {
      final choose = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Save without a location?'),
          content: const Text('You can add where it’s stored later. Unassigned items are listed under “Unassigned”.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Save as unassigned')),
            TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Choose location')),
          ],
        ),
      );
      if (!mounted || choose == null) return;
      if (choose) {
        final picked = await pickLocation(context);
        if (!mounted || picked == null) return;
        place = picked;
        setState(() => _place = picked);
      }
    }
    setState(() => _saving = true);
    try {
      final id = await ref.read(itemRepositoryProvider).save(_draft());
      if (!mounted) return;
      _dirty = false;
      HapticFeedback.mediumImpact();
      AppFeedback.success(context, _isNew ? '“${_name.text.trim()}” saved' : 'Changes saved');
      if (_isNew) {
        context.pushReplacement(Routes.item(id));
      } else {
        context.pop();
      }
    } catch (e) {
      if (mounted) AppFeedback.error(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(catalogProvider);
    final catalog = async.value;
    if (catalog != null) _load(catalog);
    final h = AppSpacing.screen(context);

    Widget body;
    if (catalog == null) {
      body = const LoadingWidget();
    } else if (!_isNew && _original == null) {
      body = EmptyStateWidget(icon: Icons.search_off_rounded, title: 'Item not found', message: 'It may have been deleted.', actionLabel: 'Back', onAction: () => context.pop());
    } else {
      final existing = (_original?.images ?? const <ItemImage>[]).where((i) => !_removedImages.contains(i.id)).toList();
      body = Form(
        key: _formKey,
        child: ListView(
          padding: EdgeInsets.fromLTRB(h, AppSpacing.xs, h, AppSpacing.xxl),
          children: [
            FormSection(
              title: 'Photos',
              subtitle: 'The first photo is the cover',
              icon: Icons.photo_library_rounded,
              children: [
                PhotoStrip(
                  kind: 'photo',
                  large: true,
                  existing: existing.where((i) => i.kind == 'photo').toList(),
                  added: _newImages.where((i) => i.kind == 'photo').toList(),
                  onAdd: (l) => _set(() => _newImages.addAll(l)),
                  onRemoveExisting: (id) => _set(() => _removedImages.add(id)),
                  onRemoveAdded: (i) => _set(() => _newImages.remove(_newImages.where((x) => x.kind == 'photo').elementAt(i))),
                  onMakeCoverExisting: (id) => runGuarded(context, () => ref.read(itemRepositoryProvider).setCover(widget.itemId!, id), success: 'Cover photo updated'),
                  onMakeCoverAdded: (i) => _set(() {
                    final img = _newImages.where((x) => x.kind == 'photo').elementAt(i);
                    _newImages
                      ..remove(img)
                      ..insert(0, img);
                  }),
                ),
              ],
            ),
            FormSection(title: 'Basics', icon: Icons.label_rounded, children: [
              AppTextField(
                label: 'Item name',
                requiredField: true,
                controller: _name,
                autofocus: _isNew && (widget.initialName?.isEmpty ?? true),
                hint: 'e.g. Passport',
                maxLength: 80,
                textCapitalization: TextCapitalization.sentences,
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Item name is required' : null,
              ),
              CategorySelector(categories: catalog.categories, value: _categoryId, onChanged: (v) => _set(() => _categoryId = v)),
              AppTextField(label: 'Description', controller: _description, hint: 'Colour, size, model…', maxLines: 3, minLines: 2, maxLength: 1000),
              QuantityStepper(value: _quantity, onChanged: (v) => _set(() => _quantity = v)),
              ConditionChips(value: _condition, onChanged: (v) => _set(() => _condition = v)),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                secondary: Icon(_favorite ? Icons.favorite_rounded : Icons.favorite_border_rounded, color: context.colors.error),
                title: const Text('Favorite'),
                subtitle: const Text('Show on your dashboard for quick access'),
                value: _favorite,
                onChanged: (v) => _set(() => _favorite = v),
              ),
            ]),
            FormSection(title: 'Location', icon: Icons.place_rounded, children: [
              PlaceField(place: _place, onChanged: (p) => _set(() => _place = p)),
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: _name,
                builder: (_, value, _) => PlaceSuggestionsRow(
                  catalog: catalog,
                  categoryId: _categoryId,
                  name: value.text,
                  current: _place,
                  onPick: (p) => _set(() => _place = p),
                ),
              ),
            ]),
            DetailsSection(
              controllers: _details,
              tags: _tags,
              tagSuggestions: catalog.tags.map((t) => t.name).toList(),
              onTags: (t) => _set(() => _tags = t),
              onChanged: () => _set(() {}),
              initiallyExpanded: !_isNew && _details.hasAny,
            ),
            FormSection(
              title: 'Receipts & warranty',
              subtitle: 'Photos of receipts or warranty cards',
              icon: Icons.receipt_long_rounded,
              children: [
                for (final kind in ['receipt', 'warranty'])
                  Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(kind == 'receipt' ? 'Receipts' : 'Warranty cards', style: context.text.labelMedium),
                    const SizedBox(height: AppSpacing.xs),
                    PhotoStrip(
                      kind: kind,
                      existing: existing.where((i) => i.kind == kind).toList(),
                      added: _newImages.where((i) => i.kind == kind).toList(),
                      onAdd: (l) => _set(() => _newImages.addAll(l)),
                      onRemoveExisting: (id) => _set(() => _removedImages.add(id)),
                      onRemoveAdded: (i) => _set(() => _newImages.remove(_newImages.where((x) => x.kind == kind).elementAt(i))),
                    ),
                  ]),
              ],
            ),
          ],
        ),
      );
    }

    return PopScope(
      canPop: !_dirty || _saving,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final leave = await ConfirmationDialog.show(
          context,
          title: 'Discard changes?',
          message: 'Your unsaved changes will be lost.',
          confirmLabel: 'Discard',
          destructive: true,
          icon: Icons.edit_off_rounded,
        );
        if (leave && context.mounted) {
          _dirty = false;
          context.pop();
        }
      },
      child: Scaffold(
        appBar: AppTopBar(title: _isNew ? 'Add item' : 'Edit item'),
        body: body,
        bottomNavigationBar: catalog == null || (!_isNew && _original == null)
            ? null
            : BottomActionBar(
                child: PrimaryButton(
                  label: _isNew ? 'Save item' : 'Save changes',
                  icon: Icons.check_rounded,
                  isLoading: _saving,
                  onPressed: _save,
                ),
              ),
      ),
    );
  }
}

/// Condition choice chips.
class ConditionChips extends StatelessWidget {
  const ConditionChips({super.key, required this.value, required this.onChanged});
  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Condition', style: context.text.labelMedium),
      const SizedBox(height: AppSpacing.xs),
      Wrap(spacing: AppSpacing.xs, runSpacing: AppSpacing.xs, children: [
        for (final k in ItemConditions.all)
          ChoiceChip(
            label: Text(ItemConditions.label(k)),
            selected: value == k,
            labelStyle: context.text.labelMedium?.copyWith(color: value == k ? c.onPrimary : c.textPrimary),
            onSelected: (_) => onChanged(k),
          ),
      ]),
    ]);
  }
}
