import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_dimens.dart';
import '../../../core/widgets/app_buttons.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/app_text_field.dart';
import '../../../core/widgets/app_top_bar.dart';
import '../../../core/widgets/state_widgets.dart';
import '../../items/data/catalog_provider.dart';
import '../../items/presentation/widgets/item_picker.dart';
import '../../organizer/presentation/widgets/organizer_widgets.dart';
import '../data/loan_repository.dart';

class LoanEditPage extends ConsumerStatefulWidget {
  const LoanEditPage({super.key, this.loanId, this.itemId});
  final String? loanId;
  final String? itemId;

  @override
  ConsumerState<LoanEditPage> createState() => _LoanEditPageState();
}

class _LoanEditPageState extends ConsumerState<LoanEditPage> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _contact = TextEditingController();
  final _notes = TextEditingController();
  String? _itemId;
  DateTime _lentOn = DateTime.now();
  DateTime? _dueOn;
  bool _loading = true;
  bool _saving = false;
  bool _itemError = false;

  bool get _isEdit => widget.loanId != null;

  @override
  void initState() {
    super.initState();
    _itemId = widget.itemId;
    _load();
  }

  Future<void> _load() async {
    if (widget.loanId != null) {
      final l = await ref.read(loanRepositoryProvider).byId(widget.loanId!);
      if (l != null) {
        _itemId = l.itemId;
        _name.text = l.borrowerName;
        _contact.text = l.borrowerContact ?? '';
        _notes.text = l.notes ?? '';
        _lentOn = l.lentOn.toLocal();
        _dueOn = l.dueOn?.toLocal();
      }
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  void dispose() {
    _name.dispose();
    _contact.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final valid = _form.currentState!.validate();
    setState(() => _itemError = _itemId == null);
    if (!valid || _itemId == null) return;
    setState(() => _saving = true);
    final ok = await runGuarded(
      context,
      () => ref.read(loanRepositoryProvider).save(
            id: widget.loanId,
            itemId: _itemId!,
            borrowerName: _name.text,
            borrowerContact: _contact.text,
            lentOn: _lentOn,
            dueOn: _dueOn,
            notes: _notes.text,
          ),
      success: _isEdit ? 'Lending record updated' : 'Lent — you’ll be reminded when it’s due',
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final item = _itemId == null ? null : ref.watch(itemViewProvider(_itemId!));
    return Scaffold(
      appBar: AppTopBar(title: _isEdit ? 'Edit lending record' : 'Lend an item'),
      bottomNavigationBar: BottomActionBar(
        child: PrimaryButton(label: _isEdit ? 'Save changes' : 'Lend item', icon: Icons.handshake_rounded, isLoading: _saving, onPressed: _loading ? null : _save),
      ),
      body: _loading
          ? const LoadingWidget()
          : Form(
              key: _form,
              child: ListView(
                padding: EdgeInsets.fromLTRB(AppSpacing.screen(context), AppSpacing.xs, AppSpacing.screen(context), AppSpacing.xl),
                children: [
                  FormSection(title: 'Item', icon: Icons.inventory_2_rounded, children: [
                    LinkedItemField(
                      label: 'Item being lent *',
                      item: item,
                      locked: _isEdit,
                      onPick: () async {
                        final id = await pickItem(context, title: 'Which item?', filter: (v) => v.activeLoan == null);
                        if (id != null) setState(() => _itemId = id);
                      },
                      onClear: () => setState(() => _itemId = null),
                    ),
                    if (_itemError) Text('Choose the item you are lending', style: context.text.bodySmall?.copyWith(color: Theme.of(context).colorScheme.error)),
                  ]),
                  FormSection(title: 'Borrower', icon: Icons.person_rounded, children: [
                    AppTextField(
                      label: 'Name',
                      requiredField: true,
                      controller: _name,
                      textCapitalization: TextCapitalization.words,
                      prefixIcon: Icons.person_outline_rounded,
                      validator: (v) => (v ?? '').trim().isEmpty ? 'Who borrowed it?' : null,
                    ),
                    AppTextField(label: 'Phone or email (optional)', controller: _contact, prefixIcon: Icons.contact_phone_outlined, keyboardType: TextInputType.emailAddress),
                  ]),
                  FormSection(title: 'Dates', icon: Icons.event_rounded, children: [
                    DateField(label: 'Lent on', value: _lentOn, lastDate: DateTime.now().add(const Duration(days: 1)), onChanged: (d) => setState(() => _lentOn = (d ?? DateTime.now()).toLocal())),
                    DateField(label: 'Expected return (optional)', value: _dueOn, hint: 'No return date', onChanged: (d) => setState(() => _dueOn = d?.toLocal())),
                    Wrap(spacing: AppSpacing.xs, children: [
                      for (final days in const [3, 7, 14, 30])
                        ActionChip(label: Text('+$days days'), onPressed: () => setState(() => _dueOn = _lentOn.add(Duration(days: days)))),
                    ]),
                  ]),
                  FormSection(title: 'Notes', icon: Icons.notes_rounded, children: [
                    AppTextField(label: 'Notes (optional)', controller: _notes, maxLines: 3, minLines: 2, maxLength: 500),
                  ]),
                ],
              ),
            ),
    );
  }
}
