import 'dart:ffi';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:sqlite3/open.dart';
import 'package:where_is_my_stuff/core/data/write_context.dart';
import 'package:where_is_my_stuff/core/database/app_database.dart';

bool _configured = false;

/// Host tests need a native SQLite. On Windows we use the system's
/// winsqlite3.dll (ships with Windows 10+), elsewhere the default library.
void configureTestSqlite() {
  if (_configured) return;
  _configured = true;
  if (Platform.isWindows) {
    open.overrideFor(OperatingSystem.windows, () => DynamicLibrary.open('winsqlite3.dll'));
  }
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
}

/// Fresh in-memory database with built-in categories seeded.
AppDatabase newTestDb() {
  configureTestSqlite();
  return AppDatabase(NativeDatabase.memory());
}

const testUserId = '11111111-1111-4111-8111-111111111111';

WriteContext testContext(AppDatabase db, {bool sync = true, String userId = testUserId, String name = 'Tester'}) =>
    WriteContext(db: db, userId: userId, actorName: name, syncEnabled: sync);
