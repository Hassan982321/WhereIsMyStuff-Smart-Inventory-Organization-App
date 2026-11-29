import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_dimens.dart';
import '../../../../app/theme/app_effects.dart';
import '../../../../core/widgets/app_buttons.dart';
import '../../../../core/widgets/system_bars.dart';
import '../../data/qr_repository.dart';
import '../qr_targets.dart';
import '../widgets/scanner_overlay.dart';

/// Full-screen QR scanner for WhereIsMyStuff labels.
class ScanPage extends ConsumerStatefulWidget {
  const ScanPage({super.key});

  @override
  ConsumerState<ScanPage> createState() => _ScanPageState();
}

enum _ScanState { scanning, resolving, success, invalid, unavailable }

class _ScanPageState extends ConsumerState<ScanPage> {
  final _controller = MobileScannerController(
    detectionSpeed: DetectionSpeed.noDuplicates,
    formats: const [BarcodeFormat.qrCode],
  );
  _ScanState _state = _ScanState.scanning;
  String? _lastValue;
  DateTime _lastAt = DateTime(2000);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _onDetect(BarcodeCapture capture) async {
    if (_state != _ScanState.scanning) return;
    final raw = capture.barcodes.map((b) => b.rawValue).whereType<String>().firstOrNull;
    if (raw == null) return;
    if (raw == _lastValue && DateTime.now().difference(_lastAt).inSeconds < 3) return;
    _lastValue = raw;
    _lastAt = DateTime.now();
    setState(() => _state = _ScanState.resolving);
    HapticFeedback.selectionClick();
    final result = await ref.read(qrRepositoryProvider).resolve(raw);
    if (!mounted) return;
    switch (result) {
      case QrFound(:final targetType, :final targetId):
        HapticFeedback.mediumImpact();
        setState(() => _state = _ScanState.success);
        await Future<void>.delayed(AppMotion.of(context, const Duration(milliseconds: 350)));
        if (mounted) context.pushReplacement(routeForQrTarget(targetType, targetId));
      case QrInvalid():
        HapticFeedback.heavyImpact();
        setState(() => _state = _ScanState.invalid);
      case QrUnavailable():
        HapticFeedback.heavyImpact();
        setState(() => _state = _ScanState.unavailable);
    }
  }

  void _reset() => setState(() {
    _state = _ScanState.scanning;
    _lastValue = null;
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return SystemBarsStyle.lightIcons(
      navBackground: Brightness.dark,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          fit: StackFit.expand,
          children: [
            MobileScanner(
              controller: _controller,
              onDetect: _onDetect,
              errorBuilder: (context, error) => _ScannerError(error: error),
            ),
            ScannerOverlay(
              success: _state == _ScanState.success,
              error: _state == _ScanState.invalid || _state == _ScanState.unavailable,
            ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.sm),
                child: Row(
                  children: [
                    CircleIconButton(
                      icon: Icons.close_rounded,
                      tooltip: 'Close scanner',
                      background: Colors.black.withValues(alpha: 0.45),
                      foreground: Colors.white,
                      onPressed: () => context.pop(),
                    ),
                    const Spacer(),
                    ValueListenableBuilder<MobileScannerState>(
                      valueListenable: _controller,
                      builder: (context, s, _) => s.torchState == TorchState.unavailable
                          ? const SizedBox.shrink()
                          : CircleIconButton(
                              icon: s.torchState == TorchState.on ? Icons.flash_on_rounded : Icons.flash_off_rounded,
                              tooltip: 'Toggle flashlight',
                              background: Colors.black.withValues(alpha: 0.45),
                              foreground: Colors.white,
                              onPressed: _controller.toggleTorch,
                            ),
                    ),
                  ],
                ),
              ),
            ),
            Positioned(
              left: AppSpacing.lg,
              right: AppSpacing.lg,
              bottom: MediaQuery.paddingOf(context).bottom + AppSpacing.xl,
              child: AnimatedSwitcher(
                duration: AppMotion.of(context, AppMotion.base),
                child: switch (_state) {
                  _ScanState.invalid => _ResultCard(
                    key: const ValueKey('invalid'),
                    icon: Icons.qr_code_2_rounded,
                    color: c.warning,
                    title: 'This isn’t a WhereIsMyStuff label',
                    message: 'Scan a QR label printed from the app.',
                    onRetry: _reset,
                  ),
                  _ScanState.unavailable => _ResultCard(
                    key: const ValueKey('unavailable'),
                    icon: Icons.link_off_rounded,
                    color: c.error,
                    title: 'Label not available',
                    message: 'This label no longer points to anything you can access.',
                    onRetry: _reset,
                  ),
                  _ScanState.resolving => const _Hint(key: ValueKey('r'), text: 'Looking it up…', busy: true),
                  _ScanState.success => const _Hint(
                    key: ValueKey('s'),
                    text: 'Found it!',
                    icon: Icons.check_circle_rounded,
                  ),
                  _ => const _Hint(key: ValueKey('h'), text: 'Point at a WhereIsMyStuff label'),
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Hint extends StatelessWidget {
  const _Hint({super.key, required this.text, this.busy = false, this.icon});
  final String text;
  final bool busy;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Center(
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.6), borderRadius: AppRadius.pillAll),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (busy)
            const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
            ),
          if (icon != null) Icon(icon, color: const Color(0xFF5DB585), size: 20),
          if (busy || icon != null) const SizedBox(width: 10),
          Text(text, style: context.text.titleSmall?.copyWith(color: Colors.white)),
        ],
      ),
    ),
  );
}

class _ResultCard extends StatelessWidget {
  const _ResultCard({
    super.key,
    required this.icon,
    required this.color,
    required this.title,
    required this.message,
    required this.onRetry,
  });
  final IconData icon;
  final Color color;
  final String title;
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(color: c.surface, borderRadius: AppRadius.xlAll),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(color: color.withValues(alpha: 0.16), shape: BoxShape.circle),
                child: Icon(icon, color: color),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: context.text.titleSmall),
                    Text(message, style: context.text.bodySmall),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          PrimaryButton(label: 'Scan again', icon: Icons.refresh_rounded, onPressed: onRetry, compact: true),
        ],
      ),
    );
  }
}

class _ScannerError extends StatelessWidget {
  const _ScannerError({required this.error});
  final MobileScannerException error;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final denied = error.errorCode == MobileScannerErrorCode.permissionDenied;
    return ColoredBox(
      color: c.background,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 88,
                height: 88,
                decoration: BoxDecoration(color: c.secondary, shape: BoxShape.circle),
                child: Icon(
                  denied ? Icons.no_photography_rounded : Icons.videocam_off_rounded,
                  size: 40,
                  color: c.onSecondary,
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              Text(
                denied ? 'Camera access needed' : 'Camera unavailable',
                style: context.text.titleLarge,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                denied
                    ? 'Allow camera access to scan QR labels on your boxes and shelves. Nothing is recorded or uploaded.'
                    : 'The camera couldn’t be started. Close other apps using it and try again.',
                style: context.text.bodyMedium?.copyWith(color: c.textSecondaryStrong),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.lg),
              if (denied)
                PrimaryButton(
                  label: 'Open settings',
                  icon: Icons.settings_rounded,
                  onPressed: () => openAppSettings(),
                  expanded: false,
                ),
              const SizedBox(height: AppSpacing.xs),
              TextButton(onPressed: () => Navigator.of(context).maybePop(), child: const Text('Go back')),
            ],
          ),
        ),
      ),
    );
  }
}
