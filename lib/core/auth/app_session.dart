import 'package:flutter/foundation.dart';

import '../utils/ids.dart';

enum SessionStatus { signedOut, guest, signedIn }

/// Who is using the app right now. Drives routing, the local database file
/// and whether sync runs.
@immutable
class AppSession {
  const AppSession({
    required this.status,
    this.userId,
    this.email,
    this.displayName,
    this.emailConfirmed = true,
    this.passwordRecovery = false,
  });

  const AppSession.signedOut() : this(status: SessionStatus.signedOut);
  const AppSession.guest() : this(status: SessionStatus.guest, displayName: 'Guest');

  final SessionStatus status;
  final String? userId;
  final String? email;
  final String? displayName;
  final bool emailConfirmed;

  /// True after opening a password-reset link: the user must set a new password.
  final bool passwordRecovery;

  bool get isSignedIn => status == SessionStatus.signedIn;
  bool get isGuest => status == SessionStatus.guest;
  bool get hasAccess => status != SessionStatus.signedOut;

  /// Owner id stamped on locally created rows.
  String get ownerId => userId ?? guestUserId;

  /// Name shown in history / activity entries.
  String get actorName => (displayName?.trim().isNotEmpty ?? false) ? displayName!.trim() : (email ?? 'You');

  /// One SQLite file per account so data never mixes on shared phones.
  String get databaseName => isSignedIn ? 'wims_$userId' : 'wims_guest';

  String get firstName {
    final n = actorName.split(RegExp(r'\s+')).first;
    return n.contains('@') ? n.split('@').first : n;
  }

  AppSession copyWith({String? displayName, bool? passwordRecovery}) => AppSession(
    status: status,
    userId: userId,
    email: email,
    displayName: displayName ?? this.displayName,
    emailConfirmed: emailConfirmed,
    passwordRecovery: passwordRecovery ?? this.passwordRecovery,
  );

  @override
  bool operator ==(Object other) =>
      other is AppSession &&
      other.status == status &&
      other.userId == userId &&
      other.email == email &&
      other.displayName == displayName &&
      other.emailConfirmed == emailConfirmed &&
      other.passwordRecovery == passwordRecovery;

  @override
  int get hashCode => Object.hash(status, userId, email, displayName, emailConfirmed, passwordRecovery);
}
