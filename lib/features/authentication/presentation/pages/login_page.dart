import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/config/env.dart';
import '../../../../app/router/routes.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_dimens.dart';
import '../../../../core/auth/auth_repository.dart';
import '../../../../core/auth/session_controller.dart';
import '../../../../core/errors/failure.dart';
import '../../../../core/widgets/app_buttons.dart';
import '../../../../core/widgets/app_text_field.dart';
import '../../domain/auth_validators.dart';
import '../guest_migration_prompt.dart';
import '../widgets/auth_scaffold.dart';

class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});

  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  bool _guestBusy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (_busy || !(_form.currentState?.validate() ?? false)) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    final container = ProviderScope.containerOf(context, listen: false);
    try {
      await ref.read(authRepositoryProvider).signIn(email: _email.text, password: _password.text);
      // The router moves to Home as soon as the session arrives.
      offerGuestMigration(container).ignore();
    } catch (e) {
      if (!mounted) return;
      if (AuthRepository.isEmailNotConfirmed(e)) {
        // Account exists but the email link wasn't opened yet.
        context.push('${Routes.verifyEmail}?email=${Uri.encodeComponent(_email.text.trim())}');
        return;
      }
      setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _guest() async {
    // Already a guest (opened from Household/Profile to create an account):
    // simply go back to where the user came from.
    if (ref.read(sessionProvider).isGuest) {
      context.canPop() ? context.pop() : context.go(Routes.home);
      return;
    }
    setState(() => _guestBusy = true);
    await ref.read(sessionProvider.notifier).continueAsGuest();
    // Guests are allowed on auth screens (to create an account later), so the
    // router no longer moves them away automatically: go to the app.
    if (mounted) context.go(Routes.home);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final configured = Env.isSupabaseConfigured;
    return AuthScaffold(
      title: 'Welcome back',
      subtitle: 'Sign in to sync your belongings across devices.',
      showBack: context.canPop(),
      child: Form(
        key: _form,
        child: AutofillGroup(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!configured) ...[
                const InfoBanner(
                  icon: Icons.cloud_off_rounded,
                  text: 'Cloud sync isn’t configured in this build — continue in guest mode. '
                      'To enable accounts, add your Supabase keys to .env (see README).',
                ),
                const SizedBox(height: AppSpacing.lg),
              ],
              AppTextField(
                label: 'Email',
                controller: _email,
                hint: 'Enter your email, e.g. you@example.com',
                prefixIcon: Icons.mail_outline_rounded,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.email],
                enabled: configured,
                validator: AuthValidators.email,
              ),
              const SizedBox(height: AppSpacing.md),
              AppTextField(
                label: 'Password',
                controller: _password,
                hint: 'Enter your password',
                isPassword: true,
                prefixIcon: Icons.lock_outline_rounded,
                textInputAction: TextInputAction.done,
                autofillHints: const [AutofillHints.password],
                enabled: configured,
                validator: AuthValidators.passwordPresent,
                onFieldSubmitted: (_) => _login(),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: configured ? () => context.push(Routes.forgotPassword) : null,
                  child: const Text('Forgot password?'),
                ),
              ),
              if (_error != null) ...[
                InfoBanner(icon: Icons.error_outline_rounded, text: _error!, color: c.errorStrong, background: c.errorContainer),
                const SizedBox(height: AppSpacing.md),
              ],
              PrimaryButton(label: 'Log in', icon: Icons.login_rounded, isLoading: _busy, onPressed: configured ? _login : null),
              const SizedBox(height: AppSpacing.lg),
              Row(children: [
                const Expanded(child: Divider()),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
                  child: Text('or', style: context.text.bodySmall),
                ),
                const Expanded(child: Divider()),
              ]),
              const SizedBox(height: AppSpacing.lg),
              SecondaryButton(
                label: 'Continue without account',
                icon: Icons.person_outline_rounded,
                isLoading: _guestBusy,
                onPressed: _guest,
              ),
              const SizedBox(height: AppSpacing.xs),
              Text('Data stays on this device', textAlign: TextAlign.center, style: context.text.bodySmall),
              const SizedBox(height: AppSpacing.lg),
              Wrap(alignment: WrapAlignment.center, crossAxisAlignment: WrapCrossAlignment.center, children: [
                Text('New here?', style: context.text.bodyMedium),
                TextButton(
                  onPressed: configured
                      ? () => context.canPop() ? context.pushReplacement(Routes.signup) : context.push(Routes.signup)
                      : null,
                  child: const Text('Create account'),
                ),
              ]),
            ],
          ),
        ),
      ),
    );
  }
}
