import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/router/navigator_keys.dart';
import '../../../core/auth/session_controller.dart';
import '../../../core/database/app_database.dart';
import '../../../core/database/database_provider.dart';
import '../../../core/sync/guest_migration.dart';
import '../../../core/sync/sync_service.dart';
import '../../../core/widgets/app_feedback.dart';

/// After signing in, offers to move data created in guest mode on this device
/// into the account. Never overwrites existing account data.
///
/// The auth page is replaced by the home screen as soon as the session
/// changes, so this runs on the root navigator with the app-level container.
Future<void> offerGuestMigration(ProviderContainer container) async {
  // Let the redirect to home finish first.
  await Future<void>.delayed(const Duration(milliseconds: 600));
  final session = container.read(sessionProvider);
  if (!session.isSignedIn || session.userId == null) return;
  AppDatabase? guest;
  try {
    guest = AppDatabase.named('wims_guest');
    final count = await GuestMigration.hasGuestData(guest);
    final context = rootNavigatorKey.currentContext;
    if (count == 0 || context == null || !context.mounted) return;
    final ok = await ConfirmationDialog.show(
      context,
      title: 'Bring your items along?',
      message:
          'You have $count ${count == 1 ? 'item' : 'items'} saved on this device without an account. Move them into your account so they are backed up and synced?',
      confirmLabel: 'Move items',
      cancelLabel: 'Not now',
      icon: Icons.move_down_rounded,
    );
    if (!ok) return;
    final copied = await GuestMigration.migrate(guest: guest, account: container.read(databaseProvider), userId: session.userId!);
    await GuestMigration.wipe(guest);
    final ctx = rootNavigatorKey.currentContext;
    if (ctx != null && ctx.mounted) AppFeedback.success(ctx, 'Moved $copied records into your account');
    await container.read(syncProvider.notifier).syncNow();
  } catch (e) {
    final ctx = rootNavigatorKey.currentContext;
    if (ctx != null && ctx.mounted) AppFeedback.error(ctx, e);
  } finally {
    await guest?.close();
  }
}
