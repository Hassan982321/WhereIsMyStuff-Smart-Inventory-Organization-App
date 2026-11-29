import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../app/router/routes.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_dimens.dart';
import '../../../../core/auth/session_controller.dart';
import '../../../../core/widgets/app_buttons.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_feedback.dart';
import '../widgets/auth_scaffold.dart';

class VerifyEmailPage extends ConsumerStatefulWidget {
  const VerifyEmailPage({super.key, required this.email});
  final String email;

  @override
  ConsumerState<VerifyEmailPage> createState() => _VerifyEmailPageState();
}

class _VerifyEmailPageState extends ConsumerState<VerifyEmailPage> {
  static const _cooldown = 60;
  int _left = _cooldown;
  Timer? _timer;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _startTimer();
  }

  void _startTimer() {
    _timer?.cancel();
    setState(() => _left = _cooldown);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => _left--);
      if (_left <= 0) t.cancel();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _resend() async {
    if (widget.email.isEmpty) return;
    setState(() => _sending = true);
    final ok = await runGuarded(context, () => ref.read(authRepositoryProvider).resendConfirmation(widget.email),
        success: 'Confirmation email sent again');
    if (mounted) setState(() => _sending = false);
    if (ok) _startTimer();
  }

  Future<void> _openMail() async {
    final ok = await launchUrl(Uri(scheme: 'mailto'), mode: LaunchMode.externalApplication);
    if (!ok && mounted) AppFeedback.info(context, 'Open your email app to find the confirmation link.');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AuthScaffold(
      title: 'Check your inbox',
      subtitle: 'One last step to activate your account.',
      showBack: context.canPop(),
      illustration: 'assets/illustrations/onboarding_find.svg',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppCard(
            child: Row(children: [
              const IconTile(icon: Icons.mark_email_unread_rounded),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('We sent a confirmation link to', style: context.text.bodySmall),
                  const SizedBox(height: 2),
                  Text(widget.email.isEmpty ? 'your email address' : widget.email, style: context.text.titleSmall),
                ]),
              ),
            ]),
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            'Open the email on this phone and tap “Confirm”. WhereIsMyStuff opens and signs you in automatically. '
            'Opened it on another device? Confirm there, then log in here. Can’t find it? Check your spam folder.',
            style: context.text.bodyMedium?.copyWith(color: c.textSecondaryStrong),
          ),
          const SizedBox(height: AppSpacing.lg),
          PrimaryButton(label: 'Open email app', icon: Icons.mail_rounded, onPressed: _openMail),
          const SizedBox(height: AppSpacing.sm),
          SecondaryButton(
            label: _left > 0 ? 'Resend email in ${_left}s' : 'Resend email',
            isLoading: _sending,
            onPressed: _left > 0 || widget.email.isEmpty ? null : _resend,
          ),
          const SizedBox(height: AppSpacing.md),
          TextButton(
            onPressed: () => context.canPop() ? context.pushReplacement(Routes.login) : context.go(Routes.login),
            child: const Text('Already confirmed? Log in'),
          ),
        ],
      ),
    );
  }
}
