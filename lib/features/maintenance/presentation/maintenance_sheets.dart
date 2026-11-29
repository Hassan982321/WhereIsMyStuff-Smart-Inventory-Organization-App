import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_dimens.dart';
import '../../../core/database/app_database.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/app_buttons.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/app_text_field.dart';
import '../../items/data/catalog_provider.dart';
import '../../items/presentation/widgets/item_picker.dart';
import '../../organizer/presentation/widgets/organizer_widgets.dart';
import '../data/maintenance_repository.dart';

Future<String?> showTaskEditor(BuildContext context, {MaintenanceTask? task, String? itemId}) => showAppSheet<String>(
      context,
      title: task == null ? 'New maintenance task' : 'Edit task',
      builder: (_) => _TaskEditor(task: task, itemId: itemId),
    );

class _TaskEditor extends ConsumerStatefulWidget {
  const _TaskEditor({this.task, this.itemId});
  final MaintenanceTask? task;
  final String? itemId;

  @override
  ConsumerState<_TaskEditor> createState() => _TaskEditorState();
}

class _TaskEditorState extends ConsumerState<_TaskEditor> {
  final _form = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.task?.title);
  late final _custom = TextEditingController(text: widget.task?.intervalDays?.toString());
  late final _notes = TextEditingController(text: widget.task?.notes);
  late String? _itemId = widget.task?.itemId ?? widget.itemId;
  late int? _interval = widget.task?.intervalDays ?? 90;
  late DateTime? _lastDone = widget.task?.lastDoneOn;
  late DateTime? _nextDue = widget.task?.nextDueOn;
  late bool _manualNext = widget.task != null && widget.task!.intervalDays == null && widget.task!.nextDueOn != null;
  bool _saving = false;

  static const _presets = [30, 90, 180, 365];

  @override
  void dispose() {
    _title.dispose();
    _custom.dispose();
    _notes.dispose();
    super.dispose();
  }

  DateTime? get _computedNext => _manualNext ? _nextDue : computeNextDue(_lastDone ?? DateTime.now(), _interval);

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    String? id;
    final ok = await runGuarded(context, () async {
      id = await ref.read(maintenanceRepositoryProvider).saveTask(
            id: widget.task?.id,
            title: _title.text,
            itemId: _itemId,
            intervalDays: _interval,
            lastDoneOn: _lastDone,
            nextDueOn: _computedNext,
            notes: _notes.text,
          );
    }, success: widget.task == null ? 'Maintenance task created' : 'Task updated');
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) Navigator.pop(context, id);
  }

  @override
  Widget build(BuildContext context) {
    final item = _itemId == null ? null : ref.watch(itemViewProvider(_itemId!));
    final isPreset = _interval != null && _presets.contains(_interval);
    return Form(
      key: _form,
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        AppTextField(
          label: 'Task',
          requiredField: true,
          controller: _title,
          hint: 'e.g. Replace AC filter',
          textCapitalization: TextCapitalization.sentences,
          validator: (v) => (v ?? '').trim().isEmpty ? 'Please name the task' : null,
        ),
        const SizedBox(height: AppSpacing.md),
        LinkedItemField(
          label: 'Appliance / item (optional)',
          item: item,
          onPick: () async {
            final id = await pickItem(context, title: 'Which item?');
            if (id != null) setState(() => _itemId = id);
          },
          onClear: () => setState(() => _itemId = null),
        ),
        const SizedBox(height: AppSpacing.md),
        ChoiceChips<int?>(
          label: 'Repeat every',
          options: const [(30, '1 month'), (90, '3 months'), (180, '6 months'), (365, '1 year'), (-1, 'Custom'), (null, 'Once')],
          value: _interval == null ? null : (isPreset ? _interval : -1),
          onChanged: (v) => setState(() {
            if (v == -1) {
              _interval = int.tryParse(_custom.text) ?? 14;
              _custom.text = '$_interval';
            } else {
              _interval = v;
            }
            _manualNext = v == null;
          }),
        ),
        if (_interval != null && !isPreset) ...[
          const SizedBox(height: AppSpacing.md),
          AppTextField(
            label: 'Interval in days',
            controller: _custom,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            onChanged: (v) => setState(() => _interval = int.tryParse(v)),
            validator: (v) => (int.tryParse(v ?? '') ?? 0) < 1 ? 'Enter at least 1 day' : null,
          ),
        ],
        const SizedBox(height: AppSpacing.md),
        DateField(label: 'Last done (optional)', value: _lastDone, lastDate: DateTime.now(), onChanged: (d) => setState(() => _lastDone = d)),
        const SizedBox(height: AppSpacing.md),
        if (_manualNext)
          DateField(label: 'Due on', value: _nextDue, onChanged: (d) => setState(() => _nextDue = d))
        else
          Text(
            _computedNext == null ? 'No due date' : 'Next due: ${Fmt.date(_computedNext)}',
            style: context.text.titleSmall?.copyWith(color: context.colors.primary),
          ),
        const SizedBox(height: AppSpacing.md),
        AppTextField(label: 'Notes (optional)', controller: _notes, maxLines: 2, maxLength: 300),
        const SizedBox(height: AppSpacing.lg),
        PrimaryButton(label: 'Save task', isLoading: _saving, onPressed: _save),
      ]),
    );
  }
}

Future<bool?> showLogServiceSheet(BuildContext context, MaintenanceTask task) =>
    showAppSheet<bool>(context, title: 'Log service — ${task.title}', builder: (_) => _LogService(task: task));

class _LogService extends ConsumerStatefulWidget {
  const _LogService({required this.task});
  final MaintenanceTask task;

  @override
  ConsumerState<_LogService> createState() => _LogServiceState();
}

class _LogServiceState extends ConsumerState<_LogService> {
  final _notes = TextEditingController();
  final _cost = TextEditingController();
  DateTime _date = DateTime.now();
  bool _saving = false;

  @override
  void dispose() {
    _notes.dispose();
    _cost.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final costText = _cost.text.trim().replaceAll(',', '.');
    final cost = costText.isEmpty ? null : double.tryParse(costText);
    if (costText.isNotEmpty && cost == null) {
      AppFeedback.error(context, 'Enter a valid cost');
      return;
    }
    setState(() => _saving = true);
    final ok = await runGuarded(
      context,
      () => ref.read(maintenanceRepositoryProvider).logService(widget.task.id, doneOn: _date, notes: _notes.text, cost: cost),
      success: 'Service logged',
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final next = computeNextDue(_date, widget.task.intervalDays);
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      DateField(label: 'Done on', value: _date, lastDate: DateTime.now(), onChanged: (d) => setState(() => _date = (d ?? DateTime.now()).toLocal())),
      const SizedBox(height: AppSpacing.md),
      AppTextField(
        label: 'Cost (optional)',
        controller: _cost,
        prefixIcon: Icons.payments_outlined,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
      ),
      const SizedBox(height: AppSpacing.md),
      AppTextField(label: 'What was done? (optional)', controller: _notes, maxLines: 3, minLines: 2, maxLength: 300),
      if (next != null) ...[
        const SizedBox(height: AppSpacing.sm),
        Text('Next due will be ${Fmt.date(next)}', style: context.text.bodySmall),
      ],
      const SizedBox(height: AppSpacing.lg),
      PrimaryButton(label: 'Save', icon: Icons.check_rounded, isLoading: _saving, onPressed: _save),
    ]);
  }
}
