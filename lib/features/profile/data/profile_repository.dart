import 'dart:io';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/auth/auth_repository.dart';
import '../../../core/auth/session_controller.dart';
import '../../../core/data/write_context.dart';
import '../../../core/database/app_database.dart';
import '../../../core/errors/failure.dart';
import '../../../core/network/supabase_setup.dart';
import '../../../core/sync/guest_migration.dart';
import '../../../core/sync/sync_tables.dart';
import '../../../core/utils/ids.dart';

/// The signed-in user's profile row (display name, avatar) plus account
/// lifecycle operations.
class ProfileRepository {
  ProfileRepository(this.ctx, this.auth);
  final WriteContext ctx;
  final AuthRepository auth;
  AppDatabase get db => ctx.db;

  Stream<Profile?> watchMine() =>
      (db.select(db.profiles)..where((t) => t.id.equals(ctx.userId))).watchSingleOrNull();

  Future<void> _upsert({String? displayName, Value<String?> avatarPath = const Value.absent()}) async {
    final now = nowUtc();
    final existing = await (db.select(db.profiles)..where((t) => t.id.equals(ctx.userId))).getSingleOrNull();
    await db.transaction(() async {
      if (existing == null) {
        await db.into(db.profiles).insert(ProfilesCompanion.insert(
              id: ctx.userId,
              displayName: Value(displayName ?? ctx.actorName),
              avatarPath: avatarPath,
              createdAt: now,
              updatedAt: now,
              clientUpdatedAt: now,
            ));
      } else {
        await (db.update(db.profiles)..where((t) => t.id.equals(ctx.userId))).write(ProfilesCompanion(
          displayName: displayName == null ? const Value.absent() : Value(displayName),
          avatarPath: avatarPath,
          updatedAt: Value(now),
          clientUpdatedAt: Value(now),
        ));
      }
      await ctx.enqueue('profiles', ctx.userId);
    });
  }

  /// Updates the name in Supabase Auth metadata (when signed in) and locally.
  Future<void> updateDisplayName(String name) async {
    final n = name.trim();
    if (n.isEmpty) throw const AppException('Please enter your name.');
    if (n.length > 60) throw const AppException('Names can be at most 60 characters.');
    if (ctx.syncEnabled) await auth.updateDisplayName(n);
    await _upsert(displayName: n);
  }

  /// Uploads an avatar to the private `avatars` bucket and records its path.
  Future<void> setAvatar(String localPath) async {
    final client = supabaseOrNull;
    if (!ctx.syncEnabled || client == null) {
      throw const AppException('Profile photos need an account and an internet connection.');
    }
    final path = '${ctx.userId}/avatar.jpg';
    await client.storage.from(StorageBuckets.avatars).upload(
          path,
          File(localPath),
          fileOptions: const FileOptions(upsert: true, contentType: 'image/jpeg', cacheControl: '60'),
        );
    await _upsert(avatarPath: Value(path));
  }

  Future<void> removeAvatar() async {
    final client = supabaseOrNull;
    if (ctx.syncEnabled && client != null) {
      try {
        await client.storage.from(StorageBuckets.avatars).remove(['${ctx.userId}/avatar.jpg']);
      } catch (_) {
        // The file may already be gone; clearing the reference is what matters.
      }
    }
    await _upsert(avatarPath: const Value(null));
  }

  /// Deletes local data files for [databaseName] and stored media.
  static Future<void> deleteLocalFiles(String databaseName) async {
    final dir = await getApplicationDocumentsDirectory();
    for (final suffix in ['.sqlite', '.sqlite-wal', '.sqlite-shm', '.sqlite-journal']) {
      final f = File(p.join(dir.path, '$databaseName$suffix'));
      if (f.existsSync()) await f.delete();
    }
    for (final folder in ['images', 'documents']) {
      final d = Directory(p.join(dir.path, folder));
      if (d.existsSync()) await d.delete(recursive: true);
    }
  }
}

final profileRepositoryProvider = Provider<ProfileRepository>(
  (ref) => ProfileRepository(ref.watch(writeContextProvider), ref.watch(authRepositoryProvider)),
);

final myProfileProvider = StreamProvider<Profile?>((ref) => ref.watch(profileRepositoryProvider).watchMine());

/// Deletes the account (server-side function) or, for guests, every local
/// record, then signs out. Irreversible.
Future<void> deleteAccountEverywhere(Ref ref) async {
  final session = ref.read(sessionProvider);
  final db = ref.read(writeContextProvider).db;
  if (session.isSignedIn) {
    await ref.read(authRepositoryProvider).deleteAccount();
    await db.close();
    await ProfileRepository.deleteLocalFiles(session.databaseName);
    ref.read(sessionProvider.notifier).forceSignedOut();
  } else {
    await GuestMigration.wipe(db);
    final dir = await getApplicationDocumentsDirectory();
    for (final folder in ['images', 'documents']) {
      final d = Directory(p.join(dir.path, folder));
      if (d.existsSync()) await d.delete(recursive: true);
    }
    await ref.read(sessionProvider.notifier).leaveGuest();
  }
}

final accountDeletionProvider = Provider<Future<void> Function()>((ref) => () => deleteAccountEverywhere(ref));
