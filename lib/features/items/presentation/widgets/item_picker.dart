import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_dimens.dart';
import '../../../../core/widgets/app_buttons.dart';
import '../../../../core/widgets/app_search_bar.dart';
import '../../../../core/widgets/state_widgets.dart';
import '../../../../core/utils/text_match.dart';
import '../../data/catalog_provider.dart';
import '../../domain/catalog.dart';
import 'item_widgets.dart';

/// Picks one item. Returns its id or null.
Future<String?> pickItem(BuildContext context, {String title = 'Choose an item', bool Function(ItemView)? filter}) async {
  final r = await pickItems(context, title: title, multiple: false, filter: filter);
  return r?.firstOrNull;
}

/// Picks one or more items. Returns ids or null when cancelled.
Future<List<String>?> pickItems(
  BuildContext context, {
  String title = 'Choose items',
  bool multiple = true,
  bool Function(ItemView)? filter,
  Set<String> initial = const {},
}) {
  return showModalBottomSheet<List<String>>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => FractionallySizedBox(
      heightFactor: 0.88,
      child: _ItemPicker(title: title, multiple: multiple, filter: filter, initial: initial),
    ),
  );
}

class _ItemPicker extends ConsumerStatefulWidget {
  const _ItemPicker({required this.title, required this.multiple, required this.filter, required this.initial});
  final String title;
  final bool multiple;
  final bool Function(ItemView)? filter;
  final Set<String> initial;

  @override
  ConsumerState<_ItemPicker> createState() => _ItemPickerState();
}

class _ItemPickerState extends ConsumerState<_ItemPicker> {
  final _search = TextEditingController();
  late final Set<String> _selected = {...widget.initial};
  String _q = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final catalog = ref.watch(catalogValueProvider);
    final h = AppSpacing.screen(context);
    final terms = tokenize(_q);
    final items = catalog.active.where((v) => widget.filter?.call(v) ?? true).where((v) {
      if (terms.isEmpty) return true;
      final tokens = tokenize('${v.name} ${v.path.join(' ')} ${v.category?.name ?? ''}');
      return terms.every((t) => tokens.any((x) => x.startsWith(t)));
    }).toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(padding: EdgeInsets.fromLTRB(h, 0, h, AppSpacing.sm), child: Text(widget.title, style: context.text.titleLarge)),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: h),
          child: AppSearchBar(controller: _search, heroTag: null, autofocus: false, onChanged: (v) => setState(() => _q = v)),
        ),
        const SizedBox(height: AppSpacing.xs),
        Expanded(
          child: items.isEmpty
              ? const EmptyStateWidget(compact: true, icon: Icons.inventory_2_rounded, title: 'No items found', message: 'Add items first, or try another search.')
              : ListView.builder(
                  padding: EdgeInsets.symmetric(horizontal: h - 8, vertical: 4),
                  itemCount: items.length,
                  itemBuilder: (_, i) {
                    final v = items[i];
                    return ItemListTile(
                      view: v,
                      selectionMode: widget.multiple,
                      selected: _selected.contains(v.id),
                      trailing: widget.multiple ? const SizedBox.shrink() : null,
                      onTap: () {
                        if (!widget.multiple) {
                          Navigator.pop(context, [v.id]);
                          return;
                        }
                        setState(() => _selected.contains(v.id) ? _selected.remove(v.id) : _selected.add(v.id));
                      },
                    );
                  },
                ),
        ),
        if (widget.multiple)
          Container(
            decoration: BoxDecoration(border: Border(top: BorderSide(color: context.colors.border))),
            padding: EdgeInsets.fromLTRB(h, AppSpacing.sm, h, AppSpacing.sm + MediaQuery.paddingOf(context).bottom),
            child: PrimaryButton(
              label: _selected.isEmpty ? 'Select items' : 'Done (${_selected.length})',
              onPressed: _selected.isEmpty ? null : () => Navigator.pop(context, _selected.toList()),
            ),
          ),
      ],
    );
  }
}
