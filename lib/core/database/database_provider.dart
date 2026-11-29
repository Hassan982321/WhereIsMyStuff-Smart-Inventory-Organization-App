import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/session_controller.dart';
import 'app_database.dart';

/// The local database for the current session (guest or account).
/// Re-created automatically when the user signs in/out.
final databaseProvider = Provider<AppDatabase>((ref) {
  final name = ref.watch(sessionProvider.select((s) => s.databaseName));
  final db = AppDatabase.named(name);
  ref.onDispose(db.close);
  return db;
});
