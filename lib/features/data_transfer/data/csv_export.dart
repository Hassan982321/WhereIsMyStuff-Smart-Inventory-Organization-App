import 'package:csv/csv.dart';

import '../../../core/utils/formatters.dart';
import '../../items/domain/catalog.dart';
import '../../items/domain/item_draft.dart';

/// Columns that can be exported.
enum ExportField {
  name('Name'),
  category('Category'),
  location('Location'),
  quantity('Quantity'),
  description('Description'),
  tags('Tags'),
  condition('Condition'),
  purchaseDate('Purchase date'),
  purchasePrice('Purchase price'),
  serialNumber('Serial number'),
  warranty('Warranty until'),
  expiry('Expires on'),
  notes('Notes');

  const ExportField(this.label);
  final String label;

  /// Always included — an inventory is useless without them.
  static const required = {name, category, location};

  /// Sensitive fields are off by default.
  static const sensitive = {purchasePrice, serialNumber};

  static Set<ExportField> get defaults => values.where((f) => !sensitive.contains(f)).toSet();
}

String _date(DateTime? d) => d == null ? '' : d.toLocal().toIso8601String().substring(0, 10);

String exportValue(ItemView v, ExportField f) => switch (f) {
      ExportField.name => v.name,
      ExportField.category => v.category?.name ?? '',
      ExportField.location => v.path.join(' > '),
      ExportField.quantity => '${v.item.quantity}',
      ExportField.description => v.item.description ?? '',
      ExportField.tags => v.tags.map((t) => t.name).join('; '),
      ExportField.condition => ItemConditions.label(v.item.condition),
      ExportField.purchaseDate => _date(v.item.purchaseDate),
      ExportField.purchasePrice => v.item.purchasePrice == null ? '' : v.item.purchasePrice!.toStringAsFixed(2),
      ExportField.serialNumber => v.item.serialNumber ?? '',
      ExportField.warranty => _date(v.item.warrantyExpiresOn),
      ExportField.expiry => _date(v.item.expiresOn),
      ExportField.notes => v.item.notes ?? '',
    };

/// Ordered list of fields actually exported (required fields always first).
List<ExportField> effectiveFields(Set<ExportField> chosen) =>
    ExportField.values.where((f) => ExportField.required.contains(f) || chosen.contains(f)).toList();

List<List<String>> buildExportRows(List<ItemView> items, Set<ExportField> chosen) {
  final fields = effectiveFields(chosen);
  final sorted = [...items]..sort((a, b) {
      final p = a.pathText.toLowerCase().compareTo(b.pathText.toLowerCase());
      return p != 0 ? p : a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
  return [
    fields.map((f) => f.label).toList(),
    for (final v in sorted) fields.map((f) => exportValue(v, f)).toList(),
  ];
}

/// CSV text (RFC 4180 quoting for commas, quotes and newlines).
String exportCsv(List<ItemView> items, Set<ExportField> chosen) =>
    Csv(lineDelimiter: '\n').encode(buildExportRows(items, chosen));

String exportFileName(String ext, {DateTime? now}) {
  final d = (now ?? DateTime.now());
  final stamp = '${d.year}${d.month.toString().padLeft(2, '0')}${d.day.toString().padLeft(2, '0')}';
  return 'whereismystuff-inventory-$stamp.$ext';
}

String exportSummary(int count) => 'Exported ${Fmt.plural(count, 'item')}';
