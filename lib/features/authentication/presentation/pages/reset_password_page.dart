import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_dimens.dart';
import '../../../../core/auth/session_controller.dart';
import '../../../../core/errors/failure.dart';
import '../../../../core/widgets/app_buttons.dart';
import '../../../../core/widgets/app_feedback.dart';
import '../../../../core/widgets/app_text_field.dart';
import '../../domain/auth_validators.dart';
import '../widgets/auth_scaffold.dart';
import '../widgets/password_strength_meter.dart';

/// Reached from the password-reset email link (recovery session). After the
/// password is updated the router redirect sends the user home.
class ResetPasswordPage extends ConsumerStatefulWidget {
  const ResetPasswordPage({super.key});

  @override
  ConsumerState<ResetPasswordPage> createState() => _ResetPasswordPageState();
}

class _ResetPasswordPageState extends ConsumerState<ResetPasswordPage> {
  final _form = GlobalKey<FormState>();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy || !(_form.currentState?.validate() ?? false)) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(authRepositoryProvider).updatePassword(_password.text);
      if (!mounted) return;
      AppFeedback.success(context, 'Password updated — you’re signed in');
      ref.read(sessionProvider.notifier).passwordUpdated();
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AuthScaffold(
      title: 'Choose a new password',
      subtitle: 'Make it something you haven’t used before.',
      child: Form(
        key: _form,
        child: AutofillGroup(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppTextField(
                label: 'New password',
                hint: 'At least 8 characters',
                controller: _password,
                isPassword: true,
                prefixIcon: Icons.lock_outline_rounded,
                autofillHints: const [AutofillHints.newPassword],
                textInputAction: TextInputAction.next,
                validator: AuthValidators.newPassword,
                onChanged: (_) => setState(() {}),
              ),
              PasswordStrengthMeter(password: _password.text),
              const SizedBox(height: AppSpacing.md),
              AppTextField(
                label: 'Confirm new password',
                hint: 'Re-enter the new password',
                controller: _confirm,
                isPassword: true,
                prefixIcon: Icons.lock_outline_rounded,
                textInputAction: TextInputAction.done,
                validator: (v) => AuthValidators.confirm(v, _password.text),
                onFieldSubmitted: (_) => _save(),
              ),
              if (_error != null) ...[
                const SizedBox(height: AppSpacing.md),
                InfoBanner(icon: Icons.error_outline_rounded, text: _error!, color: c.errorStrong, background: c.errorContainer),
              ],
              const SizedBox(height: AppSpacing.lg),
              PrimaryButton(label: 'Update password', isLoading: _busy, onPressed: _save),
            ],
          ),
        ),
      ),
    );
  }
}
