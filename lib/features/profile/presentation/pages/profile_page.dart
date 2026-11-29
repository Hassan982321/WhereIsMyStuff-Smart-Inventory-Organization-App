import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router/app_shell.dart';
import '../../../../app/router/routes.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_dimens.dart';
import '../../../../core/auth/session_controller.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_feedback.dart';
import '../../../settings/domain/app_version.dart';
import '../../../../core/utils/formatters.dart';
import '../../../settings/domain/support_contact.dart';
import '../../../subscription/data/subscription_repository.dart';
import '../../../subscription/domain/subscription_models.dart';
import '../../../subscription/presentation/premium_gate.dart';
import '../widgets/profile_cards.dart';

/// Profile & settings hub (shell tab).
class ProfilePage extends ConsumerWidget {
  const ProfilePage({super.key});

  Future<void> _logout(BuildContext context, WidgetRef ref) async {
    final ok = await ConfirmationDialog.show(
      context,
      title: 'Log out?',
      message:
          'Your synced data stays safe in the cloud. Changes not yet synced remain on this device until you log in again.',
      confirmLabel: 'Log out',
      icon: Icons.logout_rounded,
    );
    if (ok) await ref.read(sessionProvider.notifier).signOut();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final session = ref.watch(sessionProvider);
    final h = AppSpacing.screen(context);
    void go(String r) => context.push(r);

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: () async {
            refreshAdminStatus(ref);
            await ref.read(subscriptionProvider.notifier).refresh();
            await ref.read(isAppAdminProvider.future).catchError((_) => false);
          },
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(h, AppSpacing.md, h, AppShell.bottomClearance(context)),
            children: [
              Semantics(header: true, child: Text('Profile', style: context.text.headlineSmall)),
              const SizedBox(height: AppSpacing.md),
              const ProfileHeaderCard(),
              const SizedBox(height: AppSpacing.md),
              const SyncStatusCard(),
              SettingsGroup(
                title: 'Premium',
                children: [
                  SettingsTile(
                    icon: Icons.workspace_premium_rounded,
                    title: 'WhereIsMyStuff Premium',
                    subtitle: premiumSubtitle(ref.watch(subscriptionProvider).value, signedIn: session.isSignedIn),
                    accent: const Color(0xFFC99A06),
                    trailing: ref.watch(isPremiumProvider) ? const PremiumChip(label: 'ACTIVE') : null,
                    onTap: () => go(Routes.premium),
                  ),
                  if (ref.watch(isAppAdminProvider).value ?? false)
                    SettingsTile(
                      icon: Icons.admin_panel_settings_rounded,
                      title: 'Payment verification',
                      subtitle: 'Admin: approve or reject payments',
                      accent: c.info,
                      onTap: () => go(Routes.adminPayments),
                    ),
                ],
              ),
              SettingsGroup(
                title: 'Household',
                children: [
                  SettingsTile(
                    icon: Icons.groups_rounded,
                    title: 'Household',
                    subtitle: 'Share homes with family',
                    onTap: () => go(Routes.household),
                  ),
                  SettingsTile(
                    icon: Icons.timeline_rounded,
                    title: 'Family activity',
                    subtitle: 'Who added, edited or moved things',
                    accent: c.info,
                    onTap: () => go(Routes.activity),
                  ),
                ],
              ),
              SettingsGroup(
                title: 'Organize',
                children: [
                  SettingsTile(icon: Icons.category_rounded, title: 'Categories', onTap: () => go(Routes.categories)),
                  SettingsTile(icon: Icons.sell_rounded, title: 'Tags', onTap: () => go(Routes.tags)),
                  SettingsTile(
                    icon: Icons.archive_rounded,
                    title: 'Archive',
                    accent: c.textSecondaryStrong,
                    onTap: () => go(Routes.archive),
                  ),
                  SettingsTile(
                    icon: Icons.delete_sweep_rounded,
                    title: 'Recently deleted',
                    subtitle: 'Recover items for 30 days',
                    accent: c.textSecondaryStrong,
                    onTap: () => go(Routes.trash),
                  ),
                ],
              ),
              SettingsGroup(
                title: 'Data',
                children: [
                  SettingsTile(
                    icon: Icons.ios_share_rounded,
                    title: 'Export',
                    subtitle: 'CSV, PDF report, QR labels',
                    trailing: const PremiumLock(),
                    onTap: () => go(Routes.exportData),
                  ),
                  SettingsTile(icon: Icons.backup_rounded, title: 'Backup & restore', onTap: () => go(Routes.backup)),
                  SettingsTile(
                    icon: Icons.upload_file_rounded,
                    title: 'Import items',
                    onTap: () => go(Routes.importData),
                  ),
                ],
              ),
              SettingsGroup(
                title: 'Preferences',
                children: [
                  SettingsTile(
                    icon: Icons.palette_rounded,
                    title: 'Appearance',
                    subtitle: 'Theme and language',
                    onTap: () => go(Routes.appearance),
                  ),
                  SettingsTile(
                    icon: Icons.notifications_rounded,
                    title: 'Notifications',
                    onTap: () => go(Routes.notificationSettings),
                  ),
                  SettingsTile(
                    icon: Icons.shield_rounded,
                    title: 'Privacy & security',
                    subtitle: 'App lock, vault, hidden values',
                    onTap: () => go(Routes.privacy),
                  ),
                ],
              ),
              SettingsGroup(
                title: 'Support',
                children: [
                  SettingsTile(
                    icon: Icons.help_rounded,
                    title: 'Help & support',
                    subtitle: 'FAQ and contact',
                    accent: c.info,
                    onTap: () => go(Routes.help),
                  ),
                  SettingsTile(
                    icon: Icons.mail_rounded,
                    title: 'Contact support',
                    subtitle: Support.email,
                    accent: c.info,
                    onTap: () => Support.contact(context),
                  ),
                  SettingsTile(icon: Icons.info_rounded, title: 'About', accent: c.info, onTap: () => go(Routes.about)),
                  SettingsTile(
                    icon: Icons.privacy_tip_rounded,
                    title: 'Privacy policy',
                    accent: c.info,
                    onTap: () => go(Routes.legal('privacy')),
                  ),
                  SettingsTile(
                    icon: Icons.gavel_rounded,
                    title: 'Terms & conditions',
                    accent: c.info,
                    onTap: () => go(Routes.legal('terms')),
                  ),
                ],
              ),
              SettingsGroup(
                title: 'Account',
                children: [
                  SettingsTile(
                    icon: Icons.manage_accounts_rounded,
                    title: 'Account settings',
                    onTap: () => go(Routes.account),
                  ),
                  if (session.isGuest)
                    SettingsTile(
                      icon: Icons.login_rounded,
                      title: 'Sign in or create account',
                      subtitle: 'Your guest data stays on this device',
                      onTap: () => context.push(Routes.login),
                    )
                  else
                    SettingsTile(
                      icon: Icons.logout_rounded,
                      title: 'Log out',
                      destructive: true,
                      onTap: () => _logout(context, ref),
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.lg),
              Center(child: Text('WhereIsMyStuff ${AppVersion.label}', style: context.text.labelSmall)),
            ],
          ),
        ),
      ),
    );
  }
}

String premiumSubtitle(SubscriptionStatus? s, {required bool signedIn}) {
  if (!signedIn) return 'Rs. $premiumPriceRs/month · needs an account';
  if (s == null) return 'Checking…';
  if (s.isPremium) return 'Active until ${Fmt.date(s.expiresAt)}';
  if (s.hasPendingPayment) return 'Payment pending verification';
  if (s.isExpired) return 'Expired ${Fmt.date(s.expiresAt)} · renew for Rs. $premiumPriceRs';
  return 'Free plan · upgrade for Rs. $premiumPriceRs/month';
}
