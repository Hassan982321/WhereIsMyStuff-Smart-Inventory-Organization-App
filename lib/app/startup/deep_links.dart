import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/auth/app_session.dart';
import '../../core/auth/session_controller.dart';
import '../../features/authentication/presentation/guest_migration_prompt.dart';
import '../router/app_router.dart';
import '../router/navigator_keys.dart';
import '../router/routes.dart';
import 'app_launch_controller.dart';

/// What a `whereismystuff://` link asks the app to do.
sealed class AppDeepLink {
  const AppDeepLink();

  /// Parses links the app understands; returns null for anything else.
  static AppDeepLink? parse(Uri uri) {
    if (uri.scheme != 'whereismystuff') return null;
    if (uri.host == 'app' && uri.pathSegments.length == 2 && uri.pathSegments.first == 'q') {
      return QrLink(uri.pathSegments[1]);
    }
    if (uri.host == 'login-callback') {
      // Errors arrive as query parameters (PKCE) or in the fragment (implicit flow).
      final params = {...Uri.splitQueryString(uri.fragment), ...uri.queryParameters};
      final error = params['error_description'] ?? params['error'];
      return AuthCallbackLink(error: error?.replaceAll('+', ' '));
    }
    return null;
  }
}

/// A printed QR label opened from the phone's camera app.
class QrLink extends AppDeepLink {
  const QrLink(this.token);
  final String token;
}

/// Return from an email link (confirmation, password reset). The session
/// itself is exchanged by supabase_flutter, which listens to the same links.
class AuthCallbackLink extends AppDeepLink {
  const AuthCallbackLink({this.error});
  final String? error;
}

/// Listens for incoming deep links and acts once the app is ready.
class DeepLinkCoordinator {
  DeepLinkCoordinator(this.ref);
  final Ref ref;

  StreamSubscription<Uri>? _sub;
  QrLink? _pendingQr;
  bool _awaitingAuth = false;
  Timer? _authTimeout;

  Future<void> start() async {
    final links = AppLinks();
    _sub = links.uriLinkStream.listen(_handle, onError: (_) {});
    try {
      final initial = await links.getInitialLink();
      if (initial != null) _handle(initial);
    } catch (_) {
      // No initial link (or platform without app_links support).
    }
  }

  void dispose() {
    _sub?.cancel();
    _authTimeout?.cancel();
  }

  bool get _ready {
    final launch = ref.read(appLaunchProvider);
    return launch.splashFinished && launch.onboardingDone && ref.read(sessionProvider).hasAccess;
  }

  void _handle(Uri uri) {
    switch (AppDeepLink.parse(uri)) {
      case final QrLink link:
        _pendingQr = link;
        flush();
      case AuthCallbackLink(:final error?):
        _showMessage('That link didn’t work: $error. Request a new email from the app.', isError: true);
      case AuthCallbackLink():
        // Supabase exchanges the code for a session; confirm once it arrives.
        _awaitingAuth = true;
        _authTimeout?.cancel();
        _authTimeout = Timer(const Duration(seconds: 30), () => _awaitingAuth = false);
      case null:
        break;
    }
  }

  /// Opens a pending QR link once splash/onboarding/login are done.
  void flush() {
    final qr = _pendingQr;
    if (qr == null || !_ready) return;
    _pendingQr = null;
    ref.read(routerProvider).push(Routes.qrResolve(qr.token));
  }

  void onSessionChanged(AppSession? previous, AppSession next) {
    if (!_awaitingAuth || !next.isSignedIn || (previous?.isSignedIn ?? false)) return;
    _awaitingAuth = false;
    _authTimeout?.cancel();
    _showMessage('Email confirmed — you’re signed in.');
    final context = rootNavigatorKey.currentContext;
    if (context != null && context.mounted) {
      offerGuestMigration(ProviderScope.containerOf(context, listen: false)).ignore();
    }
  }

  void _showMessage(String text, {bool isError = false}) {
    rootMessengerKey.currentState
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Row(children: [
          Icon(isError ? Icons.error_rounded : Icons.check_circle_rounded, size: 20, color: Colors.white),
          const SizedBox(width: 12),
          Expanded(child: Text(text)),
        ]),
      ));
  }
}

final deepLinkProvider = Provider<DeepLinkCoordinator>((ref) {
  final c = DeepLinkCoordinator(ref);
  ref.listen(appLaunchProvider, (_, _) => c.flush());
  ref.listen(sessionProvider, (prev, next) {
    c.onSessionChanged(prev, next);
    c.flush();
  });
  c.start();
  ref.onDispose(c.dispose);
  return c;
});
