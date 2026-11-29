import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../../app/startup/app_launch_controller.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_dimens.dart';
import '../../../../core/services/notification_service.dart';
import '../../../../core/widgets/system_bars.dart';
import '../../../../l10n/app_localizations.dart';

/// Animated brand splash. Shown for at least [minDuration] while services
/// initialize, then the router redirect picks the next screen.
class SplashPage extends ConsumerStatefulWidget {
  const SplashPage({super.key});
  static const minDuration = Duration(milliseconds: 1300);

  @override
  ConsumerState<SplashPage> createState() => _SplashPageState();
}

class _SplashPageState extends ConsumerState<SplashPage> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));
  late final Animation<double> _logoScale = Tween(begin: 0.8, end: 1.0).animate(
    CurvedAnimation(
      parent: _c,
      curve: const Interval(0, 0.6, curve: Curves.easeOutBack),
    ),
  );
  late final Animation<double> _logoFade = CurvedAnimation(
    parent: _c,
    curve: const Interval(0, 0.45, curve: Curves.easeOut),
  );
  late final Animation<double> _textFade = CurvedAnimation(
    parent: _c,
    curve: const Interval(0.35, 1, curve: Curves.easeOut),
  );
  late final Animation<Offset> _textSlide = Tween(begin: const Offset(0, 0.4), end: Offset.zero).animate(_textFade);

  @override
  void initState() {
    super.initState();
    _c.forward();
    _boot();
  }

  Future<void> _boot() async {
    final started = DateTime.now();
    try {
      await ref.read(notificationServiceProvider).init();
    } catch (_) {
      // Notifications are optional; the app works without them.
    }
    final left = SplashPage.minDuration - DateTime.now().difference(started);
    if (left > Duration.zero) await Future<void>.delayed(left);
    if (mounted) ref.read(appLaunchProvider.notifier).finishSplash();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) _c.value = 1;
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const c = AppColors.light;
    final l = AppLocalizations.of(context);
    return SystemBarsStyle.lightIcons(
      navBackground: Brightness.dark,
      child: Scaffold(
        body: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [c.primaryDark, c.primary],
            ),
          ),
          child: Stack(
            children: [
              const Positioned(top: -80, right: -60, child: _Glow(size: 260)),
              const Positioned(bottom: -100, left: -80, child: _Glow(size: 320)),
              SizedBox.expand(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    FadeTransition(
                      opacity: _logoFade,
                      child: ScaleTransition(
                        scale: _logoScale,
                        child: SvgPicture.asset(
                          'assets/icons/logo_mark.svg',
                          width: 96,
                          height: 96,
                          semanticsLabel: 'WhereIsMyStuff logo',
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    FadeTransition(
                      opacity: _textFade,
                      child: SlideTransition(
                        position: _textSlide,
                        child: Column(
                          children: [
                            Text(l.appName, style: context.text.headlineSmall?.copyWith(color: Colors.white)),
                            const SizedBox(height: AppSpacing.xs),
                            Text(
                              l.tagline,
                              style: context.text.bodyMedium?.copyWith(color: Colors.white.withValues(alpha: 0.8)),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Glow extends StatelessWidget {
  const _Glow({required this.size});
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: 0.05)),
  );
}
