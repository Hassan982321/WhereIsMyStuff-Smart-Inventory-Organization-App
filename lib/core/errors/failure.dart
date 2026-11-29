import 'dart:async';
import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

/// Thrown by repositories for expected, user-facing problems.
class AppException implements Exception {
  const AppException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Maps any error to a short, friendly message. Never exposes secrets or
/// raw server payloads.
String friendlyError(Object error) {
  if (error is AppException) return error.message;
  if (error is AuthException) {
    final m = error.message.toLowerCase();
    if (error.code == 'user_already_exists' || error.code == 'email_exists') {
      return 'An account with this email already exists. Log in instead, or use “Forgot password?” to reset it.';
    }
    if (error.code == 'otp_expired' || m.contains('expired')) return 'This link has expired. Request a new email and try again.';
    if (m.contains('invalid login') || m.contains('invalid credentials')) return 'Incorrect email or password.';
    if (m.contains('already registered') || m.contains('already exists')) {
      return 'An account with this email already exists. Log in instead, or use “Forgot password?” to reset it.';
    }
    if (m.contains('email not confirmed')) return 'Please confirm your email first — check your inbox.';
    if (m.contains('rate limit') || error.statusCode == '429') return 'Too many attempts. Please wait a minute and try again.';
    if (m.contains('password')) return error.message;
    return 'Sign-in failed. Please try again.';
  }
  if (error is PostgrestException) {
    if (error.code == 'PGRST202' || error.code == 'PGRST205' || error.code == '42883') {
      return 'The server needs the latest update (WhereIsMyStuff SQL upgrade). Please contact support.';
    }
    // Messages written by our own server functions are meant for people.
    final own = serverMessage(error);
    if (own != null) return own;
    if (error.code == '42501') return 'You don’t have permission to do that.';
    if (error.code == '23505') return 'That already exists.';
    return 'The server couldn’t complete the request.';
  }
  if (error is StorageException) return 'Uploading the file failed. It will be retried automatically.';
  if (error is FunctionException) return 'The server couldn’t complete the request.';
  if (error is SocketException || error is TimeoutException || error is AuthRetryableFetchException) {
    return 'No internet connection. Your changes are saved on this device.';
  }
  return 'Something went wrong. Please try again.';
}


/// Human-readable message raised by one of our RPCs, or null for raw database
/// errors (constraint names, RLS internals) that should not be shown.
String? serverMessage(PostgrestException e) {
  const ours = {'42501', '22023', '23505', 'P0001'};
  final m = e.message.trim();
  if (!ours.contains(e.code) || m.isEmpty) return null;
  final lower = m.toLowerCase();
  const raw = ['violates', 'row-level security', 'permission denied', 'duplicate key', 'syntax', 'relation ', 'column '];
  if (raw.any(lower.contains)) return null;
  final text = m[0].toUpperCase() + m.substring(1);
  return text.endsWith('.') ? text : '$text.';
}

/// True when the server refused because a Premium subscription is needed.
bool isPremiumRequired(Object error) => error is PostgrestException && error.hint == 'premium_required';
