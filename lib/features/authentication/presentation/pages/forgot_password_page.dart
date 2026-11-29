import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router/routes.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_dimens.dart';
import '../../../../core/auth/session_controller.dart';
import '../../../../core/errors/failure.dart';
import '../../../../core/widgets/app_buttons.dart';
import '../../../../core/widgets/app_text_field.dart';
import '../../domain/auth_validators.dart';
import '../widgets/auth_scaffold.dart';

class ForgotPasswordPage extends ConsumerStatefulWidget {
  const ForgotPasswordPage({super.key});

  @override
  ConsumerState<ForgotPasswordPage> createState() => _ForgotPasswordPageState();
}

class _ForgotPasswordPageState extends ConsumerState<ForgotPasswordPage> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  bool _busy = false;
  bool _sent = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_busy || !(_form.currentState?.validate() ?? false)) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(authRepositoryProvider).sendPasswordReset(_email.text);
      if (mounted) setState(() => _sent = true);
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
      title: 'Reset your password',
      subtitle: 'We’ll email you a secure link to choose a new one.',
      showBack: true,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 250),
        child: _sent
            ? Column(
                key: const ValueKey('sent'),
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  InfoBanner(
                    icon: Icons.check_circle_rounded,
                    color: c.success,
                    background: c.successContainer,
                    text: 'If an account exists for ${_email.text.trim()}, a reset link is on its way. '
                        'Open it on this phone to set a new password.',
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  PrimaryButton(label: 'Back to login', onPressed: () => context.go(Routes.login)),
                  const SizedBox(height: AppSpacing.sm),
                  TextButton(onPressed: () => setState(() => _sent = false), child: const Text('Use a different email')),
                ],
              )
            : Form(
                key: _form,
                child: Column(
                  key: const ValueKey('form'),
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AppTextField(
                      label: 'Email',
                      hint: 'The email you signed up with',
                      controller: _email,
                      prefixIcon: Icons.mail_outline_rounded,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.send,
                      autofillHints: const [AutofillHints.email],
                      validator: AuthValidators.email,
                      onFieldSubmitted: (_) => _send(),
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: AppSpacing.md),
                      InfoBanner(icon: Icons.error_outline_rounded, text: _error!, color: c.errorStrong, background: c.errorContainer),
                    ],
                    const SizedBox(height: AppSpacing.lg),
                    PrimaryButton(label: 'Send reset link', icon: Icons.send_rounded, isLoading: _busy, onPressed: _send),
                  ],
                ),
              ),
      ),
    );
  }
}
