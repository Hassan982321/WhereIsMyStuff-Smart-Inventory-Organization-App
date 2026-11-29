import 'package:flutter_test/flutter_test.dart';
import 'package:where_is_my_stuff/features/household/domain/household_models.dart';

void main() {
  const owner = HouseholdRole.owner;
  const admin = HouseholdRole.admin;
  const member = HouseholdRole.member;
  const viewer = HouseholdRole.viewer;

  test('parse falls back to the least privileged role (viewer)', () {
    expect(HouseholdRole.parse('owner'), owner);
    expect(HouseholdRole.parse('admin'), admin);
    expect(HouseholdRole.parse('member'), member);
    expect(HouseholdRole.parse('viewer'), viewer);
    expect(HouseholdRole.parse('weird'), viewer);
    expect(HouseholdRole.parse(null), viewer);
  });

  test('viewer is read-only', () {
    expect(HouseholdPermissions.canEditItems(viewer), isFalse);
    expect(HouseholdPermissions.canEditItems(member), isTrue);
    expect(HouseholdPermissions.canInvite(viewer), isFalse);
    expect(HouseholdPermissions.canShareHomes(viewer), isFalse);
    expect(HouseholdPermissions.canChangeRole(viewer, member, isSelf: false), isFalse);
    expect(HouseholdPermissions.canLeave(viewer), isTrue);
  });

  test('who may invite which roles', () {
    expect(HouseholdPermissions.invitableRoles(owner), containsAll([admin, member, viewer]));
    expect(HouseholdPermissions.invitableRoles(admin), [member, viewer]);
    expect(HouseholdPermissions.invitableRoles(member), isEmpty);
    expect(HouseholdPermissions.canManageInvitation(admin, admin), isFalse);
    expect(HouseholdPermissions.canManageInvitation(admin, viewer), isTrue);
    expect(HouseholdPermissions.canManageInvitation(owner, admin), isTrue);
  });

  test('assignable roles', () {
    expect(HouseholdPermissions.assignableRoles(owner, viewer, isSelf: false), [admin, member]);
    expect(HouseholdPermissions.assignableRoles(admin, viewer, isSelf: false), [member]);
    expect(HouseholdPermissions.assignableRoles(admin, admin, isSelf: false), isEmpty);
    expect(HouseholdPermissions.assignableRoles(owner, owner, isSelf: false), isEmpty);
    expect(HouseholdPermissions.canRemove(admin, viewer, isSelf: false), isTrue);
  });

  test('invitation statuses', () {
    expect(InvitationStatus.parse('expired'), InvitationStatus.expired);
    expect(InvitationStatus.parse('revoked').label, 'Cancelled');
    expect(InvitationStatus.pending.canCancel, isTrue);
    expect(InvitationStatus.declined.canCancel, isFalse);
    expect(InvitationStatus.declined.canResend, isTrue);
    expect(InvitationStatus.accepted.canResend, isFalse);
  });

  test('only owners and admins invite and share homes', () {
    expect(HouseholdPermissions.canInvite(owner), isTrue);
    expect(HouseholdPermissions.canInvite(admin), isTrue);
    expect(HouseholdPermissions.canInvite(member), isFalse);
    expect(HouseholdPermissions.canShareHomes(member), isFalse);
  });

  test('removal rules', () {
    expect(HouseholdPermissions.canRemove(owner, admin, isSelf: false), isTrue);
    expect(HouseholdPermissions.canRemove(owner, member, isSelf: false), isTrue);
    expect(HouseholdPermissions.canRemove(admin, member, isSelf: false), isTrue);
    expect(HouseholdPermissions.canRemove(admin, admin, isSelf: false), isFalse);
    expect(HouseholdPermissions.canRemove(admin, owner, isSelf: false), isFalse);
    expect(HouseholdPermissions.canRemove(member, member, isSelf: false), isFalse);
    expect(HouseholdPermissions.canRemove(owner, owner, isSelf: true), isFalse);
  });

  test('role changes never touch the owner or yourself', () {
    expect(HouseholdPermissions.canChangeRole(owner, member, isSelf: false), isTrue);
    expect(HouseholdPermissions.canChangeRole(admin, member, isSelf: false), isTrue);
    expect(HouseholdPermissions.canChangeRole(admin, owner, isSelf: false), isFalse);
    expect(HouseholdPermissions.canChangeRole(member, member, isSelf: false), isFalse);
    expect(HouseholdPermissions.canChangeRole(admin, admin, isSelf: true), isFalse);
  });

  test('owner must transfer before leaving; only owner deletes', () {
    expect(HouseholdPermissions.canLeave(owner), isFalse);
    expect(HouseholdPermissions.canLeave(admin), isTrue);
    expect(HouseholdPermissions.canDeleteHousehold(owner), isTrue);
    expect(HouseholdPermissions.canDeleteHousehold(admin), isFalse);
    expect(HouseholdPermissions.canTransferOwnership(admin), isFalse);
  });
}
