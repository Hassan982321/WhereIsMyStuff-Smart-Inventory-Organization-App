import 'package:flutter/gestures.dart';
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
import '../guest_migration_prompt.dart';
import '../widgets/auth_scaffold.dart';
import '../widgets/password_strength_meter.dart';

class SignUpPage extends ConsumerStatefulWidget {
  const SignUpPage({super.key});

  @override
  ConsumerState<SignUpPage> createState() => _SignUpPageState();
}

class _SignUpPageState extends ConsumerState<SignUpPage> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _accepted = false;
  bool _busy = false;
  String? _error;
  late final TapGestureRecognizer _termsTap = TapGestureRecognizer()..onTap = () => context.push(Routes.legal('terms'));
  late final TapGestureRecognizer _privacyTap = TapGestureRecognizer()..onTap = () => context.push(Routes.legal('privacy'));

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    _termsTap.dispose();
    _privacyTap.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final valid = _form.currentState?.validate() ?? false;
    if (!_accepted) {
      setState(() => _error = 'Please accept the Terms and Privacy Policy to continue.');
      return;
    }
    if (!valid) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    final container = ProviderScope.containerOf(context, listen: false);
    try {
      final needsConfirmation = await ref
          .read(authRepositoryProvider)
          .signUp(name: _name.text, email: _email.text, password: _password.text);
      if (!mounted) return;
      if (needsConfirmation) {
        // Replace this screen so Back returns to wherever sign-up was opened from.
        context.pushReplacement('${Routes.verifyEmail}?email=${Uri.encodeComponent(_email.text.trim())}');
      } else {
        offerGuestMigration(container).ignore();
      }
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final link = context.text.bodySmall?.copyWith(color: c.primary, fontWeight: FontWeight.w600);
    return AuthScaffold(
      title: 'Create your account',
      subtitle: 'Back up your inventory and share it with your family.',
      showBack: true,
      child: Form(
        key: _form,
        child: AutofillGroup(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppTextField(
                label: 'Name',
                controller: _name,
                hint: 'Your full name, e.g. Ayesha Khan',
                requiredField: true,
                prefixIcon: Icons.person_outline_rounded,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.name],
                validator: AuthValidators.name,
              ),
              const SizedBox(height: AppSpacing.md),
              AppTextField(
                label: 'Email',
                controller: _email,
                hint: 'you@example.com',
                requiredField: true,
                prefixIcon: Icons.mail_outline_rounded,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.email],
                validator: AuthValidators.email,
              ),
              const SizedBox(height: AppSpacing.md),
              AppTextField(
                label: 'Password',
                controller: _password,
                hint: 'Create a password',
                requiredField: true,
                isPassword: true,
                prefixIcon: Icons.lock_outline_rounded,
                helperText: 'At least 8 characters, with a letter and a number',
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.newPassword],
                validator: AuthValidators.newPassword,
                onChanged: (_) => setState(() {}),
              ),
              PasswordStrengthMeter(password: _password.text),
              const SizedBox(height: AppSpacing.md),
              AppTextField(
                label: 'Confirm password',
                controller: _confirm,
                hint: 'Re-enter your password',
                requiredField: true,
                isPassword: true,
                prefixIcon: Icons.lock_outline_rounded,
                textInputAction: TextInputAction.done,
                validator: (v) => AuthValidators.confirm(v, _password.text),
                onFieldSubmitted: (_) => _submit(),
              ),
              const SizedBox(height: AppSpacing.md),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Checkbox(value: _accepted, onChanged: (v) => setState(() => _accepted = v ?? false)),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text.rich(
                      TextSpan(style: context.text.bodySmall, children: [
                        const TextSpan(text: 'I agree to the '),
                        TextSpan(text: 'Terms', style: link, recognizer: _termsTap),
                        const TextSpan(text: ' and '),
                        TextSpan(text: 'Privacy Policy', style: link, recognizer: _privacyTap),
                        const TextSpan(text: '.'),
                      ]),
                    ),
                  ),
                ),
              ]),
              if (_error != null) ...[
                const SizedBox(height: AppSpacing.sm),
                InfoBanner(icon: Icons.error_outline_rounded, text: _error!, color: c.errorStrong, background: c.errorContainer),
              ],
              const SizedBox(height: AppSpacing.lg),
              PrimaryButton(label: 'Create account', isLoading: _busy, onPressed: _submit),
              const SizedBox(height: AppSpacing.md),
              Wrap(alignment: WrapAlignment.center, crossAxisAlignment: WrapCrossAlignment.center, children: [
                Text('Already have an account?', style: context.text.bodyMedium),
                TextButton(
                  onPressed: () => context.canPop() ? context.pushReplacement(Routes.login) : context.go(Routes.login),
                  child: const Text('Log in'),
                ),
              ]),
            ],
          ),
        ),
      ),
    );
  }
}
