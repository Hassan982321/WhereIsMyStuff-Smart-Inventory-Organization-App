import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router/routes.dart';
import '../../../../core/widgets/state_widgets.dart';
import '../../data/qr_repository.dart';
import '../qr_targets.dart';

/// Opens a label scanned with the phone's own camera
/// (deep link `whereismystuff://app/q/<token>`).
class QrResolvePage extends ConsumerStatefulWidget {
  const QrResolvePage({super.key, required this.token});
  final String token;

  @override
  ConsumerState<QrResolvePage> createState() => _QrResolvePageState();
}

class _QrResolvePageState extends ConsumerState<QrResolvePage> {
  QrResolution? _result;

  @override
  void initState() {
    super.initState();
    _resolve();
  }

  Future<void> _resolve() async {
    setState(() => _result = null);
    final r = await ref.read(qrRepositoryProvider).resolve(QrRepository.payloadFor(widget.token));
    if (!mounted) return;
    if (r case QrFound(:final targetType, :final targetId)) {
      context.pushReplacement(routeForQrTarget(targetType, targetId));
      return;
    }
    setState(() => _result = r);
  }

  @override
  Widget build(BuildContext context) {
    final r = _result;
    return Scaffold(
      appBar: AppBar(),
      body: switch (r) {
        null => const LoadingWidget(message: 'Opening label…'),
        QrInvalid() => EmptyStateWidget(
            icon: Icons.qr_code_2_rounded,
            title: 'Not a valid label',
            message: 'This link isn’t a WhereIsMyStuff QR label.',
            actionLabel: 'Go home',
            onAction: () => context.go(Routes.home),
          ),
        _ => EmptyStateWidget(
            icon: Icons.link_off_rounded,
            title: 'Label not available',
            message: 'This label no longer points to anything you can access. If it was just created on another device, sync and try again.',
            actionLabel: 'Try again',
            onAction: _resolve,
            secondaryActionLabel: 'Go home',
            onSecondaryAction: () => context.go(Routes.home),
          ),
      },
    );
  }
}
