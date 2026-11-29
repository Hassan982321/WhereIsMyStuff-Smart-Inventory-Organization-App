import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:where_is_my_stuff/core/database/app_database.dart';
import 'package:where_is_my_stuff/core/services/image_service.dart';
import 'package:where_is_my_stuff/features/documents/data/document_repository.dart';

import '../helpers/test_db.dart';

void main() {
  late AppDatabase db;
  late DocumentRepository repo;
  late Directory tmp;

  setUp(() async {
    db = newTestDb();
    repo = DocumentRepository(testContext(db), ImageService());
    tmp = await Directory.systemTemp.createTemp('wims_docs_');
  });
  tearDown(() async {
    await db.close();
    if (tmp.existsSync()) await tmp.delete(recursive: true);
  });

  test('lastFour keeps only the last 4 characters', () {
    expect(lastFour('AB 1234 5678'), '5678');
    expect(lastFour('12'), '12');
    expect(lastFour('   '), isNull);
    expect(lastFour(null), isNull);
  });

  test('the full document number is never stored', () async {
    final id = await repo.save(title: 'Passport', docType: 'passport', number: 'X99887766');
    final d = (await repo.byId(id))!;
    expect(d.numberHint, '7766');
    final raw = await db.customSelect('SELECT * FROM documents').get();
    expect(raw.single.data.values.whereType<String>().any((v) => v.contains('X998877')), isFalse);
    // Editing without a new number keeps the hint.
    await repo.save(id: id, title: 'Passport (renewed)', docType: 'passport');
    expect((await repo.byId(id))!.numberHint, '7766');
  });

  test('a new file sets storage path, mime type and queues an upload', () async {
    final f = File('${tmp.path}/scan.pdf')..writeAsBytesSync([1, 2, 3]);
    final id = await repo.save(title: 'Degree', docType: 'certificate', newFilePath: f.path, expiresOn: DateTime.utc(2030));
    final d = (await repo.byId(id))!;
    expect(d.localPath, f.path);
    expect(d.storagePath, startsWith('$id/'));
    expect(d.storagePath, endsWith('.pdf'));
    expect(d.mimeType, 'application/pdf');
    final ops = (await db.select(db.syncOutbox).get()).where((o) => o.rowId == id).map((o) => o.op).toSet();
    expect(ops, {'upsert', 'upload'});
  });

  test('expiry before issue date is rejected', () {
    expect(() => repo.save(title: 'ID', docType: 'id_card', issuedOn: DateTime(2026), expiresOn: DateTime(2025)), throwsA(isA<Exception>()));
  });

  test('delete soft-deletes and removes the local file', () async {
    final f = File('${tmp.path}/photo.jpg')..writeAsBytesSync([9]);
    final id = await repo.save(title: 'Receipt', docType: 'receipt', newFilePath: f.path);
    await repo.delete(id);
    expect((await repo.byId(id))!.deletedAt, isNotNull);
    expect(f.existsSync(), isFalse);
    expect(await repo.watchAll().first, isEmpty);
  });
}
