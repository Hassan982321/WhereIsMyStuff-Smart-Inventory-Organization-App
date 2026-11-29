import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_dimens.dart';
import '../../../core/services/notification_service.dart';
import '../../../core/widgets/app_buttons.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/app_text_field.dart';
import '../../../core/widgets/app_top_bar.dart';
import '../../../core/widgets/state_widgets.dart';
import '../../items/data/catalog_provider.dart';
import '../../items/presentation/widgets/item_picker.dart';
import '../../organizer/presentation/widgets/organizer_widgets.dart';
import '../data/reminder_repository.dart';
import 'widgets/reminder_card.dart';

class ReminderEditPage extends ConsumerStatefulWidget {
  const ReminderEditPage({super.key, this.reminderId, this.itemId, this.type});
  final String? reminderId;
  final String? itemId;
  final String? type;

  @override
  ConsumerState<ReminderEditPage> createState() => _ReminderEditPageState();
}

class _ReminderEditPageState extends ConsumerState<ReminderEditPage> {
  final _form = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _notes = TextEditingController();
  String _type = ReminderTypes.custom;
  String? _itemId;
  DateTime _date = DateTime.now().add(const Duration(days: 1));
  TimeOfDay _time = const TimeOfDay(hour: 9, minute: 0);
  String _repeat = 'none';
  int _lead = 0;
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final id = widget.reminderId;
    if (id != null) {
      final r = await ref.read(reminderRepositoryProvider).byId(id);
      if (r != null) {
        final l = r.remindAt.toLocal();
        _title.text = r.title;
        _notes.text = r.notes ?? '';
        _type = r.type;
        _itemId = r.itemId;
        _date = l;
        _time = TimeOfDay(hour: l.hour, minute: l.minute);
        _repeat = r.repeat;
        _lead = r.leadDays;
      }
    } else {
      if (widget.type != null && ReminderTypes.editable.contains(widget.type)) _type = widget.type!;
      if (widget.itemId != null) _applyItem(widget.itemId!);
    }
    if (mounted) setState(() => _loading = false);
  }

  void _applyItem(String itemId) {
    _itemId = itemId;
    final v = ref.read(catalogValueProvider).byId[itemId];
    if (v == null) return;
    if (_type == ReminderTypes.custom) {
      if (v.item.warrantyExpiresOn != null) {
        _type = ReminderTypes.warranty;
      } else if (v.item.expiresOn != null) {
        _type = ReminderTypes.expiry;
      }
    }
    final d = _type == ReminderTypes.warranty ? v.item.warrantyExpiresOn : (_type == ReminderTypes.expiry ? v.item.expiresOn : null);
    if (d != null) {
      _date = d.toLocal();
      if (_lead == 0) _lead = 30;
    }
    if (_title.text.trim().isEmpty || _title.text.contains(':')) _title.text = '${ReminderTypes.label(_type)}: ${v.name}';
  }

  @override
  void dispose() {
    _title.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    final when = DateTime(_date.year, _date.month, _date.day, _time.hour, _time.minute);
    final ok = await runGuarded(context, () async {
      await ref.read(reminderRepositoryProvider).save(
            id: widget.reminderId,
            type: _type,
            title: _title.text,
            itemId: _itemId,
            remindAt: when,
            repeat: _repeat,
            leadDays: _lead,
            notes: _notes.text,
          );
    });
    if (!mounted) return;
    setState(() => _saving = false);
    if (!ok) return;
    final notif = ref.read(notificationServiceProvider);
    if (!await notif.areEnabled() && mounted) {
      final turnOn = await showAppSheet<bool>(context, title: 'Turn on notifications?', builder: (ctx) => const _PermissionAsk());
      if (turnOn == true) {
        final granted = await notif.requestPermission();
        if (!granted && mounted) AppFeedback.info(context, 'Reminder saved. Notifications are off — you can enable them in Settings.');
      }
    }
    if (mounted) {
      AppFeedback.success(context, widget.reminderId == null ? 'Reminder created' : 'Reminder updated');
      context.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final item = _itemId == null ? null : ref.watch(itemViewProvider(_itemId!));
    final when = DateTime(_date.year, _date.month, _date.day, _time.hour, _time.minute);
    final past = when.isBefore(DateTime.now()) && _repeat == 'none';
    return Scaffold(
      appBar: AppTopBar(title: widget.reminderId == null ? 'New reminder' : 'Edit reminder'),
      bottomNavigationBar: BottomActionBar(
        child: PrimaryButton(label: 'Save reminder', icon: Icons.check_rounded, isLoading: _saving, onPressed: _loading ? null : _save),
      ),
      body: _loading
          ? const LoadingWidget()
          : Form(
              key: _form,
              child: ListView(
                padding: EdgeInsets.fromLTRB(AppSpacing.screen(context), AppSpacing.xs, AppSpacing.screen(context), AppSpacing.xl),
                children: [
                  FormSection(title: 'What', icon: Icons.notifications_active_rounded, children: [
                    ChoiceChips<String>(
                      label: 'Type',
                      options: [for (final t in ReminderTypes.editable) (t, ReminderTypes.label(t))],
                      icons: {for (final t in ReminderTypes.editable) t: reminderIcon(t)},
                      value: _type,
                      onChanged: (t) => setState(() {
                        _type = t;
                        if (_itemId != null) _applyItem(_itemId!);
                      }),
                    ),
                    AppTextField(
                      label: 'Title',
                      requiredField: true,
                      controller: _title,
                      maxLength: 80,
                      textCapitalization: TextCapitalization.sentences,
                      validator: (v) => (v ?? '').trim().isEmpty ? 'Please enter a title' : null,
                    ),
                    LinkedItemField(
                      item: item,
                      onPick: () async {
                        final id = await pickItem(context, title: 'Link an item');
                        if (id != null) setState(() => _applyItem(id));
                      },
                      onClear: () => setState(() => _itemId = null),
                    ),
                  ]),
                  FormSection(title: 'When', icon: Icons.event_rounded, children: [
                    Row(children: [
                      Expanded(
                        child: DateField(
                          label: 'Date',
                          value: _date,
                          firstDate: DateTime(2000),
                          onChanged: (d) => setState(() => _date = (d ?? DateTime.now()).toLocal()),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(child: TimeField(label: 'Time', value: _time, onChanged: (t) => setState(() => _time = t))),
                    ]),
                    if (past) StatusPill.warning(context, 'This date is in the past', icon: Icons.info_outline_rounded),
                    AppDropdown<String>(
                      label: 'Repeat',
                      icon: Icons.repeat_rounded,
                      value: _repeat,
                      items: [for (final r in ReminderRepeats.all) (r, ReminderRepeats.label(r))],
                      onChanged: (v) => setState(() => _repeat = v),
                    ),
                    ChoiceChips<int>(
                      label: 'Notify me',
                      options: const [(0, 'On the day'), (1, '1 day before'), (7, '1 week before'), (30, '30 days before')],
                      value: const [0, 1, 7, 30].contains(_lead) ? _lead : 0,
                      onChanged: (v) => setState(() => _lead = v),
                    ),
                  ]),
                  FormSection(title: 'Notes', icon: Icons.notes_rounded, children: [
                    AppTextField(label: 'Notes (optional)', controller: _notes, maxLines: 4, minLines: 2, maxLength: 500),
                  ]),
                ],
              ),
            ),
    );
  }
}

class _PermissionAsk extends StatelessWidget {
  const _PermissionAsk();

  @override
  Widget build(BuildContext context) {
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('Your reminder is saved. Allow notifications so WhereIsMyStuff can alert you at the right time.',
          style: context.text.bodyMedium?.copyWith(color: context.colors.textSecondaryStrong)),
      const SizedBox(height: AppSpacing.lg),
      PrimaryButton(label: 'Turn on notifications', icon: Icons.notifications_active_rounded, onPressed: () => Navigator.pop(context, true)),
      const SizedBox(height: AppSpacing.xs),
      TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Not now')),
    ]);
  }
}
