import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pretty_qr_code/pretty_qr_code.dart';

import '../../../../app/router/routes.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_dimens.dart';
import '../../../../app/theme/app_effects.dart';
import '../../../../core/widgets/app_buttons.dart';
import '../../../../core/widgets/app_feedback.dart';
import '../../../../core/widgets/state_widgets.dart';
import '../../../items/data/catalog_provider.dart';
import '../../data/qr_repository.dart';
import '../pdf/qr_label_pdf.dart';
import '../qr_actions.dart';
import '../qr_targets.dart';

/// Shows the QR label for a home, room, container or item.
class QrCodePage extends ConsumerStatefulWidget {
  const QrCodePage({super.key, required this.type, required this.id});
  final String type;
  final String id;

  @override
  ConsumerState<QrCodePage> createState() => _QrCodePageState();
}

class _QrCodePageState extends ConsumerState<QrCodePage> {
  String? _token;
  Object? _error;
  bool _busy = false;
  bool _started = false;

  Future<void> _load(QrTargetInfo info) async {
    try {
      final t = await ref.read(qrRepositoryProvider).tokenFor(targetType: widget.type, targetId: widget.id, homeId: info.homeId);
      if (mounted) setState(() => _token = t);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _regenerate(QrTargetInfo info) async {
    final ok = await ConfirmationDialog.show(
      context,
      title: 'Create a new label?',
      message: 'Labels you already printed for “${info.title}” will stop working. Print and stick the new one afterwards.',
      confirmLabel: 'Regenerate',
      icon: Icons.autorenew_rounded,
    );
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    await runGuarded(context, () async {
      final t = await ref.read(qrRepositoryProvider).regenerate(targetType: widget.type, targetId: widget.id, homeId: info.homeId);
      if (mounted) setState(() => _token = t);
    }, success: 'New label created');
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final catalog = ref.watch(catalogProvider).value;
    if (catalog == null) return const Scaffold(body: LoadingWidget());
    final info = describeQrTarget(catalog, widget.type, widget.id);
    if (info == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const EmptyStateWidget(icon: Icons.link_off_rounded, title: 'Nothing to label', message: 'This location or item no longer exists.'),
      );
    }
    if (!_started) {
      _started = true;
      _load(info);
    }

    final c = context.colors;
    final payload = _token == null ? null : QrRepository.payloadFor(_token!);
    final label = payload == null ? null : QrLabel(title: info.title, subtitle: info.subtitle, payload: payload);
    final h = AppSpacing.screen(context);

    return Scaffold(
      appBar: AppBar(title: const Text('QR label')),
      body: _error != null
          ? ErrorStateWidget(message: 'Couldn’t create the label.', onRetry: () => setState(() {
                _error = null;
                _started = false;
              }))
          : ListView(
              padding: EdgeInsets.fromLTRB(h, AppSpacing.sm, h, AppSpacing.xxl),
              children: [
                Center(
                  child: Container(
                    constraints: const BoxConstraints(maxWidth: 360),
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: AppRadius.xlAll,
                      boxShadow: AppShadows.md(Brightness.light),
                      border: context.isDark ? null : Border.all(color: c.border),
                    ),
                    child: Column(children: [
                      Row(children: [
                        Icon(info.icon, color: brandQrColor),
                        const SizedBox(width: AppSpacing.xs),
                        Expanded(
                          child: Text(info.title,
                              style: context.text.titleLarge?.copyWith(color: const Color(0xFF202923)), maxLines: 1, overflow: TextOverflow.ellipsis),
                        ),
                      ]),
                      if (info.subtitle.isNotEmpty)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Text(info.subtitle, style: context.text.bodySmall?.copyWith(color: const Color(0xFF6A736B))),
                        ),
                      const SizedBox(height: AppSpacing.md),
                      AspectRatio(
                        aspectRatio: 1,
                        child: payload == null
                            ? const Center(child: CircularProgressIndicator())
                            : Semantics(
                                label: 'QR code for ${info.title}',
                                child: PrettyQrView.data(data: payload, decoration: brandQrDecoration()),
                              ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Text('Scan with WhereIsMyStuff', style: context.text.labelSmall?.copyWith(color: const Color(0xFF6A736B))),
                    ]),
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                Row(children: [
                  Expanded(child: TonalButton(label: 'Save', icon: Icons.download_rounded, onPressed: payload == null ? null : () => saveQrToGallery(context, payload, info.title))),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(child: TonalButton(label: 'Share', icon: Icons.ios_share_rounded, onPressed: payload == null ? null : () => shareQrPng(context, payload, info.title))),
                ]),
                const SizedBox(height: AppSpacing.sm),
                PrimaryButton(label: 'Print label', icon: Icons.print_rounded, onPressed: label == null ? null : () => printQrLabels(context, ref, [label], jobName: info.title)),
                const SizedBox(height: AppSpacing.sm),
                TextButton.icon(
                  onPressed: () => context.push(routeForQrTarget(widget.type, widget.id)),
                  icon: const Icon(Icons.open_in_new_rounded),
                  label: Text('Open ${info.title}'),
                ),
                TextButton.icon(
                  onPressed: () => context.push(Routes.qrLabels),
                  icon: const Icon(Icons.grid_view_rounded),
                  label: const Text('Print several labels at once'),
                ),
                const SizedBox(height: AppSpacing.md),
                Container(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  decoration: BoxDecoration(color: c.secondary.withValues(alpha: 0.5), borderRadius: AppRadius.mdAll),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Icon(Icons.lock_outline_rounded, size: 20, color: c.onSecondary),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        'The code holds only a random key — no names or personal details. Only you and members of your household can open it.',
                        style: context.text.bodySmall?.copyWith(color: c.onSecondary),
                      ),
                    ),
                  ]),
                ),
                const SizedBox(height: AppSpacing.sm),
                SecondaryButton(label: 'Regenerate label', icon: Icons.autorenew_rounded, isLoading: _busy, onPressed: () => _regenerate(info)),
              ],
            ),
    );
  }
}
