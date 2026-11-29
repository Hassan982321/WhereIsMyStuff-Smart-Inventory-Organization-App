import 'dart:convert';
import 'dart:math';

import 'package:uuid/uuid.dart';

const _uuid = Uuid();
final _secure = Random.secure();

/// New client-side UUID v4 (used as primary key for every record).
String newId() => _uuid.v4();

/// Current time in UTC (all stored timestamps are UTC).
DateTime nowUtc() => DateTime.now().toUtc();

/// Non-guessable QR token: 16 random bytes (128 bits) as base64url, no padding.
String newQrToken() {
  final bytes = List<int>.generate(16, (_) => _secure.nextInt(256));
  return base64Url.encode(bytes).replaceAll('=', '');
}

/// Owner id used for local data in guest mode (never synced).
const guestUserId = '00000000-0000-0000-0000-000000000000';
