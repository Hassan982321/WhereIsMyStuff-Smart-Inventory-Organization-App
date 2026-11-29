import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_dimens.dart';
import '../../../../core/errors/failure.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/app_buttons.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_feedback.dart';
import '../../../../core/widgets/location_path_text.dart';
import '../../../items/data/catalog_provider.dart';
import '../../data/location_repository.dart';
import '../../domain/location_index.dart';
import 'location_picker.dart';

/// Asks what to do with belongings inside a location, then deletes it.
/// Items are never deleted. Returns true when the location was deleted.
Future<bool> confirmDeleteLocation(
  BuildContext context,
  WidgetRef ref, {
  String? homeId,
  String? roomId,
  String? spotId,
  required String name,
}) async {
  final impact = await ref.read(locationRepositoryProvider).impactOf(homeId: homeId, roomId: roomId, spotId: spotId);
  if (!context.mounted) return false;
  if (impact.items == 0) {
    final what = impact.containers > 0 ? ' and ${Fmt.plural(impact.containers, 'container')} inside it' : '';
    final ok = await ConfirmationDialog.show(
      context,
      title: 'Delete “$name”?',
      message: 'This removes the location$what. There are no items stored here.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!ok || !context.mounted) return false;
    return runGuarded(
      context,
      () => ref.read(locationRepositoryProvider).delete(homeId: homeId, roomId: roomId, spotId: spotId, resolution: const LeaveItemsUnassigned()),
      success: '“$name” deleted',
    );
  }
  final result = await showAppSheet<bool>(
    context,
    title: 'Delete “$name”?',
    builder: (_) => _DeleteSheet(homeId: homeId, roomId: roomId, spotId: spotId, name: name, items: impact.items, containers: impact.containers),
  );
  return result ?? false;
}

class _DeleteSheet extends ConsumerStatefulWidget {
  const _DeleteSheet({this.homeId, this.roomId, this.spotId, required this.name, required this.items, required this.containers});
  final String? homeId;
  final String? roomId;
  final String? spotId;
  final String name;
  final int items;
  final int containers;

  @override
  ConsumerState<_DeleteSheet> createState() => _DeleteSheetState();
}

class _DeleteSheetState extends ConsumerState<_DeleteSheet> {
  bool _move = true;
  ItemPlace? _target;
  bool _busy = false;
  String? _error;

  Future<void> _delete() async {
    if (_move && _target == null) {
      setState(() => _error = 'Choose where the items should go.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(locationRepositoryProvider).delete(
            homeId: widget.homeId,
            roomId: widget.roomId,
            spotId: widget.spotId,
            resolution: _move ? MoveItemsTo(_target!) : const LeaveItemsUnassigned(),
          );
      if (!mounted) return;
      AppFeedback.success(context, '“${widget.name}” deleted · ${Fmt.plural(widget.items, 'item')} ${_move ? 'moved' : 'kept as unassigned'}');
      Navigator.pop(context, true);
    } catch (e) {
      setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final idx = ref.watch(locationIndexProvider);
    final containerText = widget.containers > 0 ? ' in ${Fmt.plural(widget.containers, 'container')}' : '';
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      AppCard(
        color: c.warningContainer,
        child: Row(children: [
          Icon(Icons.inventory_2_rounded, color: c.onWarningContainer),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              '${Fmt.plural(widget.items, 'item')} are stored here$containerText. Your belongings will not be deleted.',
              style: context.text.bodyMedium?.copyWith(color: c.onWarningContainer),
            ),
          ),
        ]),
      ),
      const SizedBox(height: AppSpacing.md),
      RadioGroup<bool>(
        groupValue: _move,
        onChanged: (v) => setState(() => _move = v ?? true),
        child: Column(children: [
          const RadioListTile<bool>(value: true, contentPadding: EdgeInsets.zero, title: Text('Move items to another location')),
          if (_move)
            Padding(
              padding: const EdgeInsets.only(left: AppSpacing.xl, bottom: AppSpacing.sm),
              child: AppCard(
                onTap: () async {
                  final p = await pickLocation(
                    context,
                    title: 'Move items to…',
                    excludeSpotIds: widget.spotId == null ? const {} : idx.descendantsOf(widget.spotId!),
                  );
                  if (p != null && p.isAssigned) setState(() => _target = p);
                },
                child: Row(children: [
                  Icon(Icons.place_rounded, color: c.primary),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: _target == null
                        ? Text('Choose destination', style: context.text.bodyLarge?.copyWith(color: c.textSecondary))
                        : LocationPathText(segments: idx.pathFor(_target!), showIcon: false, maxLines: 2, style: context.text.bodyMedium),
                  ),
                  Icon(Icons.chevron_right_rounded, color: c.textSecondary),
                ]),
              ),
            ),
          const RadioListTile<bool>(
            value: false,
            contentPadding: EdgeInsets.zero,
            title: Text('Keep items as unassigned'),
            subtitle: Text('You can give them a new home later.'),
          ),
        ]),
      ),
      if (_error != null) Text(_error!, style: context.text.bodySmall?.copyWith(color: c.errorStrong)),
      const SizedBox(height: AppSpacing.lg),
      Row(children: [
        Expanded(child: SecondaryButton(label: 'Cancel', onPressed: _busy ? null : () => Navigator.pop(context, false))),
        const SizedBox(width: AppSpacing.sm),
        Expanded(child: DestructiveButton(label: 'Delete', isLoading: _busy, onPressed: _delete)),
      ]),
    ]);
  }
}
