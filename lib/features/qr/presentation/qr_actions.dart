import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gal/gal.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pretty_qr_code/pretty_qr_code.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../../../app/theme/app_colors.dart';
import '../../../core/services/preferences.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_feedback.dart';
import 'pdf/qr_label_pdf.dart';

const brandQrColor = Color(0xFF174C3C);

PrettyQrDecoration brandQrDecoration({bool background = false}) => PrettyQrDecoration(
      shape: const PrettyQrSmoothSymbol(color: brandQrColor, roundFactor: 0.9),
      background: background ? Colors.white : null,
      quietZone: background ? const PrettyQrQuietZone.modules(3) : null,
    );

/// Renders a QR payload to PNG bytes (white background, brand colour).
Future<Uint8List> renderQrPng(String payload, {int size = 1024}) async {
  final image = QrImage(QrCode.fromData(data: payload, errorCorrectLevel: QrErrorCorrectLevel.M));
  final bytes = await image.toImageAsBytes(size: size, decoration: brandQrDecoration(background: true));
  if (bytes == null) throw StateError('QR rendering failed');
  return bytes.buffer.asUint8List();
}

String _safeName(String s) => s.replaceAll(RegExp(r'[^A-Za-z0-9_-]+'), '_');

Future<void> saveQrToGallery(BuildContext context, String payload, String title) async {
  await runGuarded(context, () async {
    if (!await Gal.hasAccess(toAlbum: true)) {
      final granted = await Gal.requestAccess(toAlbum: true);
      if (!granted) throw StateError('Photo library access was denied');
    }
    await Gal.putImageBytes(await renderQrPng(payload), name: 'wims_${_safeName(title)}', album: 'WhereIsMyStuff');
  }, success: 'Saved to your photos');
}

Future<void> shareQrPng(BuildContext context, String payload, String title) async {
  await runGuarded(context, () async {
    final dir = await getTemporaryDirectory();
    final file = File(p.join(dir.path, 'wims_label_${_safeName(title)}.png'));
    await file.writeAsBytes(await renderQrPng(payload));
    await SharePlus.instance.share(ShareParams(files: [XFile(file.path, mimeType: 'image/png')], text: 'QR label: $title'));
  });
}

/// Lets the user pick a template (remembered), then opens the print dialog.
Future<void> printQrLabels(BuildContext context, WidgetRef ref, List<QrLabel> labels, {String jobName = 'WhereIsMyStuff labels'}) async {
  if (labels.isEmpty) return;
  final prefs = ref.read(sharedPreferencesProvider);
  final current = QrLabelTemplate.fromName(prefs.getString(PrefKeys.qrLabelTemplate));
  final template = await showAppSheet<QrLabelTemplate>(
    context,
    title: 'Label size',
    builder: (ctx) => Column(mainAxisSize: MainAxisSize.min, children: [
      for (final t in QrLabelTemplate.values)
        SettingsTile(
          icon: switch (t) {
            QrLabelTemplate.small => Icons.crop_square_rounded,
            QrLabelTemplate.large => Icons.crop_portrait_rounded,
            QrLabelTemplate.sheet => Icons.grid_view_rounded,
          },
          title: t.title,
          subtitle: t.description,
          trailing: t == current ? Icon(Icons.check_circle_rounded, color: ctx.colors.primary) : null,
          onTap: () => Navigator.pop(ctx, t),
        ),
    ]),
  );
  if (template == null || !context.mounted) return;
  await prefs.setString(PrefKeys.qrLabelTemplate, template.name);
  if (!context.mounted) return;
  await runGuarded(context, () async {
    final bytes = await buildQrLabelPdf(labels, template);
    await Printing.layoutPdf(onLayout: (_) async => bytes, name: jobName);
  });
}

/// Shares the label PDF instead of printing (e.g. to send to a print shop).
Future<void> shareQrLabelPdf(BuildContext context, WidgetRef ref, List<QrLabel> labels) async {
  final t = QrLabelTemplate.fromName(ref.read(sharedPreferencesProvider).getString(PrefKeys.qrLabelTemplate));
  await runGuarded(context, () async {
    final bytes = await buildQrLabelPdf(labels, t);
    await Printing.sharePdf(bytes: bytes, filename: 'wims_labels.pdf');
  });
}
