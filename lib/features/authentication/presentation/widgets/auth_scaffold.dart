import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_dimens.dart';
import '../../../../core/widgets/app_buttons.dart';
import '../../../../core/widgets/system_bars.dart';

/// Premium auth layout: brand gradient header with illustration, then a
/// rounded content sheet. Keyboard-aware and scrollable.
class AuthScaffold extends StatelessWidget {
  const AuthScaffold({
    super.key,
    required this.title,
    required this.subtitle,
    required this.child,
    this.showBack = false,
    this.illustration = 'assets/illustrations/auth_hero.svg',
  });

  final String title;
  final String subtitle;
  final Widget child;
  final bool showBack;
  final String illustration;

  @override
  Widget build(BuildContext context) {
    const brand = AppColors.light;
    final c = context.colors;
    final h = AppSpacing.screen(context);
    final top = MediaQuery.paddingOf(context).top;
    // Brand gradient header: light status-bar icons.
    return SystemBarsStyle.lightIcons(
      child: Scaffold(
        backgroundColor: brand.primaryDark,
        body: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: MediaQuery.sizeOf(context).height),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: EdgeInsets.fromLTRB(h, top + AppSpacing.sm, h, AppSpacing.xl),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [brand.primary, brand.primaryDark],
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          if (showBack)
                            CircleIconButton(
                              icon: Icons.arrow_back_rounded,
                              tooltip: 'Back',
                              background: Colors.white.withValues(alpha: 0.12),
                              foreground: Colors.white,
                              onPressed: () => Navigator.of(context).maybePop(),
                            )
                          else ...[
                            SvgPicture.asset(
                              'assets/icons/logo_mark.svg',
                              width: 32,
                              height: 32,
                              excludeFromSemantics: true,
                            ),
                            const SizedBox(width: AppSpacing.xs),
                            Text('WhereIsMyStuff', style: context.text.titleSmall?.copyWith(color: Colors.white)),
                          ],
                        ],
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Center(child: SvgPicture.asset(illustration, height: 150, excludeFromSemantics: true)),
                      const SizedBox(height: AppSpacing.md),
                      Semantics(
                        header: true,
                        child: Text(title, style: context.text.headlineMedium?.copyWith(color: Colors.white)),
                      ),
                      const SizedBox(height: AppSpacing.xxs),
                      Text(
                        subtitle,
                        style: context.text.bodyMedium?.copyWith(color: Colors.white.withValues(alpha: 0.82)),
                      ),
                    ],
                  ),
                ),
                Container(
                  constraints: BoxConstraints(minHeight: MediaQuery.sizeOf(context).height * 0.5),
                  decoration: BoxDecoration(
                    color: c.background,
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
                  ),
                  transform: Matrix4.translationValues(0, -AppSpacing.md, 0),
                  padding: EdgeInsets.fromLTRB(
                    h,
                    AppSpacing.lg,
                    h,
                    AppSpacing.lg + MediaQuery.viewInsetsOf(context).bottom,
                  ),
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 480), child: child),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Informational banner card (e.g. "Cloud sync isn't configured").
class InfoBanner extends StatelessWidget {
  const InfoBanner({super.key, required this.icon, required this.text, this.color, this.background});
  final IconData icon;
  final String text;
  final Color? color;
  final Color? background;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(color: background ?? c.infoContainer, borderRadius: AppRadius.mdAll),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color ?? c.info, size: 20),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(text, style: context.text.bodySmall?.copyWith(color: c.textPrimary)),
          ),
        ],
      ),
    );
  }
}
