import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/config/env.dart';
import '../../../../app/router/routes.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_dimens.dart';
import '../../../../core/auth/session_controller.dart';
import '../../../../core/errors/failure.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/app_buttons.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_feedback.dart';
import '../../../../core/widgets/app_top_bar.dart';
import '../../../../core/widgets/state_widgets.dart';
import '../../../subscription/data/subscription_repository.dart';
import '../../../subscription/domain/subscription_models.dart';
import '../../../subscription/presentation/premium_gate.dart';
import '../../data/household_repository.dart';
import '../../domain/household_models.dart';
import '../widgets/create_household_sheet.dart';
import '../widgets/household_widgets.dart';

class HouseholdPage extends ConsumerWidget {
  const HouseholdPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);
    if (!session.isSignedIn || !Env.isSupabaseConfigured) {
      return PageScaffold(
        title: 'Household',
        body: EmptyStateWidget(
          illustration: 'assets/illustrations/onboarding_organize.svg',
          title: 'Share with your family',
          message: Env.isSupabaseConfigured
              ? 'Create a free account to invite family members and share homes. Your guest data can come with you.'
              : 'Household sharing needs cloud sync. Add your Supabase keys to .env to enable accounts (see README).',
          actionLabel: Env.isSupabaseConfigured ? 'Create account' : null,
          // Push (not go) and keep guest mode, so Back returns here.
          onAction: Env.isSupabaseConfigured ? () => context.push(Routes.signup) : null,
        ),
      );
    }
    final state = ref.watch(householdProvider);
    return PageScaffold(
      title: 'Household',
      actions: [
        IconButton(tooltip: 'Family activity', icon: const Icon(Icons.timeline_rounded), onPressed: () => context.push(Routes.activity)),
      ],
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(householdProvider.future),
        child: AsyncView(
          value: state,
          onRetry: () => ref.invalidate(householdProvider),
          data: (s) => s.household == null ? _NoHousehold(state: s) : _HouseholdView(state: s),
        ),
      ),
    );
  }
}

class _NoHousehold extends ConsumerWidget {
  const _NoHousehold({required this.state});
  final HouseholdState state;

  Future<void> _create(BuildContext context, WidgetRef ref) async {
    // Family sharing is Premium (the server enforces it too).
    if (!requirePremium(context, ref, PremiumFeature.familySharing)) return;
    await showCreateHouseholdSheet(context);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ListView(
      padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
      children: [
        if (state.myInvitations.isNotEmpty) ...[
          const SectionHeader(title: 'Invitations for you', padding: EdgeInsets.only(top: AppSpacing.sm, bottom: AppSpacing.sm)),
          for (final inv in state.myInvitations) _InvitationCard(inv: inv),
          const SizedBox(height: AppSpacing.md),
        ],
        const SizedBox(height: AppSpacing.md),
        const EmptyStateWidget(
          compact: true,
          illustration: 'assets/illustrations/onboarding_organize.svg',
          title: 'Share homes with your family',
          message: 'Create a household, invite people by email and choose which homes to share. '
              'Everyone sees where things are — and who moved them.',
        ),
        PrimaryButton(label: 'Create household', icon: Icons.add_home_rounded, onPressed: () => _create(context, ref)),
        if (!ref.watch(isPremiumProvider)) ...[
          const SizedBox(height: AppSpacing.sm),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            const PremiumLock(),
            const SizedBox(width: 6),
            Flexible(child: Text('Creating a household needs Premium. Joining one you were invited to is free.', style: context.text.bodySmall)),
          ]),
        ],
      ],
    );
  }
}

class _InvitationCard extends ConsumerWidget {
  const _InvitationCard({required this.inv});
  final MyInvitation inv;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: AppCard(
        borderColor: c.primary,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            IconTile.tinted(Icons.mail_rounded, c.primary),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(inv.householdName, style: context.text.titleMedium),
                Text(
                  '${inv.invitedByName ?? 'Someone'} invited you as ${inv.role.label.toLowerCase()}'
                  '${inv.expiresAt == null ? '' : ' · expires ${Fmt.date(inv.expiresAt)}'}',
                  style: context.text.bodySmall,
                ),
              ]),
            ),
          ]),
          const SizedBox(height: AppSpacing.md),
          Row(children: [
            Expanded(
              child: SecondaryButton(
                label: 'Decline',
                compact: true,
                onPressed: () => householdAction(context, ref, (r) => r.decline(inv.id), success: 'Invitation declined'),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: PrimaryButton(
                label: 'Accept',
                compact: true,
                onPressed: () => householdAction(context, ref, (r) => r.accept(inv.id), success: 'Welcome to ${inv.householdName}!', resync: true),
              ),
            ),
          ]),
        ]),
      ),
    );
  }
}

class _HouseholdView extends ConsumerWidget {
  const _HouseholdView({required this.state});
  final HouseholdState state;

  Future<void> _invite(BuildContext context, WidgetRef ref, HouseholdSummary h) async {
    final r = await showAppSheet<(String, HouseholdRole)>(
      context,
      title: 'Invite someone',
      builder: (_) => InviteSheet(roles: HouseholdPermissions.invitableRoles(h.role)),
    );
    if (r == null || !context.mounted) return;
    try {
      await ref.read(householdRepositoryProvider).invite(h.id, r.$1, r.$2);
    } catch (e) {
      if (!context.mounted) return;
      if (isPremiumRequired(e)) {
        requirePremium(context, ref, PremiumFeature.familySharing);
      } else {
        AppFeedback.error(context, e);
      }
      return;
    }
    ref.invalidate(householdProvider);
    if (!context.mounted) return;
    AppFeedback.success(context, 'Invitation created — status: Pending');
    await sendInvitationEmail(context, email: r.$1, householdName: h.name, role: r.$2, expiresAt: DateTime.now().add(const Duration(days: 14)));
  }

  Future<void> _resend(BuildContext context, WidgetRef ref, HouseholdSummary h, SentInvitation inv) async {
    final ok = await householdAction(context, ref, (r) => r.resend(inv.id), success: 'Invitation renewed for 14 days');
    if (ok && context.mounted) {
      await sendInvitationEmail(context, email: inv.email, householdName: h.name, role: inv.role, expiresAt: DateTime.now().add(const Duration(days: 14)));
    }
  }

  Future<void> _cancel(BuildContext context, WidgetRef ref, SentInvitation inv) async {
    final ok = await ConfirmationDialog.show(context,
        title: 'Cancel invitation?',
        message: '${inv.email} will no longer be able to join with this invitation. You can resend it later.',
        confirmLabel: 'Cancel invitation',
        destructive: true);
    if (ok && context.mounted) await householdAction(context, ref, (r) => r.revoke(inv.id), success: 'Invitation cancelled');
  }

  Future<void> _rename(BuildContext context, WidgetRef ref, HouseholdSummary h) async {
    final name = await showDialog<String>(context: context, builder: (_) => _RenameDialog(initial: h.name));
    if (name == null || name == h.name || !context.mounted) return;
    await householdAction(context, ref, (r) => r.rename(h.id, name), success: 'Household renamed');
  }

  Future<void> _leave(BuildContext context, WidgetRef ref, HouseholdSummary h) async {
    final ok = await ConfirmationDialog.show(context,
        title: 'Leave ${h.name}?',
        message: 'You will lose access to homes shared by others. Your own homes become private again.',
        confirmLabel: 'Leave',
        destructive: true);
    if (ok && context.mounted) await householdAction(context, ref, (r) => r.leave(h.id), success: 'You left the household', resync: true);
  }

  Future<void> _delete(BuildContext context, WidgetRef ref, HouseholdSummary h) async {
    final ok = await ConfirmationDialog.show(context,
        title: 'Delete ${h.name}?',
        message: 'All members lose access to shared homes. Every home becomes private to its owner. Items are not deleted.',
        confirmLabel: 'Delete household',
        destructive: true);
    if (ok && context.mounted) await householdAction(context, ref, (r) => r.deleteHousehold(h.id), success: 'Household deleted', resync: true);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final h = state.household!;
    final onBrand = context.isDark ? c.onPrimary : Colors.white;
    return ListView(
      padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
      children: [
        if (state.offline)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: StatusPill.warning(context, 'Offline — showing the last saved members', icon: Icons.cloud_off_rounded),
          ),
        Container(
          padding: const EdgeInsets.all(AppSpacing.lg),
          decoration: BoxDecoration(
            borderRadius: AppRadius.xlAll,
            gradient: LinearGradient(colors: [c.primary, c.primaryDark], begin: Alignment.topLeft, end: Alignment.bottomRight),
          ),
          child: Row(children: [
            Icon(Icons.groups_rounded, color: onBrand, size: 36),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Flexible(child: Text(h.name, style: context.text.titleLarge?.copyWith(color: onBrand), overflow: TextOverflow.ellipsis)),
                  if (HouseholdPermissions.canRename(h.role) && !state.offline)
                    IconButton(
                      tooltip: 'Rename household',
                      visualDensity: VisualDensity.compact,
                      icon: Icon(Icons.edit_rounded, color: onBrand, size: 18),
                      onPressed: () => _rename(context, ref, h),
                    ),
                ]),
                Text('${Fmt.plural(state.members.length, 'member')} · you are ${h.role.label.toLowerCase()}',
                    style: context.text.bodySmall?.copyWith(color: onBrand.withValues(alpha: 0.85))),
              ]),
            ),
          ]),
        ),
        SectionHeader(
          title: 'Members',
          actionLabel: HouseholdPermissions.canInvite(h.role) && !state.offline ? 'Invite' : null,
          onAction: () => _invite(context, ref, h),
          padding: const EdgeInsets.only(top: AppSpacing.lg, bottom: AppSpacing.sm),
        ),
        AppCard(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(children: [for (final m in state.members) MemberTile(member: m, household: h)]),
        ),
        if (h.role == HouseholdRole.viewer)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.sm),
            child: Text('You are a viewer: you can see shared homes but not change them.', style: context.text.bodySmall),
          ),
        if (state.sentInvitations.isNotEmpty) ...[
          const SectionHeader(
            title: 'Invitations',
            subtitle: 'People join only after they accept.',
            padding: EdgeInsets.only(top: AppSpacing.lg, bottom: AppSpacing.sm),
          ),
          AppCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(children: [
              for (final inv in state.sentInvitations)
                _SentInvitationTile(
                  inv: inv,
                  canManage: HouseholdPermissions.canManageInvitation(h.role, inv.role) && !state.offline,
                  onResend: () => _resend(context, ref, h, inv),
                  onCancel: () => _cancel(context, ref, inv),
                ),
            ]),
          ),
        ],
        if (!state.offline) SharedHomesSection(household: h),
        const SizedBox(height: AppSpacing.xl),
        if (HouseholdPermissions.canLeave(h.role))
          SecondaryButton(label: 'Leave household', icon: Icons.logout_rounded, onPressed: () => _leave(context, ref, h)),
        if (HouseholdPermissions.canDeleteHousehold(h.role)) ...[
          Text('To leave, transfer ownership to another member first.', textAlign: TextAlign.center, style: context.text.bodySmall),
          const SizedBox(height: AppSpacing.sm),
          DestructiveButton(label: 'Delete household', icon: Icons.delete_outline_rounded, onPressed: () => _delete(context, ref, h)),
        ],
      ],
    );
  }
}

class _SentInvitationTile extends StatelessWidget {
  const _SentInvitationTile({required this.inv, required this.canManage, required this.onResend, required this.onCancel});
  final SentInvitation inv;
  final bool canManage;
  final VoidCallback onResend;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final detail = [
      inv.role.label,
      switch (inv.status) {
        InvitationStatus.pending => 'expires ${Fmt.date(inv.expiresAt)}',
        InvitationStatus.accepted => 'joined ${Fmt.date(inv.respondedAt)}',
        InvitationStatus.declined => 'declined ${Fmt.date(inv.respondedAt)}',
        InvitationStatus.expired => 'expired ${Fmt.date(inv.expiresAt)}',
        InvitationStatus.revoked => 'cancelled ${Fmt.date(inv.respondedAt)}',
      },
      if (inv.sendCount > 1) 'sent ${inv.sendCount}×',
    ].join(' · ');
    return ListTile(
      title: Text(inv.email, style: context.text.titleSmall, overflow: TextOverflow.ellipsis),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
          invitationPill(context, inv.status),
          Text(detail, style: context.text.bodySmall),
        ]),
      ),
      trailing: !canManage || !(inv.status.canResend || inv.status.canCancel)
          ? null
          : PopupMenuButton<String>(
              tooltip: 'Invitation actions',
              onSelected: (a) => a == 'resend' ? onResend() : onCancel(),
              itemBuilder: (_) => [
                if (inv.status.canResend) const PopupMenuItem(value: 'resend', child: Text('Resend invitation')),
                if (inv.status.canCancel) const PopupMenuItem(value: 'cancel', child: Text('Cancel invitation')),
              ],
            ),
    );
  }
}

class _RenameDialog extends StatefulWidget {
  const _RenameDialog({required this.initial});
  final String initial;

  @override
  State<_RenameDialog> createState() => _RenameDialogState();
}

class _RenameDialogState extends State<_RenameDialog> {
  late final _c = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Rename household'),
        content: TextField(controller: _c, autofocus: true, maxLength: 60, decoration: const InputDecoration(hintText: 'Household name')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, _c.text.trim()), child: const Text('Save')),
        ],
      );
}
