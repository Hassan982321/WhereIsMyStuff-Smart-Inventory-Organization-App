import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_dimens.dart';
import '../../../../core/auth/session_controller.dart';
import '../../../../core/sync/sync_service.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/app_buttons.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_feedback.dart';
import '../../../../core/widgets/app_icons.dart';
import '../../../items/data/catalog_provider.dart';
import '../../../profile/presentation/widgets/user_avatar.dart';
import '../../../settings/domain/support_contact.dart';
import '../../data/household_repository.dart';
import '../../domain/household_models.dart';

/// Runs a household action, then refreshes the screen and (optionally) data.
Future<bool> householdAction(BuildContext context, WidgetRef ref, Future<void> Function(HouseholdRepository r) action,
    {String? success, bool resync = false, bool sync = false}) async {
  final ok = await runGuarded(context, () => action(ref.read(householdRepositoryProvider)), success: success);
  if (ok) {
    ref.invalidate(householdProvider);
    if (resync) {
      ref.read(syncProvider.notifier).fullResync().ignore();
    } else if (sync) {
      ref.read(syncProvider.notifier).syncNow().ignore();
    }
  }
  return ok;
}

StatusPill rolePill(BuildContext context, HouseholdRole role) => switch (role) {
      HouseholdRole.owner => StatusPill(label: role.label, icon: Icons.star_rounded, dense: true),
      HouseholdRole.admin => StatusPill.info(context, role.label),
      HouseholdRole.member => StatusPill(label: role.label, dense: true, background: context.colors.surfaceMuted, color: context.colors.textSecondaryStrong),
      HouseholdRole.viewer => StatusPill(
          label: role.label,
          icon: Icons.visibility_rounded,
          dense: true,
          background: context.colors.surfaceMuted,
          color: context.colors.textSecondary,
        ),
    };

StatusPill invitationPill(BuildContext context, InvitationStatus s) => switch (s) {
      InvitationStatus.pending => StatusPill.warning(context, s.label, icon: Icons.schedule_rounded),
      InvitationStatus.accepted => StatusPill.success(context, s.label, icon: Icons.check_circle_rounded),
      InvitationStatus.declined => StatusPill.error(context, s.label, icon: Icons.cancel_rounded),
      InvitationStatus.expired => StatusPill(label: s.label, icon: Icons.timer_off_rounded, dense: true),
      InvitationStatus.revoked => StatusPill(label: s.label, icon: Icons.block_rounded, dense: true),
    };

/// Opens the inviter's email app with a ready-to-send invitation to [email].
/// Falls back to the share sheet when no email app is available.
Future<void> sendInvitationEmail(BuildContext context, {required String email, required String householdName, required HouseholdRole role, DateTime? expiresAt}) async {
  final subject = 'You are invited to “$householdName” on WhereIsMyStuff';
  final body = 'Hi,\n\n'
      'I have invited you to join our household “$householdName” on WhereIsMyStuff as ${role.label.toLowerCase()}, '
      'so we can see where our things are kept.\n\n'
      'How to join:\n'
      '1. Install WhereIsMyStuff.\n'
      '2. Log in — or create a free account — with this email address: $email\n'
      '3. Open Profile → Household and tap Accept.\n\n'
      '${expiresAt == null ? '' : 'The invitation is valid until ${Fmt.date(expiresAt)}.\n\n'}'
      'Need help? Write to ${Support.email}';
  final uri = Uri(
    scheme: 'mailto',
    path: email,
    query: 'subject=${Uri.encodeComponent(subject)}&body=${Uri.encodeComponent(body)}',
  );
  var ok = false;
  try {
    ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {}
  if (!ok) await SharePlus.instance.share(ShareParams(subject: subject, text: body));
}

class MemberTile extends ConsumerWidget {
  const MemberTile({super.key, required this.member, required this.household});
  final HouseholdMember member;
  final HouseholdSummary household;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(sessionProvider).userId;
    final isSelf = member.userId == me;
    final my = household.role;
    final roles = HouseholdPermissions.assignableRoles(my, member.role, isSelf: isSelf);
    final canRole = roles.isNotEmpty;
    final canRemove = HouseholdPermissions.canRemove(my, member.role, isSelf: isSelf);
    final canTransfer = HouseholdPermissions.canTransferOwnership(my) && !isSelf;
    final hasActions = canRole || canRemove || canTransfer;

    Future<void> onAction(String a) async {
      switch (a) {
        case 'admin':
        case 'member':
        case 'viewer':
          await householdAction(context, ref, (r) => r.setRole(household.id, member.userId, HouseholdRole.parse(a)),
              success: '${member.displayName} is now ${HouseholdRole.parse(a).label.toLowerCase()}');
        case 'transfer':
          final ok = await ConfirmationDialog.show(context,
              title: 'Make ${member.displayName} the owner?',
              message: 'You will become an admin. Only the new owner can delete the household or transfer it again.',
              confirmLabel: 'Transfer');
          if (ok && context.mounted) {
            await householdAction(context, ref, (r) => r.transfer(household.id, member.userId), success: 'Ownership transferred');
          }
        case 'remove':
          final ok = await ConfirmationDialog.show(context,
              title: 'Remove ${member.displayName}?',
              message: 'They will lose access to all shared homes immediately. Their own private homes are not affected.',
              confirmLabel: 'Remove',
              destructive: true);
          if (ok && context.mounted) {
            await householdAction(context, ref, (r) => r.remove(household.id, member.userId), success: 'Member removed');
          }
      }
    }

    return ListTile(
      leading: UserAvatar(radius: 20, name: member.displayName),
      title: Row(children: [
        Flexible(child: Text(member.displayName, style: context.text.titleSmall, overflow: TextOverflow.ellipsis)),
        if (isSelf) ...[const SizedBox(width: 6), Text('(you)', style: context.text.bodySmall)],
      ]),
      subtitle: Text(member.email ?? (member.joinedAt == null ? '' : 'Joined ${Fmt.date(member.joinedAt)}'), maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        rolePill(context, member.role),
        if (hasActions)
          PopupMenuButton<String>(
            tooltip: 'Member actions',
            onSelected: onAction,
            itemBuilder: (_) => [
              for (final r in roles) PopupMenuItem(value: r.name, child: Text('Make ${r.label.toLowerCase()}')),
              if (canTransfer) const PopupMenuItem(value: 'transfer', child: Text('Transfer ownership')),
              if (canRemove) const PopupMenuItem(value: 'remove', child: Text('Remove from household')),
            ],
          ),
      ]),
    );
  }
}

/// My homes with share switches, plus homes others shared with me.
class SharedHomesSection extends ConsumerWidget {
  const SharedHomesSection({super.key, required this.household});
  final HouseholdSummary household;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final me = ref.watch(sessionProvider).userId;
    final idx = ref.watch(locationIndexProvider);
    final catalog = ref.watch(catalogValueProvider);
    final mine = idx.homes.where((h) => h.ownerId == me).toList();
    final others = idx.homes.where((h) => h.ownerId != me).toList();
    final canShare = HouseholdPermissions.canShareHomes(household.role);

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SectionHeader(
        title: 'Shared homes',
        subtitle: 'Members can see and edit belongings in shared homes. Unshared homes stay private.',
        padding: EdgeInsets.only(top: AppSpacing.lg, bottom: AppSpacing.sm),
      ),
      AppCard(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(children: [
          if (mine.isEmpty && others.isEmpty)
            Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Text('You have no homes yet. Create one in Locations, then share it here.', style: context.text.bodySmall),
            ),
          for (final h in mine)
            SwitchListTile(
              value: h.householdId == household.id,
              secondary: IconTile(icon: AppIcons.of(h.icon), size: 40),
              title: Text(h.name, style: context.text.titleSmall),
              subtitle: Text('${Fmt.plural(catalog.itemsInHome(h.id).length, 'item')} · ${h.householdId == household.id ? 'Shared' : 'Private'}'),
              onChanged: !canShare
                  ? null
                  : (on) async {
                      if (!on) {
                        final ok = await ConfirmationDialog.show(context,
                            title: 'Make “${h.name}” private?',
                            message: 'Household members will no longer see this home or its items.',
                            confirmLabel: 'Make private');
                        if (!ok || !context.mounted) return;
                      }
                      await householdAction(context, ref, (r) => r.shareHome(h.id, on ? household.id : null),
                          success: on ? '“${h.name}” is shared with ${household.name}' : '“${h.name}” is private', sync: true);
                    },
            ),
          for (final h in others)
            ListTile(
              leading: IconTile(icon: AppIcons.of(h.icon), size: 40, background: c.infoContainer, color: c.info),
              title: Text(h.name, style: context.text.titleSmall),
              subtitle: const Text('Shared with you'),
              trailing: Icon(Icons.group_rounded, color: c.textSecondary, size: 20),
            ),
        ]),
      ),
      if (!canShare)
        Padding(
          padding: const EdgeInsets.only(top: AppSpacing.xs),
          child: Text('Only owners and admins can change which homes are shared.', style: context.text.bodySmall),
        ),
    ]);
  }
}

/// Invite sheet: email + role. Returns (email, role) or null.
class InviteSheet extends StatefulWidget {
  const InviteSheet({super.key, required this.roles});

  /// Roles the inviter may give (owner: admin/member/viewer, admin: member/viewer).
  final List<HouseholdRole> roles;

  @override
  State<InviteSheet> createState() => _InviteSheetState();
}

class _InviteSheetState extends State<InviteSheet> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  HouseholdRole _role = HouseholdRole.member;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Form(
      key: _form,
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(
          'Nobody joins until they accept. We’ll open your email app with an invitation to send. '
          'If they don’t have an account yet, they create one with this email and then accept in Profile → Household.',
          style: context.text.bodySmall,
        ),
        const SizedBox(height: AppSpacing.md),
        TextFormField(
          controller: _email,
          autofocus: true,
          keyboardType: TextInputType.emailAddress,
          autofillHints: const [AutofillHints.email],
          decoration: const InputDecoration(hintText: 'name@example.com', prefixIcon: Icon(Icons.mail_outline_rounded)),
          validator: (v) {
            final s = v?.trim() ?? '';
            if (s.isEmpty) return 'Please enter an email.';
            if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(s)) return 'Please enter a valid email.';
            return null;
          },
        ),
        const SizedBox(height: AppSpacing.md),
        Text('Role', style: context.text.labelMedium),
        const SizedBox(height: AppSpacing.xs),
        SegmentedButton<HouseholdRole>(
          showSelectedIcon: false,
          segments: [for (final r in widget.roles) ButtonSegment(value: r, label: Text(r.label))],
          selected: {_role},
          onSelectionChanged: (s) => setState(() => _role = s.first),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(_role.description, style: context.text.bodySmall?.copyWith(color: c.textSecondaryStrong)),
        const SizedBox(height: AppSpacing.lg),
        PrimaryButton(
          label: 'Send invitation',
          icon: Icons.person_add_alt_1_rounded,
          onPressed: () {
            if (_form.currentState?.validate() ?? false) Navigator.pop(context, (_email.text.trim(), _role));
          },
        ),
      ]),
    );
  }
}
