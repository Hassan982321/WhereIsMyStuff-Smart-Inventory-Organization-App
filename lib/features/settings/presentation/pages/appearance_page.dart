import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_dimens.dart';
import '../../../../app/theme/app_effects.dart';
import '../../../../core/services/app_settings.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_top_bar.dart';
import '../../../../l10n/app_localizations.dart';

class AppearancePage extends ConsumerWidget {
  const AppearancePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final mode = ref.watch(themeModeProvider);
    final locale = ref.watch(localeProvider);
    return PageScaffold(
      title: 'Appearance',
      body: ListView(
        padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
        children: [
          SectionHeader(title: l.theme, padding: const EdgeInsets.only(top: AppSpacing.sm, bottom: AppSpacing.sm)),
          Row(children: [
            for (final (m, label, icon) in [
              (ThemeMode.system, 'System', Icons.brightness_auto_rounded),
              (ThemeMode.light, 'Light', Icons.light_mode_rounded),
              (ThemeMode.dark, 'Dark', Icons.dark_mode_rounded),
            ]) ...[
              Expanded(
                child: _ThemePreview(
                  mode: m,
                  label: label,
                  icon: icon,
                  selected: mode == m,
                  onTap: () => ref.read(themeModeProvider.notifier).set(m),
                ),
              ),
              if (m != ThemeMode.dark) const SizedBox(width: AppSpacing.sm),
            ],
          ]),
          SectionHeader(title: l.language, padding: const EdgeInsets.only(top: AppSpacing.lg, bottom: AppSpacing.sm)),
          AppCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: RadioGroup<String>(
              groupValue: locale?.languageCode ?? 'system',
              onChanged: (v) => ref.read(localeProvider.notifier).set(v == null || v == 'system' ? null : Locale(v)),
              child: const Column(children: [
                RadioListTile<String>(value: 'system', title: Text('System default'), subtitle: Text('Follow your phone’s language')),
                RadioListTile<String>(value: 'en', title: Text('English')),
                RadioListTile<String>(value: 'ur', title: Text('اردو (Urdu)'), subtitle: Text('Right-to-left layout · core screens translated')),
              ]),
            ),
          ),
        ],
      ),
    );
  }
}

class _ThemePreview extends StatelessWidget {
  const _ThemePreview({required this.mode, required this.label, required this.icon, required this.selected, required this.onTap});
  final ThemeMode mode;
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final platformDark = MediaQuery.platformBrightnessOf(context) == Brightness.dark;
    final p = switch (mode) {
      ThemeMode.light => AppColors.light,
      ThemeMode.dark => AppColors.dark,
      ThemeMode.system => platformDark ? AppColors.dark : AppColors.light,
    };
    return Semantics(
      selected: selected,
      button: true,
      label: '$label theme',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: AppMotion.of(context, AppMotion.fast),
          padding: const EdgeInsets.all(AppSpacing.xs),
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: AppRadius.lgAll,
            border: Border.all(color: selected ? c.primary : c.border, width: selected ? 2 : 1),
          ),
          child: Column(children: [
            Container(
              height: 96,
              decoration: BoxDecoration(color: p.background, borderRadius: AppRadius.mdAll),
              padding: const EdgeInsets.all(8),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Container(height: 8, width: 40, decoration: BoxDecoration(color: p.textPrimary, borderRadius: AppRadius.pillAll)),
                const SizedBox(height: 6),
                Container(
                  height: 28,
                  decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(6), border: Border.all(color: p.border)),
                ),
                const Spacer(),
                Container(height: 14, decoration: BoxDecoration(color: p.primary, borderRadius: BorderRadius.circular(5))),
              ]),
            ),
            const SizedBox(height: AppSpacing.xs),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(icon, size: 16, color: selected ? c.primary : c.textSecondary),
              const SizedBox(width: 4),
              Text(label, style: context.text.labelMedium?.copyWith(color: selected ? c.primary : null)),
            ]),
          ]),
        ),
      ),
    );
  }
}
