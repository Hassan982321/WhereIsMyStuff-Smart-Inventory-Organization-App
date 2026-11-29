import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:drift/drift.dart';
import 'package:path/path.dart' as p;

import '../../../core/data/write_context.dart';
import '../../../core/database/app_database.dart';
import '../../../core/errors/failure.dart';
import '../../../core/sync/sync_tables.dart';
import '../../../core/utils/ids.dart';

const backupFormat = 'wims-backup';
const backupVersion = 1;

/// Columns that identify the record owner (re-owned when restoring into
/// another account).
const _ownerColumns = ['owner_id', 'user_id', 'actor_id', 'created_by', 'updated_by'];

/// Builds the backup JSON. Files referenced by rows are returned separately
/// (`files` maps archive path → local path).
Future<({Map<String, dynamic> json, Map<String, String> files})> buildBackup(AppDatabase db, {required String userId}) async {
  final tables = <String, List<Map<String, Object?>>>{};
  final files = <String, String>{};
  for (final t in syncTables) {
    final rows = await db.customSelect('SELECT * FROM ${t.name}').get();
    final out = <Map<String, Object?>>[];
    for (final r in rows) {
      final data = Map<String, Object?>.from(r.data);
      if (t.name == 'categories' && data['owner_id'] == null) continue; // built-in
      final upload = t.upload;
      if (upload != null) {
        final local = data[upload.localPathColumn] as String?;
        if (local != null && File(local).existsSync()) {
          final name = 'files/${t.name}/${data['id']}${p.extension(local)}';
          files[name] = local;
          data['_file'] = name;
        }
      }
      for (final c in t.localOnlyColumns) {
        data.remove(c);
      }
      out.add(data);
    }
    tables[t.name] = out;
  }
  return (
    json: {
      'format': backupFormat,
      'version': backupVersion,
      'exported_at': nowUtc().toIso8601String(),
      'user_id': userId,
      'tables': tables,
    },
    files: files,
  );
}

/// Creates the complete backup ZIP (backup.json + files/…).
Future<List<int>> createBackupZip(AppDatabase db, {required String userId}) async {
  final b = await buildBackup(db, userId: userId);
  final archive = Archive();
  archive.addFile(ArchiveFile.string('backup.json', const JsonEncoder.withIndent(' ').convert(b.json)));
  for (final e in b.files.entries) {
    final bytes = await File(e.value).readAsBytes();
    archive.addFile(ArchiveFile.bytes(e.key, bytes));
  }
  final zip = ZipEncoder().encode(archive);
  return zip;
}

class BackupContents {
  BackupContents({required this.json, required this.files});
  final Map<String, dynamic> json;
  final Map<String, List<int>> files;

  Map<String, dynamic> get tables => (json['tables'] as Map).cast<String, dynamic>();
  DateTime? get exportedAt => DateTime.tryParse('${json['exported_at']}');
  String? get userId => json['user_id'] as String?;

  /// Row count per table (only non-empty tables).
  Map<String, int> get counts => {
        for (final e in tables.entries)
          if ((e.value as List).isNotEmpty) e.key: (e.value as List).length,
      };
}

/// Validates and reads a backup ZIP.
BackupContents parseBackupZip(List<int> bytes) {
  final Archive archive;
  try {
    archive = ZipDecoder().decodeBytes(bytes);
  } catch (_) {
    throw const AppException('This file isn’t a valid WhereIsMyStuff backup.');
  }
  final jsonFile = archive.findFile('backup.json');
  if (jsonFile == null) throw const AppException('This ZIP doesn’t contain a WhereIsMyStuff backup.');
  return parseBackupJson(utf8.decode(jsonFile.content), {
    for (final f in archive.files)
      if (f.isFile && f.name != 'backup.json') f.name: f.content,
  });
}

BackupContents parseBackupJson(String text, Map<String, List<int>> files) {
  final Object? decoded;
  try {
    decoded = jsonDecode(text);
  } catch (_) {
    throw const AppException('The backup data is damaged.');
  }
  if (decoded is! Map || decoded['format'] != backupFormat || decoded['tables'] is! Map) {
    throw const AppException('This file isn’t a valid WhereIsMyStuff backup.');
  }
  final version = decoded['version'];
  if (version is! int || version > backupVersion) {
    throw const AppException('This backup was made by a newer version of the app. Please update first.');
  }
  return BackupContents(json: decoded.cast<String, dynamic>(), files: files);
}

class RestoreReport {
  const RestoreReport({required this.inserted, required this.replaced, required this.skipped, required this.files});
  final int inserted;
  final int replaced;
  final int skipped;
  final int files;

  @override
  String toString() => 'inserted=$inserted replaced=$replaced skipped=$skipped files=$files';
}

/// Restores rows in one transaction. Existing data is never deleted:
/// * merge (default): only rows whose id doesn't exist are added.
/// * replace: rows with the same id are overwritten; all others untouched.
/// Files are written to [filesDir] and every restored row is queued for sync.
Future<RestoreReport> restoreBackup(
  WriteContext ctx,
  BackupContents contents, {
  required bool replace,
  required String filesDir,
}) async {
  final db = ctx.db;
  var inserted = 0, replaced = 0, skipped = 0, fileCount = 0;
  final sourceUser = contents.userId;
  await db.transaction(() async {
    for (final t in syncTables) {
      final rows = contents.tables[t.name];
      if (rows is! List || rows.isEmpty) continue;
      final columns = (await db.customSelect('PRAGMA table_info(${t.name})').get()).map((r) => r.data['name'] as String).toSet();
      for (final raw in rows.whereType<Map>()) {
        final data = raw.cast<String, Object?>();
        final id = data['id'];
        if (id is! String || id.isEmpty) continue;
        if (t.name == 'categories' && data['owner_id'] == null) continue;
        final exists = await db.customSelect('SELECT 1 FROM ${t.name} WHERE id = ?', variables: [Variable(id)]).getSingleOrNull() != null;
        if (exists && !replace) {
          skipped++;
          continue;
        }
        final row = <String, Object?>{};
        for (final e in data.entries) {
          if (columns.contains(e.key) && !t.localOnlyColumns.contains(e.key)) row[e.key] = e.value;
        }
        for (final c in _ownerColumns) {
          if (row[c] != null && (row[c] == sourceUser || row[c] == guestUserId)) row[c] = ctx.userId;
        }
        if (t.name == 'profiles') {
          if (id != ctx.userId) continue;
        }
        var hasFile = false;
        final fileName = data['_file'];
        final upload = t.upload;
        if (upload != null && fileName is String && contents.files.containsKey(fileName)) {
          final dir = Directory(filesDir);
          if (!dir.existsSync()) dir.createSync(recursive: true);
          final target = p.join(filesDir, '${newId()}${p.extension(fileName)}');
          await File(target).writeAsBytes(contents.files[fileName]!);
          row[upload.localPathColumn] = target;
          hasFile = true;
          fileCount++;
        }
        final cols = row.keys.toList();
        final values = cols.map((c) => row[c]).toList();
        final placeholders = List.filled(cols.length, '?').join(', ');
        final updates = cols.where((c) => c != 'id').map((c) => '$c = excluded.$c').join(', ');
        await db.customStatement(
          'INSERT INTO ${t.name} (${cols.join(', ')}) VALUES ($placeholders) ON CONFLICT (id) DO UPDATE SET $updates',
          values,
        );
        exists ? replaced++ : inserted++;
        await ctx.enqueue(t.name, id);
        if (hasFile) await ctx.enqueue(t.name, id, op: 'upload');
      }
    }
  });
  // Notify streams of every restored table.
  db.notifyUpdates({for (final t in db.allTables) TableUpdate.onTable(t)});
  return RestoreReport(inserted: inserted, replaced: replaced, skipped: skipped, files: fileCount);
}
