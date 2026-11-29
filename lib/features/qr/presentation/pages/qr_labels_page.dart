import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_dimens.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/app_buttons.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_feedback.dart';
import '../../../../core/widgets/app_icons.dart';
import '../../../../core/widgets/location_path_text.dart';
import '../../../../core/widgets/state_widgets.dart';
import '../../../items/data/catalog_provider.dart';
import '../../../items/domain/catalog.dart';
import '../../data/qr_repository.dart';
import '../pdf/qr_label_pdf.dart';
import '../qr_actions.dart';
import '../qr_targets.dart';

/// Select many rooms/containers and print their QR labels on one sheet.
/// Query: `select=type:id,type:id` preselects, `filter=boxes|moving|rooms`.
class QrLabelsPage extends ConsumerStatefulWidget {
  const QrLabelsPage({super.key, this.preselect = const [], this.filter = 'all'});
  final List<String> preselect;
  final String filter;

  @override
  ConsumerState<QrLabelsPage> createState() => _QrLabelsPageState();
}

class _Entry {
  const _Entry(this.key, this.type, this.id, this.title, this.path, this.icon, this.group);
  final String key;
  final String type;
  final String id;
  final String title;
  final List<String> path;
  final IconData icon;
  final String group; // rooms | boxes | containers | moving
}

class _QrLabelsPageState extends ConsumerState<QrLabelsPage> {
  late final Set<String> _selected = {...widget.preselect};
  late String _filter = widget.filter;
  bool _busy = false;

  List<_Entry> _entries(Catalog catalog) {
    final idx = catalog.locations;
    return [
      for (final r in idx.rooms) _Entry('room:${r.id}', QrTargets.room, r.id, r.name, idx.pathFor(idx.placeOfRoom(r.id), withHome: true), AppIcons.of(r.icon), 'rooms'),
      for (final s in idx.spots)
        _Entry(
          'location:${s.id}',
          QrTargets.location,
          s.id,
          s.name,
          idx.pathFor(idx.placeOfSpot(s.id), withHome: true),
          AppIcons.of(s.kind),
          s.movingStatus != null ? 'moving' : (s.kind == 'box' ? 'boxes' : 'containers'),
        ),
    ];
  }

  bool _visible(_Entry e) => switch (_filter) {
        'rooms' => e.group == 'rooms',
        'boxes' => e.group == 'boxes' || e.group == 'moving',
        'moving' => e.group == 'moving',
        _ => true,
      };

  Future<List<QrLabel>> _labels(Catalog catalog, List<_Entry> all) async {
    final repo = ref.read(qrRepositoryProvider);
    final out = <QrLabel>[];
    for (final e in all.where((e) => _selected.contains(e.key))) {
      final info = describeQrTarget(catalog, e.type, e.id);
      if (info == null) continue;
      final token = await repo.tokenFor(targetType: e.type, targetId: e.id, homeId: info.homeId);
      out.add(QrLabel(title: info.title, subtitle: info.subtitle, payload: QrRepository.payloadFor(token)));
    }
    return out;
  }

  Future<void> _run(Catalog catalog, List<_Entry> all, {required bool share}) async {
    setState(() => _busy = true);
    try {
      final labels = await _labels(catalog, all);
      if (!mounted) return;
      if (share) {
        await shareQrLabelPdf(context, ref, labels);
      } else {
        await printQrLabels(context, ref, labels);
      }
    } catch (e) {
      if (mounted) AppFeedback.error(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final catalog = ref.watch(catalogProvider).value;
    if (catalog == null) return const Scaffold(body: LoadingWidget());
    final all = _entries(catalog);
    final shown = all.where(_visible).toList();
    final c = context.colors;
    final h = AppSpacing.screen(context);
    final allShownSelected = shown.isNotEmpty && shown.every((e) => _selected.contains(e.key));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Print QR labels'),
        actions: [
          if (shown.isNotEmpty)
            TextButton(
              onPressed: () => setState(() {
                if (allShownSelected) {
                  _selected.removeAll(shown.map((e) => e.key));
                } else {
                  _selected.addAll(shown.map((e) => e.key));
                }
              }),
              child: Text(allShownSelected ? 'Clear' : 'Select all'),
            ),
        ],
      ),
      bottomNavigationBar: all.isEmpty
          ? null
          : Container(
              decoration: BoxDecoration(color: c.surface, border: Border(top: BorderSide(color: c.border))),
              padding: EdgeInsets.fromLTRB(h, AppSpacing.sm, h, AppSpacing.sm + MediaQuery.paddingOf(context).bottom),
              child: Row(children: [
                Expanded(
                  child: SecondaryButton(
                    label: 'Share PDF',
                    icon: Icons.ios_share_rounded,
                    onPressed: _selected.isEmpty || _busy ? null : () => _run(catalog, all, share: true),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: PrimaryButton(
                    label: _selected.isEmpty ? 'Print' : 'Print ${_selected.length}',
                    icon: Icons.print_rounded,
                    isLoading: _busy,
                    onPressed: _selected.isEmpty ? null : () => _run(catalog, all, share: false),
                  ),
                ),
              ]),
            ),
      body: all.isEmpty
          ? const EmptyStateWidget(
              illustration: 'assets/illustrations/empty_rooms.svg',
              title: 'Nothing to label yet',
              message: 'Create rooms, boxes and containers first — then print labels to stick on them.',
            )
          : Column(children: [
              SizedBox(
                height: 52,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: EdgeInsets.symmetric(horizontal: h),
                  children: [
                    for (final (k, l) in const [('all', 'All'), ('boxes', 'Boxes'), ('rooms', 'Rooms'), ('moving', 'Moving boxes')])
                      Padding(
                        padding: const EdgeInsets.only(right: AppSpacing.xs),
                        child: ChoiceChip(
                          label: Text(l),
                          selected: _filter == k,
                          labelStyle: context.text.labelMedium?.copyWith(color: _filter == k ? c.onPrimary : c.textPrimary),
                          onSelected: (_) => setState(() => _filter = k),
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: shown.isEmpty
                    ? const EmptyStateWidget(compact: true, icon: Icons.inventory_2_rounded, title: 'Nothing in this filter', message: 'Try another filter.')
                    : ListView.separated(
                        padding: EdgeInsets.fromLTRB(h, AppSpacing.xs, h, AppSpacing.lg),
                        itemCount: shown.length + 1,
                        separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.xs),
                        itemBuilder: (_, i) {
                          if (i == 0) {
                            return Text('${Fmt.plural(_selected.length, 'label')} selected', style: context.text.bodySmall);
                          }
                          final e = shown[i - 1];
                          final on = _selected.contains(e.key);
                          return AppCard(
                            padding: const EdgeInsets.all(AppSpacing.sm),
                            borderColor: on ? c.primary : null,
                            onTap: () => setState(() => on ? _selected.remove(e.key) : _selected.add(e.key)),
                            child: Row(children: [
                              Checkbox(value: on, onChanged: (_) => setState(() => on ? _selected.remove(e.key) : _selected.add(e.key))),
                              IconTile(icon: e.icon, size: 36),
                              const SizedBox(width: AppSpacing.sm),
                              Expanded(
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Text(e.title, style: context.text.titleSmall),
                                  LocationPathText(segments: e.path, showIcon: false),
                                ]),
                              ),
                            ]),
                          );
                        },
                      ),
              ),
            ]),
    );
  }
}
