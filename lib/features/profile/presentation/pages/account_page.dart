import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_dimens.dart';
import '../../../../core/auth/session_controller.dart';
import '../../../../core/services/image_service.dart';
import '../../../../core/widgets/app_buttons.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_feedback.dart';
import '../../../../core/widgets/app_top_bar.dart';
import '../../../authentication/domain/auth_validators.dart';
import '../../data/profile_repository.dart';
import '../widgets/delete_account_sheet.dart';
import '../widgets/user_avatar.dart';

class AccountPage extends ConsumerWidget {
  const AccountPage({super.key});

  Future<void> _editName(BuildContext context, WidgetRef ref, String current) async {
    final name = await promptText(context, title: 'Display name', initial: current, label: 'Your name');
    if (name == null || !context.mounted) return;
    final ok = await runGuarded(context, () => ref.read(profileRepositoryProvider).updateDisplayName(name), success: 'Name updated');
    if (ok) ref.read(sessionProvider.notifier).displayNameChanged(name.trim());
  }

  Future<void> _changeAvatar(BuildContext context, WidgetRef ref, bool hasPhoto) async {
    final choice = await showAppSheet<String>(
      context,
      title: 'Profile photo',
      builder: (ctx) => Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(leading: const Icon(Icons.photo_camera_rounded), title: const Text('Take photo'), onTap: () => Navigator.pop(ctx, 'camera')),
        ListTile(leading: const Icon(Icons.photo_library_rounded), title: const Text('Choose from gallery'), onTap: () => Navigator.pop(ctx, 'gallery')),
        if (hasPhoto)
          ListTile(
            leading: Icon(Icons.delete_outline_rounded, color: context.colors.errorStrong),
            title: Text('Remove photo', style: TextStyle(color: context.colors.errorStrong)),
            onTap: () => Navigator.pop(ctx, 'remove'),
          ),
      ]),
    );
    if (choice == null || !context.mounted) return;
    if (choice == 'remove') {
      await runGuarded(context, () => ref.read(profileRepositoryProvider).removeAvatar(), success: 'Photo removed');
      return;
    }
    await runGuarded(context, () async {
      final img = await ref.read(imageServiceProvider).pick(choice == 'camera' ? ImageSource.camera : ImageSource.gallery, folder: 'avatars');
      if (img == null) return;
      await ref.read(profileRepositoryProvider).setAvatar(img.path);
    }, success: 'Photo updated');
  }

  Future<void> _changePassword(BuildContext context, WidgetRef ref) async {
    final changed = await showAppSheet<bool>(context, title: 'Change password', builder: (_) => const _ChangePasswordForm());
    if (changed == true && context.mounted) AppFeedback.success(context, 'Password changed');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final session = ref.watch(sessionProvider);
    final profile = ref.watch(myProfileProvider).value;
    final name = profile?.displayName.isNotEmpty ?? false ? profile!.displayName : session.actorName;

    return PageScaffold(
      title: 'Account',
      body: ListView(
        padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
        children: [
          const SizedBox(height: AppSpacing.sm),
          Center(
            child: Stack(children: [
              const UserAvatar(radius: 48),
              if (session.isSignedIn)
                Positioned(
                  right: 0,
                  bottom: 0,
                  child: CircleIconButton(
                    icon: Icons.photo_camera_rounded,
                    tooltip: 'Change profile photo',
                    size: 36,
                    background: c.primary,
                    foreground: c.onPrimary,
                    onPressed: () => _changeAvatar(context, ref, profile?.avatarPath != null),
                  ),
                ),
            ]),
          ),
          const SizedBox(height: AppSpacing.md),
          Center(child: Text(session.isGuest ? 'Guest' : name, style: context.text.titleLarge)),
          if (session.email != null) Center(child: Text(session.email!, style: context.text.bodySmall)),
          SettingsGroup(title: 'Profile', children: [
            if (session.isSignedIn)
              SettingsTile(icon: Icons.badge_rounded, title: 'Display name', subtitle: name, onTap: () => _editName(context, ref, name))
            else
              const SettingsTile(
                icon: Icons.badge_rounded,
                title: 'Guest mode',
                subtitle: 'Create an account to set a name, photo and sync across devices.',
              ),
            if (session.isSignedIn)
              SettingsTile(icon: Icons.mail_rounded, title: 'Email', subtitle: session.email ?? '—'),
          ]),
          if (session.isSignedIn)
            SettingsGroup(title: 'Security', children: [
              SettingsTile(icon: Icons.password_rounded, title: 'Change password', onTap: () => _changePassword(context, ref)),
            ]),
          SettingsGroup(title: 'Danger zone', children: [
            SettingsTile(
              icon: Icons.delete_forever_rounded,
              title: session.isGuest ? 'Erase all data on this device' : 'Delete account',
              subtitle: session.isGuest ? 'Removes every item, location and photo' : 'Permanently removes your account and cloud data',
              destructive: true,
              onTap: () => showAppSheet<void>(context, builder: (_) => const DeleteAccountSheet()),
            ),
          ]),
          if (session.isSignedIn) ...[
            const SizedBox(height: AppSpacing.lg),
            SecondaryButton(
              label: 'Log out',
              icon: Icons.logout_rounded,
              onPressed: () async {
                final ok = await ConfirmationDialog.show(context,
                    title: 'Log out?', message: 'You can log back in any time.', confirmLabel: 'Log out', icon: Icons.logout_rounded);
                if (ok) await ref.read(sessionProvider.notifier).signOut();
              },
            ),
          ],
        ],
      ),
    );
  }
}

class _ChangePasswordForm extends ConsumerStatefulWidget {
  const _ChangePasswordForm();

  @override
  ConsumerState<_ChangePasswordForm> createState() => _ChangePasswordFormState();
}

class _ChangePasswordFormState extends ConsumerState<_ChangePasswordForm> {
  final _form = GlobalKey<FormState>();
  final _pw = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _pw.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy || !(_form.currentState?.validate() ?? false)) return;
    setState(() => _busy = true);
    final ok = await runGuarded(context, () => ref.read(authRepositoryProvider).updatePassword(_pw.text));
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    return Form(
      key: _form,
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        TextFormField(
          controller: _pw,
          obscureText: true,
          autofillHints: const [AutofillHints.newPassword],
          decoration: const InputDecoration(hintText: 'New password'),
          validator: AuthValidators.newPassword,
        ),
        const SizedBox(height: AppSpacing.sm),
        TextFormField(
          controller: _confirm,
          obscureText: true,
          decoration: const InputDecoration(hintText: 'Confirm new password'),
          validator: (v) => AuthValidators.confirm(v, _pw.text),
        ),
        const SizedBox(height: AppSpacing.lg),
        PrimaryButton(label: 'Update password', isLoading: _busy, onPressed: _save),
      ]),
    );
  }
}
