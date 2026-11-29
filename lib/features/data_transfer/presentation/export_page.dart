import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/routes.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_dimens.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/app_buttons.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/app_text_field.dart';
import '../../../core/widgets/app_top_bar.dart';
import '../../items/data/catalog_provider.dart';
import '../data/csv_export.dart';
import '../data/file_share.dart';
import '../data/pdf_report.dart';

enum _Format { csv, pdf }

class ExportPage extends ConsumerStatefulWidget {
  const ExportPage({super.key});

  @override
  ConsumerState<ExportPage> createState() => _ExportPageState();
}

class _ExportPageState extends ConsumerState<ExportPage> {
  _Format _format = _Format.csv;
  String? _homeId;
  final Set<ExportField> _fields = ExportField.defaults;
  bool _busy = false;

  Future<void> _export() async {
    final catalog = ref.read(catalogValueProvider);
    final items = _homeId == null ? catalog.active : catalog.itemsInHome(_homeId!);
    if (items.isEmpty) {
      AppFeedback.info(context, 'There are no items to export yet.');
      return;
    }
    setState(() => _busy = true);
    try {
      if (_format == _Format.csv) {
        final csv = exportCsv(items, _fields);
        await shareTempFile([0xEF, 0xBB, 0xBF, ...utf8.encode(csv)], exportFileName('csv'), mimeType: 'text/csv');
      } else {
        final home = _homeId == null ? null : catalog.locations.homeById[_homeId];
        final bytes = await buildInventoryPdf(items, _fields, title: home == null ? 'Inventory report' : '${home.name} inventory');
        await shareTempFile(bytes, exportFileName('pdf'), mimeType: 'application/pdf');
      }
      if (mounted) AppFeedback.success(context, exportSummary(items.length));
    } catch (e) {
      if (mounted) AppFeedback.error(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final catalog = ref.watch(catalogValueProvider);
    final homes = catalog.locations.homes;
    final count = _homeId == null ? catalog.active.length : catalog.itemsInHome(_homeId!).length;
    final h = AppSpacing.screen(context);
    return Scaffold(
      appBar: const AppTopBar(title: 'Export inventory'),
      bottomNavigationBar: BottomActionBar(
        child: PrimaryButton(
          label: 'Generate & share (${Fmt.plural(count, 'item')})',
          icon: Icons.ios_share_rounded,
          isLoading: _busy,
          onPressed: count == 0 ? null : _export,
        ),
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(h, AppSpacing.xs, h, AppSpacing.xl),
        children: [
          const SectionHeader(title: 'Format'),
          Row(children: [
            Expanded(child: _FormatCard(icon: Icons.table_chart_rounded, title: 'CSV', subtitle: 'Spreadsheets', selected: _format == _Format.csv, onTap: () => setState(() => _format = _Format.csv))),
            const SizedBox(width: AppSpacing.sm),
            Expanded(child: _FormatCard(icon: Icons.picture_as_pdf_rounded, title: 'PDF', subtitle: 'Printable report', selected: _format == _Format.pdf, onTap: () => setState(() => _format = _Format.pdf))),
            const SizedBox(width: AppSpacing.sm),
            Expanded(child: _FormatCard(icon: Icons.qr_code_2_rounded, title: 'QR labels', subtitle: 'Print sheet', selected: false, onTap: () => context.push(Routes.qrLabels))),
          ]),
          const SizedBox(height: AppSpacing.lg),
          if (homes.length > 1) ...[
            AppDropdown<String?>(
              label: 'What to include',
              icon: Icons.home_rounded,
              value: _homeId,
              items: [(null, 'All homes'), for (final hm in homes) (hm.id, hm.name)],
              onChanged: (v) => setState(() => _homeId = v),
            ),
            const SizedBox(height: AppSpacing.lg),
          ],
          const SectionHeader(title: 'Fields', subtitle: 'Name, category and location are always included'),
          AppCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(children: [
              for (final f in ExportField.values.where((f) => !ExportField.required.contains(f)))
                CheckboxListTile(
                  value: _fields.contains(f),
                  onChanged: (v) => setState(() => v == true ? _fields.add(f) : _fields.remove(f)),
                  title: Text(f.label, style: context.text.bodyLarge),
                  secondary: ExportField.sensitive.contains(f) ? Icon(Icons.lock_outline_rounded, size: 18, color: c.textSecondary) : null,
                  subtitle: ExportField.sensitive.contains(f) ? const Text('Sensitive — off by default') : null,
                  controlAffinity: ListTileControlAffinity.leading,
                  dense: true,
                ),
            ]),
          ),
          const SizedBox(height: AppSpacing.lg),
          AppCard(
            color: c.warningContainer,
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(Icons.privacy_tip_rounded, color: c.onWarningContainer),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  'This file will contain your belongings and where they are stored. Share it only with people you trust. The temporary file is deleted after sharing.',
                  style: context.text.bodySmall?.copyWith(color: c.onWarningContainer),
                ),
              ),
            ]),
          ),
        ],
      ),
    );
  }
}

class _FormatCard extends StatelessWidget {
  const _FormatCard({required this.icon, required this.title, required this.subtitle, required this.selected, required this.onTap});
  final IconData icon;
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      selected: selected,
      child: AppCard(
        onTap: onTap,
        borderColor: selected ? c.primary : null,
        color: selected ? c.secondary : null,
        child: Column(children: [
          Icon(icon, size: 30, color: selected ? c.primary : c.textSecondary),
          const SizedBox(height: AppSpacing.xs),
          Text(title, style: context.text.titleSmall),
          Text(subtitle, style: context.text.labelSmall, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis),
        ]),
      ),
    );
  }
}
