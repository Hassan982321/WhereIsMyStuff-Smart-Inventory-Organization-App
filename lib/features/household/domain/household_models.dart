/// Household roles. Mirrors the server rules in the SQL migrations — the
/// database enforces them (RLS + RPCs); these helpers only decide what the UI
/// offers.
enum HouseholdRole {
  owner,
  admin,
  member,
  viewer;

  /// Unknown values fall back to the least privileged role.
  static HouseholdRole parse(String? s) => switch (s) {
        'owner' => HouseholdRole.owner,
        'admin' => HouseholdRole.admin,
        'member' => HouseholdRole.member,
        _ => HouseholdRole.viewer,
      };

  String get label => switch (this) {
        HouseholdRole.owner => 'Owner',
        HouseholdRole.admin => 'Admin',
        HouseholdRole.member => 'Member',
        HouseholdRole.viewer => 'Viewer',
      };

  String get description => switch (this) {
        HouseholdRole.owner => 'Full control: household settings, members, roles and shared homes.',
        HouseholdRole.admin => 'Invites and removes members and viewers, chooses shared homes, manages belongings.',
        HouseholdRole.member => 'Adds, edits and moves belongings in shared homes.',
        HouseholdRole.viewer => 'Read-only: can see shared homes and belongings but not change them.',
      };
}

abstract final class HouseholdPermissions {
  static bool canInvite(HouseholdRole me) => me == HouseholdRole.owner || me == HouseholdRole.admin;
  static bool canShareHomes(HouseholdRole me) => me == HouseholdRole.owner || me == HouseholdRole.admin;
  static bool canDeleteHousehold(HouseholdRole me) => me == HouseholdRole.owner;
  static bool canTransferOwnership(HouseholdRole me) => me == HouseholdRole.owner;
  static bool canRename(HouseholdRole me) => me == HouseholdRole.owner;
  static bool canEditItems(HouseholdRole me) => me != HouseholdRole.viewer;

  /// Owners must transfer ownership (or delete the household) first.
  static bool canLeave(HouseholdRole me) => me != HouseholdRole.owner;

  /// Roles [me] may give in an invitation.
  static List<HouseholdRole> invitableRoles(HouseholdRole me) => switch (me) {
        HouseholdRole.owner => const [HouseholdRole.member, HouseholdRole.viewer, HouseholdRole.admin],
        HouseholdRole.admin => const [HouseholdRole.member, HouseholdRole.viewer],
        _ => const [],
      };

  /// Remove [target] (never yourself — use leave; never the owner).
  static bool canRemove(HouseholdRole me, HouseholdRole target, {required bool isSelf}) {
    if (isSelf || target == HouseholdRole.owner) return false;
    if (me == HouseholdRole.owner) return true;
    if (me == HouseholdRole.admin) return target == HouseholdRole.member || target == HouseholdRole.viewer;
    return false;
  }

  /// Roles [me] may switch [target] to (empty = cannot change).
  static List<HouseholdRole> assignableRoles(HouseholdRole me, HouseholdRole target, {required bool isSelf}) {
    if (isSelf || target == HouseholdRole.owner) return const [];
    final options = switch (me) {
      HouseholdRole.owner => const [HouseholdRole.admin, HouseholdRole.member, HouseholdRole.viewer],
      HouseholdRole.admin when target != HouseholdRole.admin => const [HouseholdRole.member, HouseholdRole.viewer],
      _ => const <HouseholdRole>[],
    };
    return options.where((r) => r != target).toList();
  }

  static bool canChangeRole(HouseholdRole me, HouseholdRole target, {required bool isSelf}) =>
      assignableRoles(me, target, isSelf: isSelf).isNotEmpty;

  /// Admins may manage invitations for members/viewers; the owner for all.
  static bool canManageInvitation(HouseholdRole me, HouseholdRole invited) =>
      me == HouseholdRole.owner || (me == HouseholdRole.admin && invited != HouseholdRole.admin);
}

class HouseholdSummary {
  const HouseholdSummary({required this.id, required this.name, required this.role});
  final String id;
  final String name;
  final HouseholdRole role;
}

class HouseholdMember {
  const HouseholdMember({required this.userId, required this.displayName, required this.role, this.email, this.joinedAt});
  final String userId;
  final String displayName;
  final String? email;
  final HouseholdRole role;
  final DateTime? joinedAt;
}

/// An invitation addressed to me.
class MyInvitation {
  const MyInvitation({
    required this.id,
    required this.householdId,
    required this.householdName,
    required this.role,
    this.invitedByName,
    this.expiresAt,
  });
  final String id;
  final String householdId;
  final String householdName;
  final HouseholdRole role;
  final String? invitedByName;
  final DateTime? expiresAt;
}

enum InvitationStatus {
  pending('Pending'),
  accepted('Accepted'),
  declined('Declined'),
  expired('Expired'),
  revoked('Cancelled');

  const InvitationStatus(this.label);
  final String label;

  static InvitationStatus parse(String? s) => values.where((v) => v.name == s).firstOrNull ?? InvitationStatus.pending;

  bool get canResend => this != InvitationStatus.accepted;
  bool get canCancel => this == InvitationStatus.pending;
}

/// An invitation sent from my household.
class SentInvitation {
  const SentInvitation({
    required this.id,
    required this.email,
    required this.role,
    required this.status,
    this.expiresAt,
    this.createdAt,
    this.respondedAt,
    this.lastSentAt,
    this.sendCount = 1,
    this.invitedByName,
  });
  final String id;
  final String email;
  final HouseholdRole role;
  final InvitationStatus status;
  final DateTime? expiresAt;
  final DateTime? createdAt;
  final DateTime? respondedAt;
  final DateTime? lastSentAt;
  final int sendCount;
  final String? invitedByName;
}

/// Everything shown on the household screen.
class HouseholdState {
  const HouseholdState({
    this.household,
    this.members = const [],
    this.sentInvitations = const [],
    this.myInvitations = const [],
    this.offline = false,
  });
  final HouseholdSummary? household;
  final List<HouseholdMember> members;
  final List<SentInvitation> sentInvitations;
  final List<MyInvitation> myInvitations;

  /// True when shown from the local cache because the server was unreachable.
  final bool offline;
}
