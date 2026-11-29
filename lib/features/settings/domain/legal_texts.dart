import 'app_version.dart';

/// A legal document as titled sections. TEMPLATE — have it reviewed by a
/// qualified person before publishing the app.
class LegalDoc {
  const LegalDoc(this.title, this.updated, this.sections);
  final String title;
  final String updated;
  final List<(String, String)> sections;
}

const privacyPolicy = LegalDoc('Privacy Policy', '8 November 2026', [
  ('Summary',
      'WhereIsMyStuff helps you remember where your belongings are. Your inventory is personal information and we treat it that way: we collect only what the app needs to work, we never sell it, and the app contains no advertising or analytics trackers.'),
  ('What we store',
      '• Account: your email address, display name, optional profile photo and an encrypted password managed by our authentication provider.\n'
          '• Inventory: items, photos, storage locations, categories, tags, notes, reminders, loans, shopping list entries, maintenance records, documents you choose to add, and the history of changes.\n'
          '• Household: the households you create or join, member roles and invitations (including invitee email addresses).\n'
          '• Premium payments: payment method (JazzCash or Easypaisa), amount, transaction ID, the payment screenshot you upload, review status and subscription dates.\n'
          '• Device: a local copy of your data on your phone, and app preferences such as theme and language.'),
  ('Payments',
      'Payment screenshots are kept in private storage that only you and our payment administrators can open, and are used only to verify your payment. '
          'When you delete your account, your screenshots are deleted; a minimal record of the payment (amount, method, transaction ID, status, dates) is kept without your name or email for bookkeeping.'),
  ('Guest mode',
      'If you use the app without an account, everything stays on your device. Nothing is sent to our servers.'),
  ('How we use it',
      'Only to provide the app’s features: syncing your data between your devices, sharing selected homes with members of your household, sending the emails needed for your account (confirmation and password reset), and showing reminders. Reminders are scheduled on your device.'),
  ('Who can see your data',
      'Only you. Homes you explicitly share with a household are visible to its members, who can see and edit belongings in those homes. Access is enforced in the database (row level security), not only in the app. QR labels contain only a random code and reveal nothing to people who are not allowed to see the item.'),
  ('Service providers',
      'Data of signed-in users is stored with Supabase (database, authentication, file storage), acting as our processor. If a custom email provider is configured, it is used only to deliver account emails. We do not use advertising networks or analytics SDKs.'),
  ('Security',
      'Data is encrypted in transit (HTTPS). Photos and documents are kept in private storage and shown through short-lived links. Sessions are stored in your phone’s secure keystore. You can enable an app lock and a document-vault lock.'),
  ('Retention and deletion',
      'Deleted items stay in “Recently deleted” for 30 days so you can recover mistakes, then are removed. You can delete your account at any time in Account settings: this removes your account, the homes and items you own, your photos and documents. Shared homes owned by others are not affected.'),
  ('Your rights',
      'You can access and export your data at any time (CSV, PDF and backup files), correct it in the app, and delete it. For other requests — or to complain — contact us at ${AppVersion.supportEmail}.'),
  ('Children', 'The app is not directed at children under 13 and we do not knowingly collect their data.'),
  ('Changes', 'If we change this policy we will update the date above and, for significant changes, tell you in the app.'),
]);

const termsOfService = LegalDoc('Terms & Conditions', '8 November 2026', [
  ('Agreement', 'By using WhereIsMyStuff you agree to these terms. If you do not agree, please do not use the app.'),
  ('The service',
      'WhereIsMyStuff is a personal and household inventory tool. It records where you say your belongings are; it does not physically track, locate or detect items.'),
  ('Your account',
      'You are responsible for keeping your login details secure and for activity under your account. Provide a valid email address so you can recover your account.'),
  ('Your content',
      'You keep ownership of everything you add. You give us permission to store and process it only to provide the service to you and to the household members you share with. Do not upload content you have no right to store, or illegal content.'),
  ('Households',
      'Household owners and admins can invite and remove members and decide which homes are shared. Members of a household can view and edit belongings in shared homes. Only share with people you trust.'),
  ('Acceptable use',
      'Do not attempt to access other users’ data, disrupt the service, reverse-engineer security controls, or use the app for unlawful purposes.'),
  ('Premium subscription',
      'Premium costs Rs. 100 for 30 days and is paid manually via JazzCash or Easypaisa. Premium starts only after we verify the payment; each transaction ID can be used once. '
          'Premium ends automatically when the 30 days are over unless you pay again; paying early adds 30 days to the current period. Your data is never deleted when Premium ends — '
          'free features keep working and existing documents stay available. For payment problems contact ${AppVersion.supportEmail}.'),
  ('Free plan and availability',
      'The core app is free. We work to keep it available but do not guarantee uninterrupted service. Because the app is offline-first, your local data remains available even when the cloud is unreachable. Keep backups of important information.'),
  ('No warranty',
      'The app is provided “as is”. To the extent permitted by law, we are not liable for lost items, indirect damages or data loss. Nothing in these terms limits rights you have under consumer law.'),
  ('Termination', 'You may stop using the app and delete your account at any time. We may suspend accounts that seriously breach these terms.'),
  ('Contact', 'Questions about these terms: ${AppVersion.supportEmail}.'),
]);
