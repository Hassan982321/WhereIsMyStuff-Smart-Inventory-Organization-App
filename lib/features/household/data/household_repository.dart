import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/auth/session_controller.dart';
import '../../../core/database/app_database.dart';
import '../../../core/database/database_provider.dart';
import '../../../core/errors/failure.dart';
import '../../../core/network/supabase_setup.dart';
import '../domain/household_models.dart';

/// Household management through Supabase RPCs (authorization is enforced in
/// the database). The roster is cached locally for offline display.
class HouseholdRepository {
  HouseholdRepository(this.db, this.userId);
  final AppDatabase db;
  final String userId;

  SupabaseClient get _c {
    final c = supabaseOrNull;
    if (c == null) throw const AppException('Household sharing needs cloud sync to be configured.');
    return c;
  }

  List<Map<String, dynamic>> _rows(dynamic r) => r is List ? r.cast<Map<String, dynamic>>() : const [];
  DateTime? _date(Object? v) => v == null ? null : DateTime.tryParse('$v');

  Future<HouseholdState> load() async {
    try {
      final mine = _rows(await _c.rpc('my_households'));
      final invites = _rows(await _c.rpc('my_invitations'))
          .map((r) => MyInvitation(
                id: r['id'] as String,
                householdId: r['household_id'] as String,
                householdName: (r['household_name'] as String?) ?? 'Household',
                role: HouseholdRole.parse(r['role'] as String?),
                invitedByName: r['invited_by_name'] as String?,
                expiresAt: _date(r['expires_at']),
              ))
          .toList();
      if (mine.isEmpty) {
        await db.delete(db.householdCache).go();
        return HouseholdState(myInvitations: invites);
      }
      final h = HouseholdSummary(
        id: mine.first['household_id'] as String,
        name: (mine.first['name'] as String?) ?? 'Household',
        role: HouseholdRole.parse(mine.first['role'] as String?),
      );
      final members = _rows(await _c.rpc('household_roster', params: {'p_household': h.id}))
          .map((r) => HouseholdMember(
                userId: r['user_id'] as String,
                displayName: ((r['display_name'] as String?)?.trim().isNotEmpty ?? false)
                    ? r['display_name'] as String
                    : ((r['email'] as String?)?.split('@').first ?? 'Member'),
                email: r['email'] as String?,
                role: HouseholdRole.parse(r['role'] as String?),
                joinedAt: _date(r['joined_at']),
              ))
          .toList()
        ..sort((a, b) => a.role.index != b.role.index ? a.role.index.compareTo(b.role.index) : a.displayName.compareTo(b.displayName));
      var sent = <SentInvitation>[];
      if (HouseholdPermissions.canInvite(h.role)) {
        sent = _rows(await _c.rpc('household_invitations_list', params: {'p_household': h.id}))
            .map((r) => SentInvitation(
                  id: r['id'] as String,
                  email: r['email'] as String,
                  role: HouseholdRole.parse(r['role'] as String?),
                  status: InvitationStatus.parse(r['status'] as String?),
                  expiresAt: _date(r['expires_at']),
                  createdAt: _date(r['created_at']),
                  respondedAt: _date(r['responded_at']),
                  lastSentAt: _date(r['last_sent_at']),
                  sendCount: (r['send_count'] as num?)?.toInt() ?? 1,
                  invitedByName: r['invited_by_name'] as String?,
                ))
            .toList();
        // Keep only the latest invitation per email (re-issued ones replace older rows).
        final seen = <String>{};
        sent = [for (final i in sent) if (seen.add(i.email)) i];
      }
      await _cache(h, members);
      return HouseholdState(household: h, members: members, sentInvitations: sent, myInvitations: invites);
    } on AppException {
      rethrow;
    } catch (_) {
      final cached = await cached_();
      if (cached != null) return cached;
      rethrow;
    }
  }

  Future<void> _cache(HouseholdSummary h, List<HouseholdMember> members) async {
    await db.transaction(() async {
      await db.delete(db.householdCache).go();
      for (final m in members) {
        await db.into(db.householdCache).insert(HouseholdCacheCompanion.insert(
              householdId: h.id,
              userId: m.userId,
              householdName: h.name,
              role: m.role.name,
              displayName: Value(m.displayName),
              email: Value(m.email),
            ));
      }
    });
  }

  /// Last known household (offline).
  Future<HouseholdState?> cached_() async {
    final rows = await db.select(db.householdCache).get();
    if (rows.isEmpty) return null;
    final me = rows.where((r) => r.userId == userId).firstOrNull;
    return HouseholdState(
      household: HouseholdSummary(id: rows.first.householdId, name: rows.first.householdName, role: HouseholdRole.parse(me?.role)),
      members: rows
          .map((r) => HouseholdMember(
                userId: r.userId,
                displayName: r.displayName ?? r.email ?? 'Member',
                email: r.email,
                role: HouseholdRole.parse(r.role),
              ))
          .toList(),
      offline: true,
    );
  }

  Future<String> create(String name) async {
    final n = name.trim();
    if (n.isEmpty) throw const AppException('Please name your household.');
    if (n.length > 60) throw const AppException('Names can be at most 60 characters.');
    return await _c.rpc('create_household', params: {'p_name': n}) as String;
  }

  Future<void> invite(String householdId, String email, HouseholdRole role) =>
      _c.rpc('invite_member', params: {'p_household': householdId, 'p_email': email.trim().toLowerCase(), 'p_role': role.name});

  Future<void> accept(String invitationId) => _c.rpc('accept_invitation', params: {'p_invitation': invitationId});
  Future<void> decline(String invitationId) => _c.rpc('decline_invitation', params: {'p_invitation': invitationId});
  Future<void> revoke(String invitationId) => _c.rpc('revoke_invitation', params: {'p_invitation': invitationId});
  Future<void> resend(String invitationId) => _c.rpc('resend_invitation', params: {'p_invitation': invitationId});

  Future<void> rename(String householdId, String name) async {
    final n = name.trim();
    if (n.isEmpty || n.length > 60) throw const AppException('Use 1–60 characters.');
    await _c.from('households').update({'name': n, 'updated_at': DateTime.now().toUtc().toIso8601String()}).eq('id', householdId);
  }

  Future<void> setRole(String householdId, String user, HouseholdRole role) =>
      _c.rpc('set_member_role', params: {'p_household': householdId, 'p_user': user, 'p_role': role.name});

  Future<void> remove(String householdId, String user) =>
      _c.rpc('remove_member', params: {'p_household': householdId, 'p_user': user});

  Future<void> leave(String householdId) async {
    await _c.rpc('leave_household', params: {'p_household': householdId});
    await db.delete(db.householdCache).go();
  }

  Future<void> transfer(String householdId, String user) =>
      _c.rpc('transfer_ownership', params: {'p_household': householdId, 'p_user': user});

  Future<void> deleteHousehold(String householdId) async {
    await _c.rpc('delete_household', params: {'p_household': householdId});
    await db.delete(db.householdCache).go();
  }

  /// Shares a home with the household, or makes it private again (null).
  Future<void> shareHome(String homeId, String? householdId) =>
      _c.rpc('share_home', params: {'p_home': homeId, 'p_household': householdId});
}

final householdRepositoryProvider = Provider<HouseholdRepository>(
  (ref) => HouseholdRepository(ref.watch(databaseProvider), ref.watch(sessionProvider.select((s) => s.ownerId))),
);

final householdProvider = FutureProvider.autoDispose<HouseholdState>((ref) {
  final session = ref.watch(sessionProvider);
  if (!session.isSignedIn || supabaseOrNull == null) return const HouseholdState();
  return ref.watch(householdRepositoryProvider).load();
});
