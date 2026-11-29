import 'dart:typed_data';

import 'package:collection/collection.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/utils/formatters.dart';
import '../../items/domain/catalog.dart';
import 'csv_export.dart';

const _brand = PdfColor.fromInt(0xFF174C3C);
const _sage = PdfColor.fromInt(0xFFDCE9DF);
const _muted = PdfColor.fromInt(0xFF6A736B);

Future<pw.ThemeData> _theme() async {
  try {
    final regular = pw.Font.ttf(await rootBundle.load('assets/fonts/Inter-Regular.ttf'));
    final bold = pw.Font.ttf(await rootBundle.load('assets/fonts/Inter-Bold.ttf'));
    return pw.ThemeData.withFont(base: regular, bold: bold);
  } catch (_) {
    return pw.ThemeData.base();
  }
}

/// Branded PDF inventory report grouped by room.
Future<Uint8List> buildInventoryPdf(List<ItemView> items, Set<ExportField> chosen, {String title = 'Inventory report'}) async {
  final doc = pw.Document(title: title, author: 'WhereIsMyStuff');
  final theme = await _theme();
  final fields = effectiveFields(chosen).where((f) => f != ExportField.location).toList();
  final groups = groupBy(items, (ItemView v) => v.path.isEmpty ? 'No location' : v.path.first);
  final groupNames = groups.keys.sorted((a, b) => a == 'No location' ? 1 : (b == 'No location' ? -1 : a.compareTo(b)));
  final rooms = items.where((v) => v.path.isNotEmpty).map((v) => v.path.first).toSet().length;

  doc.addPage(pw.MultiPage(
    theme: theme,
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.all(32),
    header: (ctx) => ctx.pageNumber == 1
        ? pw.SizedBox()
        : pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 8),
            child: pw.Text('WhereIsMyStuff · $title', style: const pw.TextStyle(color: _muted, fontSize: 9)),
          ),
    footer: (ctx) => pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: [
        pw.Text('Generated ${Fmt.dateTime(DateTime.now())}', style: const pw.TextStyle(color: _muted, fontSize: 9)),
        pw.Text('Page ${ctx.pageNumber} of ${ctx.pagesCount}', style: const pw.TextStyle(color: _muted, fontSize: 9)),
      ],
    ),
    build: (ctx) => [
      pw.Container(
        padding: const pw.EdgeInsets.all(20),
        decoration: const pw.BoxDecoration(color: _brand, borderRadius: pw.BorderRadius.all(pw.Radius.circular(12))),
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Text('WhereIsMyStuff', style: pw.TextStyle(color: PdfColors.white, fontSize: 12, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 6),
          pw.Text(title, style: pw.TextStyle(color: PdfColors.white, fontSize: 24, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 4),
          pw.Text(Fmt.date(DateTime.now()), style: const pw.TextStyle(color: _sage, fontSize: 11)),
        ]),
      ),
      pw.SizedBox(height: 16),
      pw.Row(children: [
        _stat('Items', '${items.length}'),
        pw.SizedBox(width: 12),
        _stat('Rooms', '$rooms'),
        pw.SizedBox(width: 12),
        _stat('Total quantity', '${items.fold<int>(0, (s, v) => s + v.item.quantity)}'),
      ]),
      pw.SizedBox(height: 20),
      for (final g in groupNames) ...[
        pw.Container(
          margin: const pw.EdgeInsets.only(top: 12, bottom: 6),
          padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: const pw.BoxDecoration(color: _sage, borderRadius: pw.BorderRadius.all(pw.Radius.circular(6))),
          child: pw.Text('$g (${groups[g]!.length})', style: pw.TextStyle(color: _brand, fontWeight: pw.FontWeight.bold)),
        ),
        pw.TableHelper.fromTextArray(
          headers: [...fields.map((f) => f.label), 'Exact location'],
          data: [
            for (final v in groups[g]!.sortedBy((v) => v.name.toLowerCase()))
              [...fields.map((f) => exportValue(v, f)), v.path.isEmpty ? '—' : v.path.join(' > ')],
          ],
          headerStyle: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold, color: _brand),
          cellStyle: const pw.TextStyle(fontSize: 9),
          headerDecoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: _brand, width: 1))),
          rowDecoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: PdfColors.grey300, width: 0.5))),
          cellPadding: const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 4),
        ),
      ],
    ],
  ));
  return doc.save();
}

pw.Widget _stat(String label, String value) => pw.Expanded(
      child: pw.Container(
        padding: const pw.EdgeInsets.all(12),
        decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.grey300), borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8))),
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Text(value, style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold)),
          pw.Text(label, style: const pw.TextStyle(color: _muted, fontSize: 9)),
        ]),
      ),
    );
