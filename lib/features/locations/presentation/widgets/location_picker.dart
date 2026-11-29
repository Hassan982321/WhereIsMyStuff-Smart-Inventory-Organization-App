import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_dimens.dart';
import '../../../../core/widgets/app_buttons.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_feedback.dart';
import '../../../../core/widgets/app_icons.dart';
import '../../../../core/widgets/app_search_bar.dart';
import '../../../../core/widgets/location_path_text.dart';
import '../../../../core/utils/text_match.dart';
import '../../../items/data/catalog_provider.dart';
import '../../data/location_repository.dart';
import '../../domain/location_index.dart';

/// Opens the location picker. Returns the chosen place, `ItemPlace.none()` if
/// the user picked "No location" (only when [allowUnassigned]), or null when
/// cancelled.
Future<ItemPlace?> pickLocation(
  BuildContext context, {
  ItemPlace? initial,
  bool allowUnassigned = false,
  String title = 'Where is it stored?',
  Set<String> excludeSpotIds = const {},
}) {
  return showModalBottomSheet<ItemPlace>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => FractionallySizedBox(
      heightFactor: 0.88,
      child: _LocationPicker(initial: initial, allowUnassigned: allowUnassigned, title: title, excludeSpotIds: excludeSpotIds),
    ),
  );
}

class _LocationPicker extends ConsumerStatefulWidget {
  const _LocationPicker({required this.initial, required this.allowUnassigned, required this.title, required this.excludeSpotIds});
  final ItemPlace? initial;
  final bool allowUnassigned;
  final String title;
  final Set<String> excludeSpotIds;

  @override
  ConsumerState<_LocationPicker> createState() => _LocationPickerState();
}

class _LocationPickerState extends ConsumerState<_LocationPicker> {
  String? _homeId;
  String? _roomId;
  String? _spotId;
  final _search = TextEditingController();
  String _query = '';

  @override
  void initState() {
    super.initState();
    final i = widget.initial;
    if (i != null && i.isAssigned) {
      _homeId = i.homeId;
      _roomId = i.roomId;
      _spotId = i.spotId;
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  ItemPlace get _current => ItemPlace(homeId: _homeId, roomId: _roomId, spotId: _spotId);

  Future<void> _newRoom(LocationIndex idx) async {
    final name = await promptText(context, title: 'New room', label: 'e.g. Bedroom', confirmLabel: 'Create');
    if (name == null || name.isEmpty || !mounted) return;
    await runGuarded(context, () async {
      final repo = ref.read(locationRepositoryProvider);
      final homeId = _homeId ?? await repo.ensureDefaultHome();
      final id = await repo.createRoom(homeId: homeId, name: name);
      setState(() {
        _homeId = homeId;
        _roomId = id;
        _spotId = null;
      });
    });
  }

  Future<void> _newSpot() async {
    if (_roomId == null) return;
    final result = await showAppSheet<(String, String)>(context, title: 'New container', builder: (_) => const _QuickSpotForm());
    if (result == null || !mounted) return;
    await runGuarded(context, () async {
      final id = await ref.read(locationRepositoryProvider).createSpot(roomId: _roomId!, parentId: _spotId, name: result.$1, kind: result.$2);
      setState(() => _spotId = id);
    });
  }

  @override
  Widget build(BuildContext context) {
    final idx = ref.watch(locationIndexProvider);
    final c = context.colors;
    final h = AppSpacing.screen(context);
    if (_homeId == null && idx.homes.length == 1) _homeId = idx.homes.first.id;

    final searching = _query.trim().isNotEmpty;
    final terms = tokenize(_query);
    final results = searching
        ? idx
            .allPlaces()
            .where((p) => p.place.spotId == null || !widget.excludeSpotIds.contains(p.place.spotId))
            .where((p) {
              final tokens = tokenize(p.path.join(' '));
              return terms.every((t) => tokens.any((x) => x.startsWith(t)));
            })
            .take(40)
            .toList()
        : const <({ItemPlace place, List<String> path, String kind})>[];

    final List<Widget> rows;
    if (searching) {
      rows = [
        for (final r in results)
          _PickRow(
            icon: AppIcons.of(r.kind),
            title: r.path.last,
            subtitle: LocationPathText(segments: r.path, showIcon: false),
            onTap: () => Navigator.pop(context, r.place),
          ),
        if (results.isEmpty) Padding(padding: const EdgeInsets.all(24), child: Text('No matching locations', style: context.text.bodyMedium, textAlign: TextAlign.center)),
      ];
    } else if (_homeId == null) {
      rows = [
        for (final home in idx.homes)
          _PickRow(icon: AppIcons.of(home.icon), title: home.name, chevron: true, onTap: () => setState(() => _homeId = home.id)),
      ];
    } else if (_roomId == null) {
      rows = [
        for (final r in idx.roomsOf(_homeId!))
          _PickRow(icon: AppIcons.of(r.icon), title: r.name, chevron: true, onTap: () => setState(() => _roomId = r.id)),
      ];
    } else {
      final children = idx.childrenOf(roomId: _roomId!, parentId: _spotId).where((s) => !widget.excludeSpotIds.contains(s.id));
      rows = [
        for (final s in children)
          _PickRow(
            icon: AppIcons.of(s.kind),
            title: s.name,
            chevron: idx.childrenOf(roomId: _roomId!, parentId: s.id).isNotEmpty,
            onTap: () => setState(() => _spotId = s.id),
            onSelect: () => Navigator.pop(context, idx.placeOfSpot(s.id)),
          ),
      ];
    }

    final crumbs = <(String, VoidCallback)>[
      if (idx.homes.length > 1 || idx.homes.isEmpty) ('Homes', () => setState(() => _homeId = _roomId = _spotId = null)),
      if (_homeId != null) (idx.homeById[_homeId]?.name ?? 'Home', () => setState(() => _roomId = _spotId = null)),
      if (_roomId != null) (idx.roomById[_roomId]?.name ?? 'Room', () => setState(() => _spotId = null)),
      if (_spotId != null)
        for (final s in idx.spotChain(_spotId!)) (s.name, () => setState(() => _spotId = s.id)),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(h, 0, h, AppSpacing.sm),
          child: Text(widget.title, style: context.text.titleLarge),
        ),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: h),
          child: AppSearchBar(controller: _search, heroTag: null, hint: 'Search rooms and containers', onChanged: (v) => setState(() => _query = v)),
        ),
        if (!searching && crumbs.isNotEmpty)
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: EdgeInsets.symmetric(horizontal: h - 4),
              children: [
                for (var i = 0; i < crumbs.length; i++) ...[
                  if (i > 0) Icon(Icons.chevron_right_rounded, size: 18, color: c.textSecondary),
                  TextButton(onPressed: crumbs[i].$2, child: Text(crumbs[i].$1, style: context.text.labelMedium?.copyWith(color: i == crumbs.length - 1 ? c.primary : c.textSecondaryStrong))),
                ],
              ],
            ),
          ),
        Expanded(
          child: ListView(
            padding: EdgeInsets.fromLTRB(h - 8, 4, h - 8, 8 + MediaQuery.viewPaddingOf(context).bottom),
            children: [
              if (widget.allowUnassigned && !searching && _homeId == null || (widget.allowUnassigned && !searching && idx.homes.length <= 1 && _roomId == null))
                _PickRow(icon: Icons.location_off_rounded, title: 'No location (unassigned)', onTap: () => Navigator.pop(context, const ItemPlace.none())),
              ...rows,
              if (!searching && rows.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Text(
                    _roomId == null ? 'No rooms yet — create your first one below.' : 'No containers here yet.',
                    textAlign: TextAlign.center,
                    style: context.text.bodyMedium?.copyWith(color: c.textSecondaryStrong),
                  ),
                ),
            ],
          ),
        ),
        Container(
          decoration: BoxDecoration(border: Border(top: BorderSide(color: c.border))),
          padding: EdgeInsets.fromLTRB(h, AppSpacing.sm, h, AppSpacing.sm + MediaQuery.paddingOf(context).bottom),
          child: Row(
            children: [
              Expanded(
                child: _roomId == null
                    ? TonalButton(label: 'New room', icon: Icons.add_rounded, onPressed: () => _newRoom(idx), compact: true)
                    : TonalButton(label: 'New container', icon: Icons.add_rounded, onPressed: _newSpot, compact: true),
              ),
              if (_roomId != null) ...[
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: PrimaryButton(
                    compact: true,
                    label: 'Choose here',
                    onPressed: () => Navigator.pop(context, _current),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _PickRow extends StatelessWidget {
  const _PickRow({required this.icon, required this.title, required this.onTap, this.subtitle, this.chevron = false, this.onSelect});
  final IconData icon;
  final String title;
  final Widget? subtitle;
  final VoidCallback onTap;
  final VoidCallback? onSelect;
  final bool chevron;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ListTile(
      onTap: onTap,
      leading: IconTile(icon: icon, size: 40),
      title: Text(title, style: context.text.titleSmall),
      subtitle: subtitle,
      trailing: onSelect != null
          ? Row(mainAxisSize: MainAxisSize.min, children: [
              TextButton(onPressed: onSelect, child: const Text('Select')),
              if (chevron) Icon(Icons.chevron_right_rounded, color: c.textSecondary),
            ])
          : (chevron ? Icon(Icons.chevron_right_rounded, color: c.textSecondary) : null),
    );
  }
}

class _QuickSpotForm extends StatefulWidget {
  const _QuickSpotForm();

  @override
  State<_QuickSpotForm> createState() => _QuickSpotFormState();
}

class _QuickSpotFormState extends State<_QuickSpotForm> {
  final _name = TextEditingController();
  String _kind = SpotKinds.cupboard;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          controller: _name,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(hintText: 'e.g. Top drawer'),
        ),
        const SizedBox(height: AppSpacing.md),
        SpotKindSelector(value: _kind, onChanged: (k) => setState(() => _kind = k)),
        const SizedBox(height: AppSpacing.lg),
        PrimaryButton(
          label: 'Create',
          onPressed: () {
            if (_name.text.trim().isEmpty) return;
            Navigator.pop(context, (_name.text.trim(), _kind));
          },
        ),
      ],
    );
  }
}

/// Grid of container kinds with icons.
class SpotKindSelector extends StatelessWidget {
  const SpotKindSelector({super.key, required this.value, required this.onChanged});
  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Wrap(
      spacing: AppSpacing.xs,
      runSpacing: AppSpacing.xs,
      children: [
        for (final k in SpotKinds.all)
          ChoiceChip(
            avatar: Icon(AppIcons.of(k), size: 18, color: value == k ? c.onPrimary : c.textSecondary),
            label: Text(SpotKinds.label(k)),
            selected: value == k,
            labelStyle: context.text.labelMedium?.copyWith(color: value == k ? c.onPrimary : c.textPrimary),
            onSelected: (_) => onChanged(k),
          ),
      ],
    );
  }
}

/// Compact card showing a chosen place with a change action (forms).
class PlaceField extends ConsumerWidget {
  const PlaceField({super.key, required this.place, required this.onChanged, this.label = 'Storage location', this.allowUnassigned = true});
  final ItemPlace place;
  final ValueChanged<ItemPlace> onChanged;
  final String label;
  final bool allowUnassigned;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final idx = ref.watch(locationIndexProvider);
    final c = context.colors;
    final path = idx.pathFor(place, withHome: idx.hasMultipleHomes);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(padding: const EdgeInsets.only(bottom: AppSpacing.xs), child: Text(label, style: context.text.labelMedium)),
        AppCard(
          onTap: () async {
            final p = await pickLocation(context, initial: place, allowUnassigned: allowUnassigned);
            if (p != null) onChanged(p);
          },
          borderColor: place.isAssigned ? null : c.border,
          child: Row(
            children: [
              IconTile(icon: place.isAssigned ? Icons.place_rounded : Icons.add_location_alt_rounded),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: place.isAssigned
                    ? LocationPathText(segments: path, maxLines: 2, showIcon: false, style: context.text.bodyLarge)
                    : Text('Choose where it’s stored', style: context.text.bodyLarge?.copyWith(color: c.textSecondary)),
              ),
              Icon(Icons.chevron_right_rounded, color: c.textSecondary),
            ],
          ),
        ),
      ],
    );
  }
}
