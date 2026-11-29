import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_dimens.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/errors/failure.dart';
import '../../../../core/widgets/app_buttons.dart';
import '../../../../core/widgets/app_feedback.dart';
import '../../../../core/widgets/app_icons.dart';
import '../../../../core/widgets/app_text_field.dart';
import '../../data/location_repository.dart';
import 'location_picker.dart';

/// Create or edit a home. Returns the home id when saved.
Future<String?> showHomeEditor(BuildContext context, {Home? home}) =>
    showAppSheet<String>(context, title: home == null ? 'New home' : 'Edit home', builder: (_) => _HomeForm(home: home));

/// Create or edit a room. Returns the room id when saved.
Future<String?> showRoomEditor(BuildContext context, {String? homeId, Room? room}) => showAppSheet<String>(
      context,
      title: room == null ? 'New room' : 'Edit room',
      builder: (_) => _RoomForm(homeId: homeId, room: room),
    );

/// Create or edit a container. Returns the container id when saved.
Future<String?> showSpotEditor(BuildContext context, {String? roomId, String? parentId, StorageLocation? spot, String initialKind = 'cupboard'}) =>
    showAppSheet<String>(
      context,
      title: spot == null ? 'New container' : 'Edit container',
      builder: (_) => _SpotForm(roomId: roomId, parentId: parentId, spot: spot, initialKind: initialKind),
    );

class _ErrorText extends StatelessWidget {
  const _ErrorText(this.error);
  final String? error;

  @override
  Widget build(BuildContext context) => error == null
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(top: AppSpacing.sm),
          child: Text(error!, style: context.text.bodySmall?.copyWith(color: context.colors.errorStrong)),
        );
}

/// Choice grid of icons.
class IconChoiceGrid extends StatelessWidget {
  const IconChoiceGrid({super.key, required this.choices, required this.value, required this.onChanged, this.accent});
  final List<String> choices;
  final String value;
  final ValueChanged<String> onChanged;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final a = accent ?? c.primary;
    return Wrap(spacing: AppSpacing.xs, runSpacing: AppSpacing.xs, children: [
      for (final k in choices)
        Semantics(
          button: true,
          selected: k == value,
          label: k,
          excludeSemantics: true,
          child: InkWell(
            borderRadius: AppRadius.smAll,
            onTap: () => onChanged(k),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: k == value ? a.withValues(alpha: 0.16) : c.surfaceMuted,
                borderRadius: AppRadius.smAll,
                border: Border.all(color: k == value ? a : Colors.transparent, width: 1.5),
              ),
              child: Icon(AppIcons.of(k), color: k == value ? a : c.textSecondary),
            ),
          ),
        ),
    ]);
  }
}

class ColorChoiceRow extends StatelessWidget {
  const ColorChoiceRow({super.key, required this.value, required this.onChanged});
  final int? value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => Wrap(spacing: AppSpacing.xs, runSpacing: AppSpacing.xs, children: [
        for (final col in AppIcons.palette)
          Semantics(
            button: true,
            selected: col == value,
            label: 'Color',
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () => onChanged(col),
              child: Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: Color(col),
                  shape: BoxShape.circle,
                  border: Border.all(color: col == value ? context.colors.textPrimary : Colors.transparent, width: 2.5),
                ),
                child: col == value ? const Icon(Icons.check_rounded, color: Colors.white, size: 18) : null,
              ),
            ),
          ),
      ]);
}

class _HomeForm extends ConsumerStatefulWidget {
  const _HomeForm({this.home});
  final Home? home;

  @override
  ConsumerState<_HomeForm> createState() => _HomeFormState();
}

class _HomeFormState extends ConsumerState<_HomeForm> {
  late final _name = TextEditingController(text: widget.home?.name);
  late final _address = TextEditingController(text: widget.home?.address);
  late String _icon = widget.home?.icon ?? 'home';
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _address.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final repo = ref.read(locationRepositoryProvider);
      final h = widget.home;
      String id;
      if (h == null) {
        id = await repo.createHome(name: _name.text, icon: _icon, address: _address.text);
      } else {
        await repo.updateHome(h.id, name: _name.text, icon: _icon, address: _address.text);
        id = h.id;
      }
      if (mounted) Navigator.pop(context, id);
    } catch (e) {
      setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        AppTextField(label: 'Name', controller: _name, hint: 'e.g. Family home', autofocus: widget.home == null, requiredField: true, textCapitalization: TextCapitalization.words),
        const SizedBox(height: AppSpacing.md),
        AppTextField(label: 'Address (optional)', controller: _address, hint: 'Street, city', prefixIcon: Icons.place_outlined),
        const SizedBox(height: AppSpacing.md),
        Text('Icon', style: context.text.labelMedium),
        const SizedBox(height: AppSpacing.xs),
        IconChoiceGrid(choices: AppIcons.homeChoices, value: _icon, onChanged: (v) => setState(() => _icon = v)),
        _ErrorText(_error),
        const SizedBox(height: AppSpacing.lg),
        PrimaryButton(label: widget.home == null ? 'Create home' : 'Save changes', isLoading: _saving, onPressed: _save),
      ]);
}

class _RoomForm extends ConsumerStatefulWidget {
  const _RoomForm({this.homeId, this.room});
  final String? homeId;
  final Room? room;

  @override
  ConsumerState<_RoomForm> createState() => _RoomFormState();
}

class _RoomFormState extends ConsumerState<_RoomForm> {
  late final _name = TextEditingController(text: widget.room?.name);
  late String _icon = widget.room?.icon ?? 'room';
  late int? _color = widget.room?.color ?? AppIcons.palette.first;
  bool _saving = false;
  String? _error;

  static const _quick = ['Bedroom', 'Kitchen', 'Living room', 'Bathroom', 'Garage', 'Office', 'Store room'];

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final repo = ref.read(locationRepositoryProvider);
      final r = widget.room;
      String id;
      if (r == null) {
        final homeId = widget.homeId ?? await repo.ensureDefaultHome();
        id = await repo.createRoom(homeId: homeId, name: _name.text, icon: _icon, color: _color);
      } else {
        await repo.updateRoom(r.id, name: _name.text, icon: _icon, color: _color);
        id = r.id;
      }
      if (mounted) Navigator.pop(context, id);
    } catch (e) {
      setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        AppTextField(label: 'Room name', controller: _name, hint: 'e.g. Bedroom', autofocus: widget.room == null, requiredField: true, textCapitalization: TextCapitalization.words),
        if (widget.room == null) ...[
          const SizedBox(height: AppSpacing.sm),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final q in _quick) ActionChip(label: Text(q), onPressed: () => setState(() => _name.text = q)),
          ]),
        ],
        const SizedBox(height: AppSpacing.md),
        Text('Icon', style: context.text.labelMedium),
        const SizedBox(height: AppSpacing.xs),
        IconChoiceGrid(choices: AppIcons.roomChoices, value: _icon, accent: _color == null ? null : Color(_color!), onChanged: (v) => setState(() => _icon = v)),
        const SizedBox(height: AppSpacing.md),
        Text('Colour', style: context.text.labelMedium),
        const SizedBox(height: AppSpacing.xs),
        ColorChoiceRow(value: _color, onChanged: (v) => setState(() => _color = v)),
        _ErrorText(_error),
        const SizedBox(height: AppSpacing.lg),
        PrimaryButton(label: widget.room == null ? 'Create room' : 'Save changes', isLoading: _saving, onPressed: _save),
      ]);
}

class _SpotForm extends ConsumerStatefulWidget {
  const _SpotForm({this.roomId, this.parentId, this.spot, required this.initialKind});
  final String? roomId;
  final String? parentId;
  final StorageLocation? spot;
  final String initialKind;

  @override
  ConsumerState<_SpotForm> createState() => _SpotFormState();
}

class _SpotFormState extends ConsumerState<_SpotForm> {
  late final _name = TextEditingController(text: widget.spot?.name);
  late final _capacity = TextEditingController(text: widget.spot?.capacity?.toString());
  late final _notes = TextEditingController(text: widget.spot?.notes);
  late final _destination = TextEditingController(text: widget.spot?.destination);
  late String _kind = widget.spot?.kind ?? widget.initialKind;
  late bool _fragile = widget.spot?.fragile ?? false;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _capacity.dispose();
    _notes.dispose();
    _destination.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final capText = _capacity.text.trim();
    final cap = capText.isEmpty ? null : int.tryParse(capText);
    if (capText.isNotEmpty && cap == null) {
      setState(() => _error = 'Capacity must be a whole number.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final repo = ref.read(locationRepositoryProvider);
      final s = widget.spot;
      String id;
      if (s == null) {
        if (widget.roomId == null) throw const AppException('Choose a room first.');
        id = await repo.createSpot(
          roomId: widget.roomId!,
          parentId: widget.parentId,
          name: _name.text,
          kind: _kind,
          capacity: cap,
          notes: _notes.text,
          fragile: _fragile,
          destination: _destination.text,
        );
      } else {
        await repo.updateSpot(s.id, name: _name.text, kind: _kind, capacity: cap, notes: _notes.text, fragile: _fragile, destination: _destination.text);
        id = s.id;
      }
      if (mounted) Navigator.pop(context, id);
    } catch (e) {
      setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        AppTextField(label: 'Name', controller: _name, hint: 'e.g. Top drawer', autofocus: widget.spot == null, requiredField: true, textCapitalization: TextCapitalization.sentences),
        const SizedBox(height: AppSpacing.md),
        Text('Type', style: context.text.labelMedium),
        const SizedBox(height: AppSpacing.xs),
        SpotKindSelector(value: _kind, onChanged: (k) => setState(() => _kind = k)),
        const SizedBox(height: AppSpacing.md),
        AppTextField(
          label: 'Capacity (optional)',
          controller: _capacity,
          hint: 'Max number of items',
          keyboardType: TextInputType.number,
          prefixIcon: Icons.straighten_rounded,
          helperText: 'We’ll warn you when it’s getting full.',
        ),
        const SizedBox(height: AppSpacing.md),
        AppTextField(label: 'Notes (optional)', controller: _notes, maxLines: 3, minLines: 2),
        if (_kind == 'box') ...[
          const SizedBox(height: AppSpacing.md),
          AppTextField(label: 'Destination room (moving)', controller: _destination, hint: 'e.g. New kitchen', prefixIcon: Icons.local_shipping_outlined),
          const SizedBox(height: AppSpacing.xs),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _fragile,
            onChanged: (v) => setState(() => _fragile = v),
            title: const Text('Fragile'),
            subtitle: const Text('Handle with care when moving'),
          ),
        ],
        _ErrorText(_error),
        const SizedBox(height: AppSpacing.lg),
        PrimaryButton(label: widget.spot == null ? 'Create container' : 'Save changes', isLoading: _saving, onPressed: _save),
      ]);
}
