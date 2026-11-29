import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../../core/data/write_context.dart';
import '../../../core/database/app_database.dart';
import '../../../core/errors/failure.dart';
import '../../../core/services/image_service.dart';
import '../../../core/utils/ids.dart';

abstract final class DocTypes {
  static const all = ['passport', 'id_card', 'certificate', 'receipt', 'warranty', 'insurance', 'other'];
  static String label(String t) => switch (t) {
        'passport' => 'Passport',
        'id_card' => 'ID card',
        'certificate' => 'Certificate',
        'receipt' => 'Receipt',
        'warranty' => 'Warranty',
        'insurance' => 'Insurance',
        _ => 'Other',
      };
}

/// Keeps only the last 4 characters of a document number (never the full one).
String? lastFour(String? raw) {
  if (raw == null) return null;
  final cleaned = raw.replaceAll(RegExp(r'\s'), '');
  if (cleaned.isEmpty) return null;
  return cleaned.length <= 4 ? cleaned : cleaned.substring(cleaned.length - 4);
}

String mimeForPath(String path) {
  final ext = p.extension(path).toLowerCase();
  return switch (ext) {
    '.pdf' => 'application/pdf',
    '.png' => 'image/png',
    '.webp' => 'image/webp',
    _ => 'image/jpeg',
  };
}

class DocumentRepository {
  DocumentRepository(this.ctx, this.files);
  final WriteContext ctx;
  final ImageService files;
  AppDatabase get db => ctx.db;

  Stream<List<VaultDocument>> watchAll() => (db.select(db.documents)
        ..where((t) => t.deletedAt.isNull())
        ..orderBy([(t) => OrderingTerm.asc(t.title)]))
      .watch();

  Stream<VaultDocument?> watchOne(String id) =>
      (db.select(db.documents)..where((t) => t.id.equals(id) & t.deletedAt.isNull())).watchSingleOrNull();

  Future<VaultDocument?> byId(String id) => (db.select(db.documents)..where((t) => t.id.equals(id))).getSingleOrNull();

  /// [newFilePath] is a file already stored privately (see ImageService).
  Future<String> save({
    String? id,
    required String title,
    required String docType,
    String? number,
    bool keepExistingNumber = true,
    DateTime? issuedOn,
    DateTime? expiresOn,
    String? itemId,
    String? newFilePath,
    bool removeFile = false,
    String? notes,
  }) async {
    final t = title.trim();
    if (t.isEmpty) throw const AppException('Please enter a title.');
    if (issuedOn != null && expiresOn != null && expiresOn.isBefore(issuedOn)) {
      throw const AppException('The expiry date can’t be before the issue date.');
    }
    final existing = id == null ? null : await byId(id);
    final did = id ?? newId();
    final now = nowUtc();
    var localPath = existing?.localPath;
    var storagePath = existing?.storagePath;
    var mime = existing?.mimeType;
    final oldLocal = existing?.localPath;
    if (removeFile || newFilePath != null) {
      localPath = null;
      storagePath = null;
      mime = null;
    }
    if (newFilePath != null) {
      localPath = newFilePath;
      storagePath = '$did/${newId()}${p.extension(newFilePath).toLowerCase()}';
      mime = mimeForPath(newFilePath);
    }
    final hint = (number != null && number.trim().isNotEmpty) ? lastFour(number) : (keepExistingNumber ? existing?.numberHint : null);
    await db.transaction(() async {
      await db.into(db.documents).insertOnConflictUpdate(DocumentsCompanion(
            id: Value(did),
            ownerId: Value(existing?.ownerId ?? ctx.userId),
            title: Value(t),
            docType: Value(docType),
            numberHint: Value(hint),
            issuedOn: Value(issuedOn),
            expiresOn: Value(expiresOn),
            itemId: Value(itemId),
            storagePath: Value(storagePath),
            localPath: Value(localPath),
            mimeType: Value(mime),
            notes: Value(notes?.trim().isEmpty ?? true ? null : notes!.trim()),
            createdAt: Value(existing?.createdAt ?? now),
            updatedAt: Value(now),
            clientUpdatedAt: Value(now),
          ));
      await ctx.enqueue('documents', did);
      if (newFilePath != null) await ctx.enqueue('documents', did, op: 'upload');
    });
    if ((newFilePath != null || removeFile) && oldLocal != null && oldLocal != newFilePath) {
      await files.deleteFile(oldLocal);
    }
    return did;
  }

  Future<void> delete(String id) async {
    final doc = await byId(id);
    if (doc == null) return;
    final ts = nowUtc();
    await db.transaction(() async {
      await (db.update(db.documents)..where((t) => t.id.equals(id))).write(DocumentsCompanion(
        deletedAt: Value(ts),
        localPath: const Value(null),
        updatedAt: Value(ts),
        clientUpdatedAt: Value(ts),
      ));
      await ctx.enqueue('documents', id);
    });
    await files.deleteFile(doc.localPath);
  }
}

final documentRepositoryProvider =
    Provider<DocumentRepository>((ref) => DocumentRepository(ref.watch(writeContextProvider), ref.watch(imageServiceProvider)));
final documentsProvider = StreamProvider<List<VaultDocument>>((ref) => ref.watch(documentRepositoryProvider).watchAll());
final documentProvider =
    StreamProvider.family<VaultDocument?, String>((ref, id) => ref.watch(documentRepositoryProvider).watchOne(id));
