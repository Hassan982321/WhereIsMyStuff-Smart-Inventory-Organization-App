import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../network/supabase_setup.dart';

/// Creates and caches short-lived signed URLs for private Storage objects.
/// Buckets are private; URLs expire after one hour.
class RemoteFiles {
  final _cache = <String, (String, DateTime)>{};

  Future<String?> signedUrl(String bucket, String path) async {
    final key = '$bucket/$path';
    final hit = _cache[key];
    if (hit != null && hit.$2.isAfter(DateTime.now())) return hit.$1;
    final client = supabaseOrNull;
    if (client == null || client.auth.currentUser == null) return null;
    try {
      final url = await client.storage.from(bucket).createSignedUrl(path, 3600);
      _cache[key] = (url, DateTime.now().add(const Duration(minutes: 55)));
      return url;
    } catch (_) {
      return null;
    }
  }
}

final remoteFilesProvider = Provider<RemoteFiles>((ref) => RemoteFiles());
