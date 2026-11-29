import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_dimens.dart';
import '../../../core/auth/session_controller.dart';
import '../../../core/data/write_context.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/app_buttons.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/app_top_bar.dart';
import '../../items/data/catalog_provider.dart';
import '../../items/data/item_repository.dart';
import '../../locations/data/location_repository.dart';
import '../data/csv_import.dart';
import '../data/file_share.dart';

class ImportPage extends ConsumerStatefulWidget {
  const ImportPage({super.key});

  @override
  ConsumerState<ImportPage> createState() => _ImportPageState();
}

class _ImportPageState extends ConsumerState<ImportPage> {
  List<ImportRow>? _rows;
  String? _fileName;
  bool _createMissing = true;
  bool _busy = false;
  ImportResult? _result;

  Future<void> _pick() async {
    final files = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ['csv', 'txt']);
    final path = files.isEmpty ? null : files.first.path;
    if (path == null) return;
    try {
      final text = utf8.decode(await File(path).readAsBytes(), allowMalformed: true);
      final rows = parseImportCsv(text);
      setState(() {
        _rows = rows;
        _fileName = files.first.name;
        _result = null;
      });
      if (rows.isEmpty && mounted) AppFeedback.info(context, 'That file has no rows to import.');
    } on FormatException catch (e) {
      if (mounted) AppFeedback.error(context, e.message);
    } catch (e) {
      if (mounted) AppFeedback.error(context, 'That file couldn’t be read as CSV.');
    }
  }

  Future<void> _import() async {
    final rows = _rows;
    if (rows == null) return;
    setState(() => _busy = true);
    try {
      final ctx = ref.read(writeContextProvider);
      final uid = ref.read(sessionProvider).ownerId;
      final result = await runImport(
        rows,
        catalog: ref.read(catalogValueProvider),
        items: ref.read(itemRepositoryProvider),
        locations: ref.read(locationRepositoryProvider),
        createMissing: _createMissing,
        reloadIndex: () async => (await loadCatalog(ctx.db, uid)).locations,
      );
      if (!mounted) return;
      setState(() {
        _result = result;
        _rows = null;
      });
      AppFeedback.success(context, 'Imported ${Fmt.plural(result.imported, 'item')}');
    } catch (e) {
      if (mounted) AppFeedback.error(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final h = AppSpacing.screen(context);
    final rows = _rows;
    final idx = ref.watch(locationIndexProvider);
    final valid = rows?.where((r) => r.isValid).length ?? 0;
    return Scaffold(
      appBar: const AppTopBar(title: 'Import items'),
      bottomNavigationBar: rows == null
          ? null
          : BottomActionBar(
              child: PrimaryButton(label: 'Import ${Fmt.plural(valid, 'item')}', icon: Icons.download_done_rounded, isLoading: _busy, onPressed: valid == 0 ? null : _import),
            ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(h, AppSpacing.xs, h, AppSpacing.xl),
        children: [
          AppCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [const IconTile(icon: Icons.table_rows_rounded), const SizedBox(width: AppSpacing.md), Text('CSV file', style: context.text.titleMedium)]),
              const SizedBox(height: AppSpacing.sm),
              Text('Columns: name (required), category, location (e.g. Bedroom > Wardrobe), quantity, notes, tags (separated by ;).',
                  style: context.text.bodySmall),
              const SizedBox(height: AppSpacing.md),
              Row(children: [
                Expanded(
                  child: SecondaryButton(
                    label: 'Get template',
                    compact: true,
                    icon: Icons.description_outlined,
                    onPressed: () => runGuarded(context, () => shareTempFile(utf8.encode(importTemplateCsv()), 'whereismystuff-import-template.csv', mimeType: 'text/csv')),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(child: PrimaryButton(label: 'Choose file', compact: true, icon: Icons.upload_file_rounded, onPressed: _busy ? null : _pick)),
              ]),
            ]),
          ),
          if (_result != null) ...[
            const SizedBox(height: AppSpacing.md),
            AppCard(
              color: c.successContainer,
              child: Row(children: [
                Icon(Icons.check_circle_rounded, color: c.success),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    'Imported ${Fmt.plural(_result!.imported, 'item')}'
                    '${_result!.createdLocations > 0 ? ', created ${Fmt.plural(_result!.createdLocations, 'location')}' : ''}'
                    '${_result!.skipped > 0 ? ', skipped ${_result!.skipped} invalid' : ''}.',
                    style: context.text.bodyMedium?.copyWith(color: c.success),
                  ),
                ),
              ]),
            ),
          ],
          if (rows != null) ...[
            const SizedBox(height: AppSpacing.lg),
            SectionHeader(title: 'Preview', subtitle: '$_fileName · $valid of ${rows.length} rows ready'),
            SwitchListTile(
              value: _createMissing,
              onChanged: (v) => setState(() => _createMissing = v),
              title: const Text('Create missing rooms and containers'),
              subtitle: const Text('Otherwise those items are imported without a location'),
              contentPadding: EdgeInsets.zero,
            ),
            const SizedBox(height: AppSpacing.xs),
            for (final r in rows.take(200))
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                child: AppCard(
                  padding: const EdgeInsets.all(AppSpacing.sm),
                  borderColor: r.isValid ? null : c.error,
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    SizedBox(width: 36, child: Text('#${r.line}', style: context.text.labelSmall)),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(r.name.isEmpty ? '(no name)' : r.name, style: context.text.titleSmall),
                        Text(
                          [
                            if (r.category != null) r.category!,
                            if (r.location.isNotEmpty) r.location.join(' → ') + (matchPlace(idx, r.location) == null ? ' (new)' : ''),
                            if (r.quantity > 1) '×${r.quantity}',
                          ].join(' · '),
                          style: context.text.bodySmall,
                        ),
                        for (final e in r.errors) Text(e, style: context.text.bodySmall?.copyWith(color: c.errorStrong)),
                      ]),
                    ),
                    Icon(r.isValid ? Icons.check_circle_outline_rounded : Icons.error_outline_rounded, color: r.isValid ? c.success : c.errorStrong, size: 20),
                  ]),
                ),
              ),
            if (rows.length > 200) Text('…and ${rows.length - 200} more rows', style: context.text.bodySmall, textAlign: TextAlign.center),
          ],
        ],
      ),
    );
  }
}
