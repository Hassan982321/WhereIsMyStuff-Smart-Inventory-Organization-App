import 'package:flutter_test/flutter_test.dart';
import 'package:where_is_my_stuff/core/database/app_database.dart';
import 'package:where_is_my_stuff/features/locations/data/location_repository.dart';
import 'package:where_is_my_stuff/features/qr/data/qr_repository.dart';

import '../helpers/test_db.dart';

void main() {
  late AppDatabase db;
  late QrRepository qr;
  late LocationRepository locations;

  setUp(() {
    db = newTestDb();
    final ctx = testContext(db, sync: false);
    qr = QrRepository(ctx);
    locations = LocationRepository(ctx);
  });
  tearDown(() => db.close());

  test('payload format contains only the random token', () async {
    final home = await locations.ensureDefaultHome();
    final token = await qr.tokenFor(targetType: QrTargets.home, targetId: home, homeId: home);
    expect(token, matches(RegExp(r'^[A-Za-z0-9_-]{22}$')));
    final payload = QrRepository.payloadFor(token);
    expect(payload, 'whereismystuff://app/q/$token');
    expect(payload.contains(home), isFalse);
    expect(QrRepository.parseToken(payload), token);
  });

  test('parseToken rejects foreign and malformed codes', () {
    expect(QrRepository.parseToken('https://example.com/q/abc'), isNull);
    expect(QrRepository.parseToken('whereismystuff://app/q/'), isNull);
    expect(QrRepository.parseToken('whereismystuff://app/x/AAAAAAAAAAAAAAAAAAAAAA'), isNull);
    expect(QrRepository.parseToken('whereismystuff://app/q/bad token!'), isNull);
    expect(QrRepository.parseToken('hello world'), isNull);
  });

  test('tokenFor is stable until regenerated; old token is revoked', () async {
    final home = await locations.ensureDefaultHome();
    final room = await locations.createRoom(homeId: home, name: 'Garage');
    final t1 = await qr.tokenFor(targetType: QrTargets.room, targetId: room, homeId: home);
    final t2 = await qr.tokenFor(targetType: QrTargets.room, targetId: room, homeId: home);
    expect(t2, t1);

    final t3 = await qr.regenerate(targetType: QrTargets.room, targetId: room, homeId: home);
    expect(t3, isNot(t1));
    expect(await qr.resolve(QrRepository.payloadFor(t1)), isA<QrUnavailable>());
    final found = await qr.resolve(QrRepository.payloadFor(t3));
    expect(found, isA<QrFound>());
    expect((found as QrFound).targetId, room);
    expect(found.targetType, QrTargets.room);
  });

  test('resolve: invalid, unknown and deleted targets', () async {
    expect(await qr.resolve('not a code'), isA<QrInvalid>());
    expect(await qr.resolve(QrRepository.payloadFor('AAAAAAAAAAAAAAAAAAAAAA')), isA<QrUnavailable>());

    final home = await locations.ensureDefaultHome();
    final room = await locations.createRoom(homeId: home, name: 'Attic');
    final box = await locations.createSpot(roomId: room, name: 'Box', kind: 'box');
    final token = await qr.tokenFor(targetType: QrTargets.location, targetId: box, homeId: home);
    expect(await qr.resolve(QrRepository.payloadFor(token)), isA<QrFound>());

    await locations.delete(spotId: box, resolution: const LeaveItemsUnassigned());
    expect(await qr.resolve(QrRepository.payloadFor(token)), isA<QrUnavailable>());
  });
}
