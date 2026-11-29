import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_dimens.dart';
import '../../../../core/errors/failure.dart';
import '../../../../core/widgets/app_buttons.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_feedback.dart';
import '../../../../core/widgets/app_text_field.dart';
import '../../../../core/widgets/app_top_bar.dart';
import '../../../authentication/presentation/widgets/auth_scaffold.dart' show InfoBanner;
import '../../data/subscription_repository.dart';
import '../../domain/subscription_models.dart';
import '../widgets/payment_method_widgets.dart';

/// Step-by-step: choose method → send Rs. 100 to the shown account → enter the
/// transaction ID → attach the screenshot. Saved as "Pending verification";
/// Premium starts only after an admin approves it on the server.
class PaymentPage extends ConsumerStatefulWidget {
  const PaymentPage({super.key});

  @override
  ConsumerState<PaymentPage> createState() => _PaymentPageState();
}

class _PaymentPageState extends ConsumerState<PaymentPage> {
  final _form = GlobalKey<FormState>();
  final _ref = TextEditingController();
  PaymentMethod? _method;
  File? _shot;
  int? _shotBytes;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _ref.dispose();
    super.dispose();
  }

  Future<void> _pick(ImageSource source) async {
    try {
      final x = await ImagePicker().pickImage(source: source, maxWidth: 2400, imageQuality: 90);
      if (x == null) return;
      final f = File(x.path);
      final bytes = await f.length();
      setState(() {
        _shot = f;
        _shotBytes = bytes;
        _error = null;
      });
    } catch (_) {
      if (mounted) {
        AppFeedback.error(context, 'Couldn’t open your photos. Allow photo access in Settings and try again.');
      }
    }
  }

  Future<void> _submit() async {
    setState(() => _error = null);
    if (_method == null) return setState(() => _error = 'Choose JazzCash or Easypaisa.');
    if (!(_form.currentState?.validate() ?? false)) return;
    if (_shot == null) return setState(() => _error = 'Attach a screenshot of the payment confirmation.');
    FocusScope.of(context).unfocus();
    setState(() => _busy = true);
    try {
      await ref.read(subscriptionRepositoryProvider).submit(method: _method!, reference: _ref.text, screenshot: _shot!);
      await ref.read(subscriptionProvider.notifier).refresh();
      ref.invalidate(myPaymentRequestsProvider);
      if (!mounted) return;
      Navigator.of(context).pop();
      AppFeedback.success(context, 'Payment submitted — status: Pending verification');
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final m = _method;
    return PageScaffold(
      title: 'Pay for Premium',
      body: Form(
        key: _form,
        child: ListView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: EdgeInsets.only(bottom: AppSpacing.xxl + MediaQuery.viewPaddingOf(context).bottom),
          children: [
            const _OrderSummary(),
            const SizedBox(height: AppSpacing.lg),
            const _Step(n: 1, title: 'Choose how you’ll pay'),
            PaymentMethodSelector(value: m, onChanged: (v) => setState(() => _method = v)),
            const SizedBox(height: AppSpacing.lg),
            _Step(n: 2, title: 'Send Rs. $premiumPriceRs', enabled: m != null),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: m == null
                  ? Text(
                      'Select JazzCash or Easypaisa above to see the account to send to.',
                      key: const ValueKey('none'),
                      style: context.text.bodyMedium?.copyWith(color: c.textSecondaryStrong),
                    )
                  : PaymentAccountCard(key: ValueKey(m), method: m, selected: true, showSteps: true),
            ),
            const SizedBox(height: AppSpacing.lg),
            const _Step(n: 3, title: 'Enter the transaction ID'),
            AppTextField(
              label: 'Transaction ID (TID)',
              controller: _ref,
              hint: 'e.g. 012345678901',
              helperText: 'Shown in the confirmation SMS and on the in-app receipt.',
              requiredField: true,
              prefixIcon: Icons.tag_rounded,
              textCapitalization: TextCapitalization.characters,
              textInputAction: TextInputAction.done,
              validator: (v) {
                final s = (v ?? '').replaceAll(RegExp(r'\s'), '');
                if (s.isEmpty) return 'Enter the transaction ID from your receipt or SMS.';
                if (!RegExp(r'^[A-Za-z0-9-]{4,40}$').hasMatch(s)) {
                  return 'Use letters and numbers only, as shown on the receipt.';
                }
                return null;
              },
            ),
            const SizedBox(height: AppSpacing.lg),
            const _Step(n: 4, title: 'Attach the payment screenshot'),
            _ScreenshotPicker(
              file: _shot,
              bytes: _shotBytes,
              busy: _busy,
              onGallery: () => _pick(ImageSource.gallery),
              onRemove: () => setState(() {
                _shot = null;
                _shotBytes = null;
              }),
            ),
            const SizedBox(height: AppSpacing.md),
            Container(
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(color: c.infoContainer, borderRadius: AppRadius.mdAll),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(Icons.verified_user_rounded, color: c.info, size: 20),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    'Every payment is checked by hand against our JazzCash / Easypaisa records. Premium starts only '
                    'after approval, usually within 24 hours. Each transaction ID can be used once.',
                    style: context.text.bodySmall?.copyWith(color: c.textPrimary),
                  ),
                ),
              ]),
            ),
            if (_error != null) ...[
              const SizedBox(height: AppSpacing.md),
              InfoBanner(icon: Icons.error_outline_rounded, text: _error!, color: c.errorStrong, background: c.errorContainer),
            ],
            const SizedBox(height: AppSpacing.lg),
            PrimaryButton(label: 'Submit for verification', icon: Icons.send_rounded, isLoading: _busy, onPressed: _submit),
            const SizedBox(height: AppSpacing.lg),
            const PaymentBrandNotice(),
          ],
        ),
      ),
    );
  }
}

class _OrderSummary extends StatelessWidget {
  const _OrderSummary();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AppCard(
      color: c.primary,
      borderColor: Colors.transparent,
      child: Row(children: [
        const Icon(Icons.workspace_premium_rounded, color: Color(0xFFFFD54F), size: 32),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('WhereIsMyStuff Premium', style: context.text.titleMedium?.copyWith(color: c.onPrimary)),
            Text('30 days · all Premium features',
                style: context.text.bodySmall?.copyWith(color: c.onPrimary.withValues(alpha: 0.85))),
          ]),
        ),
        Text('Rs. $premiumPriceRs',
            style: context.text.headlineSmall?.copyWith(color: c.onPrimary, fontWeight: FontWeight.w800)),
      ]),
    );
  }
}

class _ScreenshotPicker extends StatelessWidget {
  const _ScreenshotPicker({
    required this.file,
    required this.bytes,
    required this.busy,
    required this.onGallery,
    required this.onRemove,
  });
  final File? file;
  final int? bytes;
  final bool busy;
  final VoidCallback onGallery;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    if (file == null) {
      return Semantics(
        button: true,
        label: 'Choose payment screenshot from gallery',
        child: InkWell(
          onTap: busy ? null : onGallery,
          borderRadius: AppRadius.lgAll,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl, horizontal: AppSpacing.md),
            decoration: BoxDecoration(
              borderRadius: AppRadius.lgAll,
              color: c.surfaceMuted,
              border: Border.all(color: c.primary.withValues(alpha: 0.45), width: 1.5),
            ),
            child: Column(children: [
              Icon(Icons.add_photo_alternate_rounded, size: 40, color: c.primary),
              const SizedBox(height: AppSpacing.sm),
              Text('Choose screenshot', style: context.text.titleSmall),
              const SizedBox(height: 2),
              Text(
                'The confirmation screen showing Rs. $premiumPriceRs, the account and the transaction ID.',
                textAlign: TextAlign.center,
                style: context.text.bodySmall?.copyWith(color: c.textSecondaryStrong),
              ),
            ]),
          ),
        ),
      );
    }
    final kb = ((bytes ?? 0) / 1024).round();
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ClipRRect(
          borderRadius: AppRadius.mdAll,
          child: ColoredBox(
            color: c.surfaceMuted,
            child: Image.file(file!, height: 260, fit: BoxFit.contain, semanticLabel: 'Selected payment screenshot'),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Row(children: [
          Icon(Icons.check_circle_rounded, color: c.success, size: 18),
          const SizedBox(width: 6),
          Expanded(child: Text('Screenshot attached · $kb KB', style: context.text.bodySmall)),
          TextButton(onPressed: busy ? null : onGallery, child: const Text('Change')),
          IconButton(
            tooltip: 'Remove screenshot',
            onPressed: busy ? null : onRemove,
            icon: const Icon(Icons.delete_outline_rounded),
          ),
        ]),
      ]),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({required this.n, required this.title, this.enabled = true});
  final int n;
  final String title;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Row(children: [
        CircleAvatar(
          radius: 13,
          backgroundColor: enabled ? c.primary : c.border,
          child: Text('$n', style: context.text.labelMedium?.copyWith(color: c.onPrimary)),
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(child: Text(title, style: context.text.titleMedium)),
      ]),
    );
  }
}
