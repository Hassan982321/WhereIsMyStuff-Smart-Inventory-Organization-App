import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_effects.dart';
import '../errors/failure.dart';

/// Heart toggle with a small "pop" animation when favourited.
///
/// Optimistic: the heart flips the moment it is tapped. [onChanged] saves the
/// change (locally first, then it uploads in the background). If saving fails
/// the heart flips back and a message with "Retry" is shown, so a failed
/// change is never shown as saved.
class FavoriteButton extends StatefulWidget {
  const FavoriteButton({super.key, required this.isFavorite, required this.onChanged, this.size = 22, this.filledBackground = false});

  final bool isFavorite;
  final FutureOr<void> Function(bool value) onChanged;
  final double size;
  final bool filledBackground;

  @override
  State<FavoriteButton> createState() => _FavoriteButtonState();
}

class _FavoriteButtonState extends State<FavoriteButton> with SingleTickerProviderStateMixin {
  late final AnimationController _pop = AnimationController(vsync: this, duration: AppMotion.slow);
  // Overshoot is applied per segment: TweenSequence requires input within 0…1.
  late final Animation<double> _scale = TweenSequence<double>([
    TweenSequenceItem(tween: Tween<double>(begin: 1, end: 1.3).chain(CurveTween(curve: Curves.easeOut)), weight: 40),
    TweenSequenceItem(tween: Tween<double>(begin: 1.3, end: 1).chain(CurveTween(curve: AppMotion.pop)), weight: 60),
  ]).animate(_pop);

  @override
  void dispose() {
    _pop.dispose();
    super.dispose();
  }

  /// Value shown while the save is in flight (null = show [FavoriteButton.isFavorite]).
  bool? _pending;

  bool get _value => _pending ?? widget.isFavorite;

  @override
  void didUpdateWidget(FavoriteButton old) {
    super.didUpdateWidget(old);
    // The saved state has arrived from the database: stop overriding it.
    if (_pending != null && widget.isFavorite == _pending) _pending = null;
  }

  Future<void> _toggle() => _save(!_value);

  Future<void> _save(bool next) async {
    HapticFeedback.lightImpact();
    if (next && !AppMotion.reduced(context)) _pop.forward(from: 0);
    setState(() => _pending = next);
    try {
      await widget.onChanged(next);
    } catch (e) {
      if (!mounted) return;
      setState(() => _pending = null); // back to the real (saved) state
      ScaffoldMessenger.maybeOf(context)
        ?..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          content: Text('Couldn’t update favorite: ${friendlyError(e)}'),
          action: SnackBarAction(label: 'Retry', onPressed: () => _save(next)),
        ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final icon = ScaleTransition(
      scale: _scale,
      child: Icon(
        _value ? Icons.favorite_rounded : Icons.favorite_border_rounded,
        color: _value ? c.error : (widget.filledBackground ? const Color(0xFF202923) : c.textSecondary),
        size: widget.size,
      ),
    );
    return Semantics(
      button: true,
      toggled: _value,
      label: _value ? 'Remove from favorites' : 'Add to favorites',
      excludeSemantics: true,
      child: SizedBox(
        width: 48,
        height: 48,
        child: Material(
          type: MaterialType.transparency,
          child: InkResponse(
            onTap: _toggle,
            radius: 24,
            child: Center(
              child: widget.filledBackground
                  ? Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.94), shape: BoxShape.circle),
                      alignment: Alignment.center,
                      child: icon,
                    )
                  : icon,
            ),
          ),
        ),
      ),
    );
  }
}
