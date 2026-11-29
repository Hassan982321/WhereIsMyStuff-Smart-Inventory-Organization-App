import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../../app/startup/app_launch_controller.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_dimens.dart';
import '../../../../app/theme/app_effects.dart';
import '../../../../core/widgets/app_buttons.dart';
import '../../../../l10n/app_localizations.dart';

class OnboardingPage extends ConsumerStatefulWidget {
  const OnboardingPage({super.key});

  @override
  ConsumerState<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends ConsumerState<OnboardingPage> {
  final _controller = PageController();
  int _index = 0;
  bool _finishing = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    if (_finishing) return;
    setState(() => _finishing = true);
    await ref.read(appLaunchProvider.notifier).completeOnboarding();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = context.colors;
    final h = AppSpacing.screen(context);
    final slides = [
      (l.onboarding1Title, l.onboarding1Body, 'assets/illustrations/onboarding_remember.svg'),
      (l.onboarding2Title, l.onboarding2Body, 'assets/illustrations/onboarding_organize.svg'),
      (l.onboarding3Title, l.onboarding3Body, 'assets/illustrations/onboarding_find.svg'),
    ];
    final isLast = _index == slides.length - 1;

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            SizedBox(
              height: AppSizes.topBarHeight,
              child: Row(
                children: [
                  SizedBox(width: h),
                  SvgPicture.asset('assets/icons/logo_color.svg', width: 32, height: 32, excludeFromSemantics: true),
                  const SizedBox(width: AppSpacing.xs),
                  Text(l.appName, style: context.text.titleSmall),
                  const Spacer(),
                  AnimatedOpacity(
                    opacity: isLast ? 0 : 1,
                    duration: AppMotion.of(context, AppMotion.fast),
                    child: IgnorePointer(ignoring: isLast, child: TextButton(onPressed: _finish, child: Text(l.onboardingSkip))),
                  ),
                  SizedBox(width: h - AppSpacing.xs),
                ],
              ),
            ),
            Expanded(
              child: PageView.builder(
                controller: _controller,
                itemCount: slides.length,
                onPageChanged: (i) => setState(() => _index = i),
                itemBuilder: (context, i) => AnimatedBuilder(
                  animation: _controller,
                  builder: (context, _) {
                    final page = _controller.hasClients && _controller.position.haveDimensions ? (_controller.page ?? _index.toDouble()) : _index.toDouble();
                    final offset = AppMotion.reduced(context) ? 0.0 : (i - page);
                    final s = slides[i];
                    return LayoutBuilder(
                      builder: (context, cons) => SingleChildScrollView(
                        padding: EdgeInsets.symmetric(horizontal: h),
                        child: ConstrainedBox(
                          constraints: BoxConstraints(minHeight: cons.maxHeight),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Center(
                                child: Transform.translate(
                                  offset: Offset(offset * 60, 0),
                                  child: Opacity(
                                    opacity: (1 - offset.abs()).clamp(0.0, 1.0),
                                    child: SvgPicture.asset(s.$3, height: (cons.maxHeight * 0.46).clamp(160.0, 300.0), excludeFromSemantics: true),
                                  ),
                                ),
                              ),
                              const SizedBox(height: AppSpacing.xl),
                              Transform.translate(
                                offset: Offset(offset * 28, 0),
                                child: Semantics(header: true, child: Text(s.$1, style: context.text.displaySmall)),
                              ),
                              const SizedBox(height: AppSpacing.sm),
                              Text(s.$2, style: context.text.bodyLarge?.copyWith(color: c.textSecondaryStrong)),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(h, AppSpacing.md, h, AppSpacing.lg),
              child: Row(
                children: [
                  Semantics(
                    label: 'Page ${_index + 1} of ${slides.length}',
                    excludeSemantics: true,
                    child: Row(children: [
                      for (var i = 0; i < slides.length; i++)
                        AnimatedContainer(
                          duration: AppMotion.of(context, AppMotion.base),
                          curve: AppMotion.enter,
                          margin: const EdgeInsets.only(right: 6),
                          width: i == _index ? 26 : 8,
                          height: 8,
                          decoration: BoxDecoration(color: i == _index ? c.primary : c.border, borderRadius: AppRadius.pillAll),
                        ),
                    ]),
                  ),
                  const Spacer(),
                  SizedBox(
                    width: 180,
                    child: PrimaryButton(
                      label: isLast ? l.onboardingStart : l.onboardingContinue,
                      icon: isLast ? null : Icons.arrow_forward_rounded,
                      isLoading: _finishing,
                      onPressed: () => isLast
                          ? _finish()
                          : _controller.nextPage(duration: AppMotion.of(context, AppMotion.slow), curve: AppMotion.enter),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
