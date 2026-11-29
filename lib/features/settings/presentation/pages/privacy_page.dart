import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router/routes.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_dimens.dart';
import '../../../../core/database/database_provider.dart';
import '../../../../core/security/app_lock.dart';
import '../../../../core/services/app_settings.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_feedback.dart';
import '../../../../core/widgets/app_top_bar.dart';

class PrivacyPage extends ConsumerWidget {
  const PrivacyPage({super.key});

  Future<void> _toggleLock(BuildContext context, WidgetRef ref, bool on, NotifierProvider<BoolPref, bool> provider, String what) async {
    if (on) {
      final bio = ref.read(biometricServiceProvider);
      if (!await bio.isAvailable()) {
        if (context.mounted) {
          AppFeedback.info(context, 'Set up a screen lock (PIN, fingerprint or face) on your phone first.');
        }
        return;
      }
      if (!await bio.authenticate('Confirm to turn on $what')) return;
    }
    await ref.read(provider.notifier).set(on);
    if (context.mounted) AppFeedback.success(context, on ? '${what[0].toUpperCase()}${what.substring(1)} turned on' : '${what[0].toUpperCase()}${what.substring(1)} turned off');
  }

  Future<void> _clearHistory(BuildContext context, WidgetRef ref) async {
    final ok = await ConfirmationDialog.show(context,
        title: 'Clear search history?', message: 'Recent searches on this device will be removed.', confirmLabel: 'Clear', destructive: true);
    if (!ok || !context.mounted) return;
    await runGuarded(context, () async {
      final db = ref.read(databaseProvider);
      await db.delete(db.searchHistory).go();
    }, success: 'Search history cleared');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    Widget sw(IconData icon, String title, String subtitle, bool value, ValueChanged<bool> onChanged, {Color? accent}) => SwitchListTile(
          value: value,
          onChanged: onChanged,
          secondary: IconTile.tinted(icon, accent ?? c.primary, size: 36),
          title: Text(title, style: context.text.titleSmall),
          subtitle: Text(subtitle),
        );
    return PageScaffold(
      title: 'Privacy & security',
      body: ListView(
        padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
        children: [
          SettingsGroup(title: 'Protection', children: [
            sw(Icons.fingerprint_rounded, 'App lock', 'Require fingerprint, face or device PIN to open the app', ref.watch(appLockEnabledProvider),
                (v) => _toggleLock(context, ref, v, appLockEnabledProvider, 'app lock')),
            sw(Icons.lock_rounded, 'Lock document vault', 'Ask to unlock before showing passports and certificates', ref.watch(vaultLockEnabledProvider),
                (v) => _toggleLock(context, ref, v, vaultLockEnabledProvider, 'vault lock'),
                accent: c.info),
            sw(Icons.visibility_off_rounded, 'Hide prices & serial numbers', 'Mask valuable details on screen', ref.watch(hideValuesProvider),
                (v) => ref.read(hideValuesProvider.notifier).set(v),
                accent: c.textSecondaryStrong),
          ]),
          SettingsGroup(title: 'Your data', children: [
            SettingsTile(
              icon: Icons.history_toggle_off_rounded,
              title: 'Clear search history',
              accent: c.warning,
              onTap: () => _clearHistory(context, ref),
            ),
            SettingsTile(icon: Icons.privacy_tip_rounded, title: 'Privacy policy', accent: c.info, onTap: () => context.push(Routes.legal('privacy'))),
          ]),
          const SizedBox(height: AppSpacing.lg),
          Text('What is stored where', style: context.text.titleMedium),
          const SizedBox(height: AppSpacing.sm),
          const _Fact(icon: Icons.phone_android_rounded, title: 'On this phone',
              text: 'A private database per account (and one for guest mode), plus your photos and documents. Other apps cannot read it, and it is excluded from Google cloud backups.'),
          const _Fact(icon: Icons.cloud_rounded, title: 'In the cloud (signed in)',
              text: 'Your records are synced to your Supabase project. Row Level Security means only you — and household members for homes you share — can read them.'),
          const _Fact(icon: Icons.photo_library_rounded, title: 'Photos & documents',
              text: 'Uploaded to private storage buckets and shown through short-lived links. They are never public.'),
          const _Fact(icon: Icons.qr_code_2_rounded, title: 'QR labels',
              text: 'Contain only a random code — no names or details. Scanning one shows nothing unless you are allowed to see it.'),
          const _Fact(icon: Icons.block_rounded, title: 'No ads or tracking', text: 'The app has no advertising or analytics SDKs.'),
        ],
      ),
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact({required this.icon, required this.title, required this.text});
  final IconData icon;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.md),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          IconTile(icon: icon, size: 36),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: context.text.titleSmall),
              const SizedBox(height: 2),
              Text(text, style: context.text.bodySmall),
            ]),
          ),
        ]),
      );
}
