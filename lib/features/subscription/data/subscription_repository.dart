import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/auth/session_controller.dart';
import '../../../core/errors/failure.dart';
import '../../../core/network/supabase_setup.dart';
import '../../../core/utils/ids.dart';
import '../domain/subscription_models.dart';

/// Subscription, payment requests and the admin review — all server side.
/// Premium is never decided by the app: the status always comes from
/// `my_subscription()`, and only an admin's approval writes it.
class SubscriptionRepository {
  SubscriptionRepository({FlutterSecureStorage? storage}) : _storage = storage ?? const FlutterSecureStorage();
  final FlutterSecureStorage _storage;

  static const _cacheKey = 'wims_subscription_v1';
  static const proofsBucket = 'payment-proofs';

  SupabaseClient get _c {
    final c = supabaseOrNull;
    if (c == null) throw const AppException('Premium needs an account and cloud sync.');
    return c;
  }

  String get _uid {
    final id = _c.auth.currentUser?.id;
    if (id == null) throw const AppException('Please sign in to manage Premium.');
    return id;
  }

  DateTime? _d(Object? v) => v == null ? null : DateTime.tryParse('$v')?.toLocal();

  Future<SubscriptionStatus> fetch() async {
    final rows = await _c.rpc('my_subscription') as List<dynamic>;
    if (rows.isEmpty) return SubscriptionStatus.free;
    final r = rows.first as Map<String, dynamic>;
    final status = SubscriptionStatus(
      isPremium: r['is_premium'] == true,
      startedAt: _d(r['started_at']),
      expiresAt: _d(r['expires_at']),
      serverTime: _d(r['server_time']),
      checkedAt: DateTime.now(),
      pendingRequestId: r['pending_request_id'] as String?,
      lastRequestStatus: r['last_request_status'] == null
          ? null
          : PaymentStatus.parse(r['last_request_status'] as String?),
      lastRequestNote: r['last_request_note'] as String?,
    );
    await _storage.write(key: _cacheKey, value: jsonEncode(status.toJson(_uid)));
    return status;
  }

  /// Last server answer, kept in encrypted storage (Android Keystore / iOS
  /// Keychain) for offline use. See [SubscriptionStatus.fromCacheJson].
  Future<SubscriptionStatus> cached(String userId) async {
    try {
      final raw = await _storage.read(key: _cacheKey);
      if (raw == null) return SubscriptionStatus.free;
      return SubscriptionStatus.fromCacheJson(jsonDecode(raw) as Map<String, dynamic>, userId, DateTime.now());
    } catch (_) {
      return SubscriptionStatus.free;
    }
  }

  Future<void> clearCache() => _storage.delete(key: _cacheKey);

  Future<List<PaymentRequest>> myRequests() async {
    final rows = await _c.rpc('my_payment_requests') as List<dynamic>;
    return rows.map((r) => PaymentRequest.fromRow(r as Map<String, dynamic>)).toList();
  }

  /// Uploads the screenshot to the user's private folder and files the request.
  Future<void> submit({required PaymentMethod method, required String reference, required File screenshot}) async {
    final uid = _uid;
    final bytes =
        await FlutterImageCompress.compressWithFile(screenshot.path, minWidth: 1600, minHeight: 1600, quality: 80) ??
        await screenshot.readAsBytes();
    if (bytes.length > 5 * 1024 * 1024) throw const AppException('The screenshot is too large (max 5 MB).');
    final path = '$uid/${newId()}.jpg';
    await _c.storage
        .from(proofsBucket)
        .uploadBinary(path, bytes, fileOptions: const FileOptions(contentType: 'image/jpeg'));
    try {
      await _c.rpc(
        'submit_payment_request',
        params: {'p_method': method.name, 'p_reference': reference.trim(), 'p_screenshot_path': path},
      );
    } catch (_) {
      // Don't leave an orphaned screenshot behind when the request is refused.
      unawaited(_c.storage.from(proofsBucket).remove([path]).then((_) {}, onError: (_) {}));
      rethrow;
    }
  }

  // ------------------------------------------------------------------ admin

  /// Asks the server (private.app_admins) whether this account is a payment
  /// admin. Errors are thrown, not turned into "no": before 1.0.3 any failure
  /// (expired token at start-up, no network for a moment) was remembered as
  /// "not an admin" for the rest of the session, so the menu never appeared.
  Future<bool> isAdmin() async {
    Object? last;
    for (var attempt = 0; attempt < 3; attempt++) {
      try {
        return await _c.rpc('is_app_admin') == true;
      } catch (e) {
        last = e;
        await Future<void>.delayed(Duration(milliseconds: 600 * (attempt + 1)));
      }
    }
    throw last!;
  }

  Future<List<PaymentRequest>> adminRequests(PaymentStatus? status) async {
    final rows = await _c.rpc('admin_payment_requests', params: {'p_status': status?.name}) as List<dynamic>;
    return rows.map((r) => PaymentRequest.fromRow(r as Map<String, dynamic>)).toList();
  }

  /// Returns the new expiry date when approved.
  Future<DateTime?> review(String requestId, {required bool approve, String? note}) async {
    final r = await _c.rpc(
      'admin_review_payment',
      params: {'p_request': requestId, 'p_approve': approve, 'p_note': note},
    );
    return _d(r);
  }

  /// Short-lived link to a payment screenshot (admins can read all proofs).
  Future<String?> screenshotUrl(String? path) async {
    if (path == null || path.isEmpty) return null;
    return _c.storage.from(proofsBucket).createSignedUrl(path, 600);
  }
}

final subscriptionRepositoryProvider = Provider<SubscriptionRepository>((ref) => SubscriptionRepository());

/// Current subscription. Shows the cached status immediately, then asks the
/// server on every launch, sign-in, return to the app and after a payment.
class SubscriptionController extends AsyncNotifier<SubscriptionStatus> with WidgetsBindingObserver {
  @override
  Future<SubscriptionStatus> build() async {
    final session = ref.watch(sessionProvider);
    if (!session.isSignedIn || supabaseOrNull == null) return SubscriptionStatus.free;
    WidgetsBinding.instance.addObserver(this);
    ref.onDispose(() => WidgetsBinding.instance.removeObserver(this));
    final repo = ref.read(subscriptionRepositoryProvider);
    final uid = session.userId!;
    try {
      return await repo.fetch().timeout(const Duration(seconds: 12));
    } catch (_) {
      return repo.cached(uid); // Offline: cached status, with strict limits.
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      refresh().ignore();
      ref.invalidate(isAppAdminProvider);
    }
  }

  Future<void> refresh() async {
    if (!ref.read(sessionProvider).isSignedIn) return;
    try {
      final s = await ref.read(subscriptionRepositoryProvider).fetch();
      state = AsyncData(s);
    } catch (_) {
      // Keep what we have; the next launch/resume tries again.
    }
  }
}

final subscriptionProvider = AsyncNotifierProvider<SubscriptionController, SubscriptionStatus>(
  SubscriptionController.new,
);

/// True only when the server (or a still-valid cached server answer) says so.
final isPremiumProvider = Provider<bool>((ref) => ref.watch(subscriptionProvider).value?.isPremium ?? false);

final myPaymentRequestsProvider = FutureProvider.autoDispose<List<PaymentRequest>>((ref) {
  ref.watch(subscriptionProvider);
  if (!ref.watch(sessionProvider).isSignedIn) return const [];
  return ref.watch(subscriptionRepositoryProvider).myRequests();
});

/// Whether the signed-in account may verify payments. Always decided by the
/// server; never stored on the phone. Recomputed on every sign-in / account
/// switch (it watches the user id), whenever Profile is opened
/// ([refreshAdminStatus]) and when the app returns to the foreground. Showing
/// the menu grants nothing: every admin call is checked again by the server.
final isAppAdminProvider = FutureProvider<bool>((ref) async {
  final uid = ref.watch(sessionProvider.select((s) => s.isSignedIn ? s.userId : null));
  if (uid == null || supabaseOrNull == null) return false;
  return ref.watch(subscriptionRepositoryProvider).isAdmin();
});

/// Asks the server again (Profile opened, app resumed, pull-to-refresh).
void refreshAdminStatus(WidgetRef ref) => ref.invalidate(isAppAdminProvider);
