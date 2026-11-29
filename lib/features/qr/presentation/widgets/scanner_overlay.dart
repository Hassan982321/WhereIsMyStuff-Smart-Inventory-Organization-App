import 'package:flutter/material.dart';

import '../../../../app/theme/app_effects.dart';

/// Dimmed overlay with a rounded cut-out and animated corner brackets.
class ScannerOverlay extends StatefulWidget {
  const ScannerOverlay({super.key, this.success = false, this.error = false});
  final bool success;
  final bool error;

  @override
  State<ScannerOverlay> createState() => _ScannerOverlayState();
}

class _ScannerOverlayState extends State<ScannerOverlay> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (AppMotion.reduced(context)) {
      _pulse.stop();
    } else if (!_pulse.isAnimating) {
      _pulse.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.success ? const Color(0xFF5DB585) : (widget.error ? const Color(0xFFE88080) : Colors.white);
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _pulse,
        builder: (_, _) => CustomPaint(
          size: Size.infinite,
          painter: _OverlayPainter(color: color, t: Curves.easeInOut.transform(_pulse.value), flash: widget.success),
        ),
      ),
    );
  }
}

class _OverlayPainter extends CustomPainter {
  _OverlayPainter({required this.color, required this.t, required this.flash});
  final Color color;
  final double t;
  final bool flash;

  @override
  void paint(Canvas canvas, Size size) {
    final side = (size.shortestSide * 0.68).clamp(200.0, 300.0);
    final rect = Rect.fromCenter(center: Offset(size.width / 2, size.height * 0.44), width: side, height: side);
    final rr = RRect.fromRectAndRadius(rect, const Radius.circular(28));

    final dim = Path()
      ..addRect(Offset.zero & size)
      ..addRRect(rr)
      ..fillType = PathFillType.evenOdd;
    canvas.drawPath(dim, Paint()..color = Colors.black.withValues(alpha: 0.55));

    if (flash) canvas.drawRRect(rr, Paint()..color = color.withValues(alpha: 0.18));

    final inset = 6 * t;
    final r = rect.deflate(-inset);
    const len = 34.0;
    const radius = 22.0;
    final p = Paint()
      ..color = color
      ..strokeWidth = 5
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    void corner(Offset o, double sx, double sy) {
      final path = Path()
        ..moveTo(o.dx, o.dy + sy * len)
        ..lineTo(o.dx, o.dy + sy * radius)
        ..quadraticBezierTo(o.dx, o.dy, o.dx + sx * radius, o.dy)
        ..lineTo(o.dx + sx * len, o.dy);
      canvas.drawPath(path, p);
    }

    corner(r.topLeft, 1, 1);
    corner(r.topRight, -1, 1);
    corner(r.bottomLeft, 1, -1);
    corner(r.bottomRight, -1, -1);
  }

  @override
  bool shouldRepaint(_OverlayPainter old) => old.t != t || old.color != color || old.flash != flash;
}
