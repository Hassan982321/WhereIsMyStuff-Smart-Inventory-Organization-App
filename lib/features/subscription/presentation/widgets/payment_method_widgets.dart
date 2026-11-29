import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_dimens.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_feedback.dart';
import '../../domain/subscription_models.dart';

/// The official logo on a white tile (both logos are designed for a light
/// background, so the tile stays white in dark mode too).
class PaymentMethodLogo extends StatelessWidget {
  const PaymentMethodLogo({super.key, required this.method, this.height = 44, this.width = 96});
  final PaymentMethod method;
  final double height;
  final double width;

  @override
  Widget build(BuildContext context) => Semantics(
        label: '${method.label} logo',
        image: true,
        child: Container(
          width: width,
          height: height,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: AppRadius.mdAll,
            border: Border.all(color: const Color(0x1A000000)),
          ),
          child: Image.asset(
            method.logoAsset,
            fit: BoxFit.contain,
            filterQuality: FilterQuality.medium,
            // Never show a broken image: fall back to the plain name.
            errorBuilder: (_, _, _) => Center(
              child: Text(method.label, style: TextStyle(color: method.brandColor, fontWeight: FontWeight.w800)),
            ),
          ),
        ),
      );
}

/// Two side-by-side choices (stacked on very narrow screens).
class PaymentMethodSelector extends StatelessWidget {
  const PaymentMethodSelector({super.key, required this.value, required this.onChanged});
  final PaymentMethod? value;
  final ValueChanged<PaymentMethod> onChanged;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) {
          final tiles = [
            for (final m in PaymentMethod.values)
              _MethodTile(method: m, selected: value == m, onTap: () => onChanged(m)),
          ];
          if (box.maxWidth < 300) {
            return Column(children: [tiles[0], const SizedBox(height: AppSpacing.sm), tiles[1]]);
          }
          return Row(children: [
            Expanded(child: tiles[0]),
            const SizedBox(width: AppSpacing.sm),
            Expanded(child: tiles[1]),
          ]);
        },
      );
}

class _MethodTile extends StatelessWidget {
  const _MethodTile({required this.method, required this.selected, required this.onTap});
  final PaymentMethod method;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      button: true,
      selected: selected,
      label: 'Pay with ${method.label}',
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        decoration: BoxDecoration(
          borderRadius: AppRadius.lgAll,
          border: Border.all(color: selected ? method.brandColor : c.border, width: selected ? 2 : 1),
          color: selected ? method.brandColor.withValues(alpha: 0.07) : c.surface,
        ),
        child: InkWell(
          borderRadius: AppRadius.lgAll,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(children: [
              PaymentMethodLogo(method: method, height: 56, width: double.infinity),
              const SizedBox(height: AppSpacing.sm),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(
                  selected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                  size: 20,
                  color: selected ? method.brandColor : c.textSecondary,
                ),
                const SizedBox(width: 6),
                Flexible(child: Text(method.label, style: context.text.titleSmall, overflow: TextOverflow.ellipsis)),
              ]),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Account details for one method, with copy buttons.
class PaymentAccountCard extends StatelessWidget {
  const PaymentAccountCard({super.key, required this.method, this.selected = false, this.onTap, this.showSteps = false});
  final PaymentMethod method;
  final bool selected;
  final VoidCallback? onTap;

  /// Also shows how to send the money in that app.
  final bool showSteps;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    void copy(String v, String what) {
      Clipboard.setData(ClipboardData(text: v));
      AppFeedback.info(context, '$what copied');
    }

    return AppCard(
      onTap: onTap,
      borderColor: selected ? method.brandColor : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            PaymentMethodLogo(method: method),
            const SizedBox(width: AppSpacing.md),
            Expanded(child: Text(method.label, style: context.text.titleMedium)),
            if (onTap != null)
              Icon(selected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded, color: method.brandColor),
          ]),
          const SizedBox(height: AppSpacing.sm),
          InfoRow(
            icon: Icons.phone_android_rounded,
            label: 'Account number',
            value: method.accountNumber,
            trailing: IconButton(
              tooltip: 'Copy account number',
              icon: const Icon(Icons.copy_rounded, size: 18),
              onPressed: () => copy(method.accountNumber, 'Account number'),
            ),
          ),
          InfoRow(icon: Icons.person_rounded, label: 'Account name', value: method.accountName),
          InfoRow(
            icon: Icons.payments_rounded,
            label: 'Amount',
            value: 'Rs. $premiumPriceRs for 30 days',
            trailing: IconButton(
              tooltip: 'Copy amount',
              icon: const Icon(Icons.copy_rounded, size: 18),
              onPressed: () => copy('$premiumPriceRs', 'Amount'),
            ),
          ),
          if (showSteps) ...[
            const SizedBox(height: AppSpacing.sm),
            Container(
              padding: const EdgeInsets.all(AppSpacing.sm),
              decoration: BoxDecoration(color: method.brandColor.withValues(alpha: 0.08), borderRadius: AppRadius.mdAll),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(Icons.info_outline_rounded, size: 18, color: method.brandColor),
                const SizedBox(width: AppSpacing.sm),
                Expanded(child: Text(method.howToSend, style: context.text.bodySmall?.copyWith(color: c.textPrimary))),
              ]),
            ),
          ],
        ],
      ),
    );
  }
}

/// Small print required when showing third-party marks.
class PaymentBrandNotice extends StatelessWidget {
  const PaymentBrandNotice({super.key});

  @override
  Widget build(BuildContext context) => Text(
        'JazzCash and Easypaisa names and logos are trademarks of their owners and are shown only to identify '
        'the payment methods. WhereIsMyStuff is not affiliated with them.',
        textAlign: TextAlign.center,
        style: context.text.labelSmall?.copyWith(color: context.colors.textSecondary),
      );
}
