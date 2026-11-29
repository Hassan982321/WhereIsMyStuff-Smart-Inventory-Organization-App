import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/write_context.dart';
import '../../../core/database/app_database.dart';
import '../../../core/network/supabase_setup.dart';
import '../../../core/utils/ids.dart';

/// QR target kinds.
abstract final class QrTargets {
  static const home = 'home';
  static const room = 'room';
  static const location = 'location';
  static const item = 'item';
}

/// Result of scanning a code.
sealed class QrResolution {
  const QrResolution();
}

class QrFound extends QrResolution {
  const QrFound(this.targetType, this.targetId);
  final String targetType;
  final String targetId;
}

/// Not a WhereIsMyStuff code at all.
class QrInvalid extends QrResolution {
  const QrInvalid();
}

/// A valid-looking code that is revoked, deleted, or belongs to someone else.
/// Deliberately indistinguishable so nothing leaks about other users' data.
class QrUnavailable extends QrResolution {
  const QrUnavailable();
}

/// QR codes contain only `whereismystuff://app/q/<token>` — a random 128-bit
/// token. No names, ids or personal data are encoded.
class QrRepository {
  QrRepository(this.ctx);
  final WriteContext ctx;
  AppDatabase get db => ctx.db;

  static const scheme = 'whereismystuff';
  static final _tokenPattern = RegExp(r'^[A-Za-z0-9_-]{16,64}$');

  static String payloadFor(String token) => '$scheme://app/q/$token';

  /// Extracts the token from scanned text, or null if it isn't ours.
  static String? parseToken(String raw) {
    final uri = Uri.tryParse(raw.trim());
    if (uri == null || uri.scheme != scheme || uri.host != 'app') return null;
    final seg = uri.pathSegments;
    if (seg.length != 2 || seg.first != 'q') return null;
    final token = seg[1];
    return _tokenPattern.hasMatch(token) ? token : null;
  }

  /// Returns the active token for a target, creating one if needed.
  Future<String> tokenFor({required String targetType, required String targetId, String? homeId}) async {
    final existing = await (db.select(db.qrCodes)
          ..where((t) =>
              t.targetType.equals(targetType) & t.targetId.equals(targetId) & t.revokedAt.isNull() & t.deletedAt.isNull()))
        .getSingleOrNull();
    if (existing != null) return existing.token;
    return _create(targetType, targetId, homeId);
  }

  Future<String> _create(String targetType, String targetId, String? homeId) async {
    final id = newId();
    final token = newQrToken();
    final now = nowUtc();
    await db.transaction(() async {
      await db.into(db.qrCodes).insert(QrCodesCompanion.insert(
            id: id,
            token: token,
            targetType: targetType,
            targetId: targetId,
            homeId: Value(homeId),
            ownerId: ctx.userId,
            createdAt: now,
            updatedAt: now,
            clientUpdatedAt: now,
          ));
      await ctx.enqueue('qr_codes', id);
    });
    return token;
  }

  /// Revokes the current label (printed copies stop working) and issues a new one.
  Future<String> regenerate({required String targetType, required String targetId, String? homeId}) async {
    final now = nowUtc();
    final current = await (db.select(db.qrCodes)
          ..where((t) => t.targetType.equals(targetType) & t.targetId.equals(targetId) & t.revokedAt.isNull()))
        .get();
    await db.transaction(() async {
      for (final q in current) {
        await (db.update(db.qrCodes)..where((t) => t.id.equals(q.id)))
            .write(QrCodesCompanion(revokedAt: Value(now), updatedAt: Value(now), clientUpdatedAt: Value(now)));
        await ctx.enqueue('qr_codes', q.id);
      }
    });
    return _create(targetType, targetId, homeId);
  }

  /// Resolves scanned text to a target the current user can access.
  Future<QrResolution> resolve(String raw) async {
    final token = parseToken(raw);
    if (token == null) return const QrInvalid();
    final local = await (db.select(db.qrCodes)..where((t) => t.token.equals(token))).getSingleOrNull();
    if (local != null) {
      if (local.revokedAt != null || local.deletedAt != null) return const QrUnavailable();
      return await _targetExists(local.targetType, local.targetId)
          ? QrFound(local.targetType, local.targetId)
          : const QrUnavailable();
    }
    // Not synced yet (e.g. a household member's new label): ask the server,
    // which only returns codes the user is authorized to see (RLS).
    final client = ctx.syncEnabled ? supabaseOrNull : null;
    if (client == null) return const QrUnavailable();
    try {
      final rows = await client.rpc('resolve_qr', params: {'p_token': token}) as List<dynamic>;
      if (rows.isEmpty) return const QrUnavailable();
      final r = rows.first as Map<String, dynamic>;
      final type = r['target_type'] as String;
      final id = r['target_id'] as String;
      return await _targetExists(type, id) ? QrFound(type, id) : const QrUnavailable();
    } catch (_) {
      return const QrUnavailable();
    }
  }

  Future<bool> _targetExists(String type, String id) async {
    final table = switch (type) {
      QrTargets.home => 'homes',
      QrTargets.room => 'rooms',
      QrTargets.location => 'storage_locations',
      QrTargets.item => 'items',
      _ => null,
    };
    if (table == null) return false;
    final r = await db
        .customSelect('SELECT 1 FROM $table WHERE id = ? AND deleted_at IS NULL', variables: [Variable(id)])
        .getSingleOrNull();
    return r != null;
  }
}

final qrRepositoryProvider = Provider<QrRepository>((ref) => QrRepository(ref.watch(writeContextProvider)));
