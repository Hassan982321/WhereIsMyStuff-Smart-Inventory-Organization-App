import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router/routes.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_dimens.dart';
import '../../../../core/widgets/app_buttons.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_top_bar.dart';
import '../../domain/app_version.dart';
import '../../domain/support_contact.dart';

const _faq = <(String, String)>[
  ('How do I add an item?',
      'Tap “Add item” on Home or the + in My Items. Take a photo, give it a name and choose where it is stored. Everything else is optional.'),
  ('How do rooms and containers work?',
      'Open Locations to create homes, rooms and containers. Containers can be nested — a wardrobe can hold drawers, a drawer can hold a pouch.'),
  ('What are QR labels for?',
      'Create a QR code for a box, cupboard or room and stick it on. Scanning it later with the Scan button shows exactly what is inside. Labels contain only a random code, never your details.'),
  ('Does it work offline?',
      'Yes. Everything is saved on your phone first. When you are signed in, changes sync automatically once you are back online.'),
  ('Will my data come back on a new phone?',
      'Yes, if you use an account. Sign in with the same email on the new phone (or after reinstalling) and your homes, items, photos, documents and reminders download automatically. Profile → tap the sync card to compare what is on the phone with the cloud. Guest data stays only on the device — make a backup file or create an account.'),
  ('How do I share with my family?',
      'Create a household (Premium), invite people by email and choose which homes to share. Roles: Owner (full control), Admin (manages members), Member (adds and edits belongings) and Viewer (read-only). Nobody joins until they accept. Joining a household you were invited to is free.'),
  ('What does Premium include and cost?',
      'Premium is Rs. 100 per month and unlocks family sharing, the documents vault, moving-home mode, insights, QR label printing and CSV/PDF export. Pay with JazzCash or Easypaisa in Profile → Premium and submit the transaction ID and a screenshot.'),
  ('My payment is “Pending verification”',
      'Every payment is checked by hand, usually within 24 hours. Premium switches on automatically after approval, on all devices signed in to your account. If it was rejected, the reason is shown in Profile → Premium and you can submit again.'),
  ('How do I back up my data?',
      'Signed-in accounts are synced to the cloud. You can also create a backup file in Profile → Backup & restore.'),
  ('Is my data private?',
      'Your data is visible only to you and the household members you share homes with. There are no ads or tracking. See Privacy & security for details.'),
  ('I deleted something by mistake',
      'Deleted items stay in Profile → Recently deleted for 30 days and can be restored.'),
  ('How do I delete my account?',
      'Profile → Account settings → Delete account. Your account, homes, items, photos and documents are deleted. If you own a household, ownership passes to another member.'),
];

class HelpPage extends StatelessWidget {
  const HelpPage({super.key});

  @override
  Widget build(BuildContext context) {
    return PageScaffold(
      title: 'Help & support',
      body: ListView(
        padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
        children: [
          const SectionHeader(title: 'Frequently asked questions', padding: EdgeInsets.only(top: AppSpacing.sm, bottom: AppSpacing.sm)),
          AppCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(children: [
              for (final (q, a) in _faq)
                ExpansionTile(
                  shape: const Border(),
                  collapsedShape: const Border(),
                  title: Text(q, style: context.text.titleSmall),
                  childrenPadding: const EdgeInsets.fromLTRB(AppSpacing.md, 0, AppSpacing.md, AppSpacing.md),
                  expandedAlignment: Alignment.centerLeft,
                  children: [Text(a, style: context.text.bodyMedium?.copyWith(color: context.colors.textSecondaryStrong))],
                ),
            ]),
          ),
          const SizedBox(height: AppSpacing.lg),
          AppCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('Still need help?', style: context.text.titleMedium),
              const SizedBox(height: 4),
              Text('Write to us — we usually reply within two working days. No personal data is attached automatically.',
                  style: context.text.bodySmall),
              const SupportEmailTile(),
              const SizedBox(height: AppSpacing.xs),
              PrimaryButton(label: 'Contact support', icon: Icons.mail_rounded, onPressed: () => Support.contact(context)),
            ]),
          ),
        ],
      ),
    );
  }
}

class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return PageScaffold(
      title: 'About',
      body: ListView(
        padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
        children: [
          const SizedBox(height: AppSpacing.xl),
          Center(child: SvgPicture.asset('assets/icons/logo_color.svg', width: 88, height: 88, excludeFromSemantics: true)),
          const SizedBox(height: AppSpacing.md),
          Center(child: Text('WhereIsMyStuff', style: context.text.headlineSmall)),
          Center(child: Text('Never lose your belongings again.', style: context.text.bodyMedium?.copyWith(color: c.textSecondaryStrong))),
          const SizedBox(height: AppSpacing.xs),
          const Center(child: StatusPill(label: AppVersion.label)),
          const SizedBox(height: AppSpacing.xl),
          const SettingsGroup(children: [
            SettingsTile(icon: Icons.offline_bolt_rounded, title: 'Offline first', subtitle: 'Works without internet; syncs when online'),
            SettingsTile(icon: Icons.cloud_done_rounded, title: 'Your data follows you', subtitle: 'Sign in on any phone to restore everything'),
            SettingsTile(icon: Icons.lock_rounded, title: 'Private by design', subtitle: 'Row-level security, private storage, no ads'),
          ]),
          SettingsGroup(title: 'Support', children: [
            SettingsTile(
              icon: Icons.mail_rounded,
              title: 'Contact support',
              subtitle: Support.email,
              accent: c.info,
              onTap: () => Support.contact(context),
            ),
            SettingsTile(icon: Icons.help_rounded, title: 'Help & FAQ', accent: c.info, onTap: () => context.push(Routes.help)),
            SettingsTile(
              icon: Icons.privacy_tip_rounded,
              title: 'Privacy policy',
              accent: c.info,
              onTap: () => context.push(Routes.legal('privacy')),
            ),
            SettingsTile(icon: Icons.gavel_rounded, title: 'Terms & conditions', accent: c.info, onTap: () => context.push(Routes.legal('terms'))),
          ]),
          const SizedBox(height: AppSpacing.lg),
          Center(child: Text('Made with Flutter & Supabase', style: context.text.labelSmall)),
        ],
      ),
    );
  }
}
