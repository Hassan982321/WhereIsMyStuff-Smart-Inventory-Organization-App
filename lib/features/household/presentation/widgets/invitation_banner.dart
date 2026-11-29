import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router/routes.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_dimens.dart';
import '../../../../core/widgets/app_card.dart';
import '../../data/household_repository.dart';

/// Home-screen prompt when someone invited this account to a household —
/// so a person who just created an account finds the invitation at once.
class InvitationBanner extends ConsumerWidget {
  const InvitationBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(householdProvider).value;
    if (s == null || s.myInvitations.isEmpty || s.household != null) return const SizedBox.shrink();
    final inv = s.myInvitations.first;
    final c = context.colors;
    return AppCard(
      borderColor: c.primary,
      onTap: () => context.push(Routes.household),
      child: Row(children: [
        IconTile.tinted(Icons.mail_rounded, c.primary),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('You’re invited to “${inv.householdName}”', style: context.text.titleSmall),
            Text(
              '${inv.invitedByName ?? 'Someone'} invited you as ${inv.role.label.toLowerCase()}. Tap to accept or decline.',
              style: context.text.bodySmall,
            ),
          ]),
        ),
        Icon(Icons.chevron_right_rounded, color: c.textSecondary),
      ]),
    );
  }
}
