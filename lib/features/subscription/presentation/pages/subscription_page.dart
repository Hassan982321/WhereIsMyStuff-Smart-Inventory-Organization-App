import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router/routes.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_dimens.dart';
import '../../../../core/auth/session_controller.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/app_buttons.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_top_bar.dart';
import '../../../../core/widgets/state_widgets.dart';
import '../../../settings/domain/support_contact.dart';
import '../../data/subscription_repository.dart';
import '../../domain/subscription_models.dart';
import '../widgets/payment_method_widgets.dart';
import '../premium_gate.dart';

/// Premium: status, free vs premium, price, how to pay and payment history.
class SubscriptionPage extends ConsumerWidget {
  const SubscriptionPage({super.key, this.feature});

  /// The locked feature that brought the user here (highlighted at the top).
  final PremiumFeature? feature;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);
    final sub = ref.watch(subscriptionProvider);
    return PageScaffold(
      title: 'Premium',
      body: RefreshIndicator(
        onRefresh: () async {
          await ref.read(subscriptionProvider.notifier).refresh();
          ref.invalidate(myPaymentRequestsProvider);
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
          children: [
            if (feature != null) ...[_LockedBanner(feature: feature!), const SizedBox(height: AppSpacing.md)],
            sub.when(
              loading: () => const Padding(
                padding: EdgeInsets.all(AppSpacing.xl),
                child: LoadingWidget(message: 'Checking your subscription…'),
              ),
              error: (e, _) => ErrorStateWidget(
                message: 'We couldn’t check your subscription. Pull down to try again.',
                onRetry: () => ref.invalidate(subscriptionProvider),
              ),
              data: (s) => _StatusCard(status: s, signedIn: session.isSignedIn),
            ),
            const SizedBox(height: AppSpacing.lg),
            const _PriceCard(),
            const SectionHeader(
              title: 'Free vs Premium',
              padding: EdgeInsets.only(top: AppSpacing.lg, bottom: AppSpacing.sm),
            ),
            const _Comparison(),
            const SectionHeader(
              title: 'Everything Premium unlocks',
              padding: EdgeInsets.only(top: AppSpacing.lg, bottom: AppSpacing.sm),
            ),
            const _FeatureList(),
            const SectionHeader(
              title: 'How to pay',
              padding: EdgeInsets.only(top: AppSpacing.lg, bottom: AppSpacing.sm),
            ),
            const _HowToPay(),
            const SizedBox(height: AppSpacing.md),
            for (final m in PaymentMethod.values) ...[
              PaymentAccountCard(method: m),
              const SizedBox(height: AppSpacing.sm),
            ],
            const SizedBox(height: AppSpacing.sm),
            _Cta(status: sub.value, signedIn: session.isSignedIn),
            if (session.isSignedIn) const _History(),
            const SectionHeader(
              title: 'Need help with a payment?',
              padding: EdgeInsets.only(top: AppSpacing.lg, bottom: AppSpacing.xs),
            ),
            const AppCard(child: SupportEmailTile(topic: 'Premium payment')),
            const SizedBox(height: AppSpacing.md),
            const PaymentBrandNotice(),
          ],
        ),
      ),
    );
  }
}

class _LockedBanner extends StatelessWidget {
  const _LockedBanner({required this.feature});
  final PremiumFeature feature;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AppCard(
      color: c.warningContainer,
      borderColor: Colors.transparent,
      child: Row(
        children: [
          Icon(Icons.lock_rounded, color: c.onWarningContainer),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${feature.title} is a Premium feature',
                  style: context.text.titleSmall?.copyWith(color: c.onWarningContainer),
                ),
                Text(feature.description, style: context.text.bodySmall?.copyWith(color: c.onWarningContainer)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({required this.status, required this.signedIn});
  final SubscriptionStatus status;
  final bool signedIn;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final onBrand = context.isDark ? c.onPrimary : Colors.white;
    final (String title, String detail, IconData icon) = !signedIn
        ? (
            'Free plan',
            'Create an account to subscribe. Premium is saved to your account and works on all your devices.',
            Icons.person_outline_rounded,
          )
        : status.isPremium
        ? (
            'Premium is active',
            'Valid until ${Fmt.date(status.expiresAt)}${status.daysLeft == null ? '' : ' · ${Fmt.plural(status.daysLeft!, 'day')} left'}',
            Icons.workspace_premium_rounded,
          )
        : status.hasPendingPayment
        ? (
            'Payment pending verification',
            'We are checking your payment. Premium switches on as soon as it is approved.',
            Icons.hourglass_top_rounded,
          )
        : status.isExpired
        ? (
            'Premium expired',
            'Expired on ${Fmt.date(status.expiresAt)}. Renew to unlock Premium again.',
            Icons.history_rounded,
          )
        : ('Free plan', 'Upgrade for Rs. $premiumPriceRs a month.', Icons.lock_open_rounded);
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        borderRadius: AppRadius.xlAll,
        gradient: LinearGradient(
          colors: [c.primary, c.primaryDark],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: onBrand, size: 32),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(title, style: context.text.titleLarge?.copyWith(color: onBrand)),
              ),
              if (status.isPremium) const PremiumChip(label: 'ACTIVE'),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(detail, style: context.text.bodyMedium?.copyWith(color: onBrand.withValues(alpha: .9))),
          if (status.isPremium && status.startedAt != null) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Member since ${Fmt.date(status.startedAt)}',
              style: context.text.bodySmall?.copyWith(color: onBrand.withValues(alpha: .8)),
            ),
          ],
          if (!status.isPremium && status.lastRequestStatus == PaymentStatus.rejected && !status.hasPendingPayment) ...[
            const SizedBox(height: AppSpacing.sm),
            Container(
              padding: const EdgeInsets.all(AppSpacing.sm),
              decoration: BoxDecoration(color: Colors.white.withValues(alpha: .15), borderRadius: AppRadius.mdAll),
              child: Text(
                'Your last payment was not approved${status.lastRequestNote == null ? '.' : ': ${status.lastRequestNote}'}',
                style: context.text.bodySmall?.copyWith(color: onBrand),
              ),
            ),
          ],
          if (status.fromCache) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Offline — showing the last confirmed status.',
              style: context.text.labelSmall?.copyWith(color: onBrand.withValues(alpha: .8)),
            ),
          ],
        ],
      ),
    );
  }
}

class _PriceCard extends StatelessWidget {
  const _PriceCard();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AppCard(
      child: Row(
        children: [
          IconTile.tinted(Icons.workspace_premium_rounded, c.primary),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: 'Rs. $premiumPriceRs',
                        style: context.text.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      TextSpan(text: ' / month', style: context.text.bodyMedium),
                    ],
                  ),
                ),
                Text(
                  '$premiumPeriodDays days of Premium per payment. Pay again any time to add another $premiumPeriodDays days.',
                  style: context.text.bodySmall,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Comparison extends StatelessWidget {
  const _Comparison();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    Widget mark(bool on) => Icon(
      on ? Icons.check_circle_rounded : Icons.remove_circle_outline_rounded,
      size: 20,
      color: on ? c.success : c.textSecondary,
    );
    final rows = <(String, bool, bool)>[
      ('Homes, rooms, containers & items', true, true),
      ('Photos, search, QR codes & scanning', true, true),
      ('Reminders, lending, shopping, maintenance', true, true),
      ('Cloud sync & backup on all devices', true, true),
      for (final f in PremiumFeature.values) (f.title, false, true),
    ];
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
      child: Table(
        columnWidths: const {0: FlexColumnWidth(3), 1: FixedColumnWidth(60), 2: FixedColumnWidth(72)},
        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
        children: [
          TableRow(
            children: [
              const SizedBox(),
              Center(child: Text('Free', style: context.text.labelMedium)),
              Center(
                child: Text('Premium', style: context.text.labelMedium?.copyWith(color: c.primary)),
              ),
            ],
          ),
          for (final r in rows)
            TableRow(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(r.$1, style: context.text.bodyMedium),
                ),
                Center(child: mark(r.$2)),
                Center(child: mark(r.$3)),
              ],
            ),
        ],
      ),
    );
  }
}

class _FeatureList extends StatelessWidget {
  const _FeatureList();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AppCard(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        children: [
          for (final f in PremiumFeature.values)
            ListTile(
              leading: IconTile.tinted(f.icon, c.primary, size: 40),
              title: Text(f.title, style: context.text.titleSmall),
              subtitle: Text(f.description),
            ),
        ],
      ),
    );
  }
}

class _HowToPay extends StatelessWidget {
  const _HowToPay();

  @override
  Widget build(BuildContext context) {
    const steps = [
      'Send Rs. $premiumPriceRs to one of the accounts below using JazzCash or Easypaisa.',
      'Keep the transaction ID (TID) from the confirmation SMS or receipt, and take a screenshot.',
      'Tap “I’ve paid — submit proof”, choose the method, enter the transaction ID and attach the screenshot.',
      'We verify every payment by hand. Premium switches on after approval, usually within 24 hours.',
    ];
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < steps.length; i++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(radius: 12, child: Text('${i + 1}', style: context.text.labelSmall)),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(child: Text(steps[i], style: context.text.bodyMedium)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _Cta extends StatelessWidget {
  const _Cta({required this.status, required this.signedIn});
  final SubscriptionStatus? status;
  final bool signedIn;

  @override
  Widget build(BuildContext context) {
    if (!signedIn) {
      return PrimaryButton(
        label: 'Create an account to subscribe',
        icon: Icons.person_add_rounded,
        onPressed: () => context.push(Routes.signup),
      );
    }
    if (status?.hasPendingPayment ?? false) {
      return const SecondaryButton(
        label: 'Payment pending verification',
        icon: Icons.hourglass_top_rounded,
        onPressed: null,
      );
    }
    return PrimaryButton(
      label: status?.isPremium ?? false ? 'Renew — add 30 days' : 'I’ve paid — submit proof',
      icon: Icons.receipt_long_rounded,
      onPressed: () => context.push(Routes.premiumPay),
    );
  }
}

class _History extends ConsumerWidget {
  const _History();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(myPaymentRequestsProvider);
    return list.when(
      loading: () => const SizedBox.shrink(),
      error: (_, _) => const SizedBox.shrink(),
      data: (items) {
        if (items.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SectionHeader(
              title: 'Your payments',
              padding: EdgeInsets.only(top: AppSpacing.lg, bottom: AppSpacing.sm),
            ),
            AppCard(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(children: [for (final p in items) PaymentRequestTile(request: p)]),
            ),
          ],
        );
      },
    );
  }
}

StatusPill paymentStatusPill(BuildContext context, PaymentStatus s) => switch (s) {
  PaymentStatus.pending => StatusPill.warning(context, s.label, icon: Icons.hourglass_top_rounded),
  PaymentStatus.approved => StatusPill.success(context, s.label, icon: Icons.check_circle_rounded),
  PaymentStatus.rejected => StatusPill.error(context, s.label, icon: Icons.cancel_rounded),
};

class PaymentRequestTile extends StatelessWidget {
  const PaymentRequestTile({super.key, required this.request});
  final PaymentRequest request;

  @override
  Widget build(BuildContext context) {
    final p = request;
    final lines = [
      '${p.method?.label ?? 'Payment'} · Rs. ${p.amount} · TID ${p.reference}',
      'Submitted ${Fmt.dateTime(p.createdAt)}',
      if (p.status == PaymentStatus.approved && p.periodEnd != null) 'Premium until ${Fmt.date(p.periodEnd)}',
      if (p.note != null && p.note!.isNotEmpty) 'Note: ${p.note}',
    ];
    return ListTile(
      isThreeLine: lines.length > 2,
      title: Align(alignment: Alignment.centerLeft, child: paymentStatusPill(context, p.status)),
      subtitle: Padding(padding: const EdgeInsets.only(top: 4), child: Text(lines.join('\n'))),
    );
  }
}
