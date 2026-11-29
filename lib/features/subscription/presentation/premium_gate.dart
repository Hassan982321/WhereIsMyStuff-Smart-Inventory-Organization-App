import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/routes.dart';
import '../../../app/theme/app_colors.dart';
import '../data/subscription_repository.dart';
import '../../../core/widgets/app_top_bar.dart';
import '../../../core/widgets/state_widgets.dart';
import '../domain/subscription_models.dart';
import 'pages/subscription_page.dart';

/// Opens [feature] when the user has Premium; otherwise shows the
/// subscription screen explaining what Premium unlocks. Returns true when the
/// caller may continue.
bool requirePremium(BuildContext context, WidgetRef ref, PremiumFeature feature) {
  if (ref.read(isPremiumProvider)) return true;
  context.push(Routes.premiumFor(feature));
  return false;
}

/// Navigates to [route] if Premium, else to the subscription screen.
void pushPremium(BuildContext context, WidgetRef ref, PremiumFeature feature, String route, {Object? extra}) {
  if (requirePremium(context, ref, feature)) context.push(route, extra: extra);
}

/// Route-level gate: shows [child] to Premium users and the subscription
/// screen (explaining [feature]) to everyone else — whichever button or link
/// led here. [enabled] = false lets the child through (e.g. editing an
/// existing document).
class PremiumGuard extends ConsumerWidget {
  const PremiumGuard({super.key, required this.feature, required this.child, this.enabled = true});
  final PremiumFeature feature;
  final Widget child;
  final bool enabled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!enabled) return child;
    final sub = ref.watch(subscriptionProvider);
    if (sub.isLoading && !sub.hasValue) {
      return const PageScaffold(
        title: 'Premium',
        body: LoadingWidget(message: 'Checking your subscription…'),
      );
    }
    return (sub.value?.isPremium ?? false) ? child : SubscriptionPage(feature: feature);
  }
}

/// Small lock shown on Premium entry points for free users.
class PremiumLock extends ConsumerWidget {
  const PremiumLock({super.key, this.size = 16});
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(isPremiumProvider)) return const SizedBox.shrink();
    return Semantics(
      label: 'Premium feature',
      child: Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(color: const Color(0xFFF5B301), borderRadius: BorderRadius.circular(size)),
        child: Icon(Icons.lock_rounded, size: size - 4, color: Colors.black87),
      ),
    );
  }
}

/// "PREMIUM" chip used in lists and headers.
class PremiumChip extends StatelessWidget {
  const PremiumChip({super.key, this.label = 'PREMIUM'});
  final String label;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(color: const Color(0xFFF5B301), borderRadius: BorderRadius.circular(99)),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.workspace_premium_rounded, size: 14, color: Colors.black87),
        const SizedBox(width: 4),
        Text(
          label,
          style: context.text.labelSmall?.copyWith(
            color: Colors.black87,
            fontWeight: FontWeight.w700,
            letterSpacing: .4,
          ),
        ),
      ],
    ),
  );
}
