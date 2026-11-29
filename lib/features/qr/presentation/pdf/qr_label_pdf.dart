import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// One printable label.
class QrLabel {
  const QrLabel({required this.title, required this.subtitle, required this.payload});
  final String title;
  final String subtitle;

  /// QR content (`whereismystuff://app/q/<token>`) — never personal data.
  final String payload;
}

enum QrLabelTemplate {
  small('Small label', '50 × 50 mm, one per page'),
  large('Large label', 'A6, one per page'),
  sheet('A4 sheet', '24 labels per page (3 × 8)');

  const QrLabelTemplate(this.title, this.description);
  final String title;
  final String description;

  static QrLabelTemplate fromName(String? n) => values.firstWhere((t) => t.name == n, orElse: () => sheet);
}

const _brand = PdfColor.fromInt(0xFF174C3C);
const _muted = PdfColor.fromInt(0xFF6A736B);

Future<(pw.Font, pw.Font)> _fonts() async {
  try {
    final regular = pw.Font.ttf(await rootBundle.load('assets/fonts/Inter-Regular.ttf'));
    final bold = pw.Font.ttf(await rootBundle.load('assets/fonts/Inter-SemiBold.ttf'));
    return (regular, bold);
  } catch (_) {
    return (pw.Font.helvetica(), pw.Font.helveticaBold());
  }
}

/// Builds a print-ready PDF of QR labels in the chosen template.
Future<Uint8List> buildQrLabelPdf(List<QrLabel> labels, QrLabelTemplate template) async {
  final (regular, bold) = await _fonts();
  final doc = pw.Document(title: 'WhereIsMyStuff labels', creator: 'WhereIsMyStuff');

  pw.Widget label(QrLabel l, {required double qr, required double titleSize, required double subSize, bool border = false}) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(6),
      decoration: border
          ? pw.BoxDecoration(border: pw.Border.all(color: PdfColors.grey300, width: 0.5), borderRadius: pw.BorderRadius.circular(6))
          : null,
      child: pw.Column(
        mainAxisAlignment: pw.MainAxisAlignment.center,
        children: [
          pw.BarcodeWidget(barcode: pw.Barcode.qrCode(), data: l.payload, width: qr, height: qr, color: _brand),
          pw.SizedBox(height: 4),
          pw.Text(l.title, maxLines: 1, style: pw.TextStyle(font: bold, fontSize: titleSize, color: PdfColors.black), textAlign: pw.TextAlign.center),
          if (l.subtitle.isNotEmpty)
            pw.Text(l.subtitle, maxLines: 2, style: pw.TextStyle(font: regular, fontSize: subSize, color: _muted), textAlign: pw.TextAlign.center),
          pw.SizedBox(height: 2),
          pw.Text('Scan with WhereIsMyStuff', style: pw.TextStyle(font: regular, fontSize: subSize * 0.8, color: _muted)),
        ],
      ),
    );
  }

  switch (template) {
    case QrLabelTemplate.small:
      const format = PdfPageFormat(50 * PdfPageFormat.mm, 50 * PdfPageFormat.mm, marginAll: 2 * PdfPageFormat.mm);
      for (final l in labels) {
        doc.addPage(pw.Page(pageFormat: format, build: (_) => pw.Center(child: label(l, qr: 28 * PdfPageFormat.mm, titleSize: 8, subSize: 5))));
      }
    case QrLabelTemplate.large:
      for (final l in labels) {
        doc.addPage(pw.Page(
          pageFormat: PdfPageFormat.a6.copyWith(marginTop: 12, marginBottom: 12, marginLeft: 12, marginRight: 12),
          build: (_) => pw.Center(child: label(l, qr: 70 * PdfPageFormat.mm, titleSize: 18, subSize: 10)),
        ));
      }
    case QrLabelTemplate.sheet:
      const perPage = 24;
      for (var start = 0; start < labels.length; start += perPage) {
        final chunk = labels.sublist(start, (start + perPage).clamp(0, labels.length));
        doc.addPage(pw.Page(
          pageFormat: PdfPageFormat.a4.copyWith(marginTop: 24, marginBottom: 24, marginLeft: 20, marginRight: 20),
          build: (ctx) => pw.GridView(
            crossAxisCount: 3,
            childAspectRatio: 1.95,
            mainAxisSpacing: 4,
            crossAxisSpacing: 4,
            children: [for (final l in chunk) label(l, qr: 16 * PdfPageFormat.mm, titleSize: 7, subSize: 5, border: true)],
          ),
        ));
      }
  }
  return doc.save();
}
