import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../main.dart';
import '../screens/auth/login_screen.dart';

/// True if [error] looks like an expired/invalid Supabase auth session
/// (a "JWT expired" 401 from Postgrest, or a Supabase AuthException),
/// rather than a real data/network problem.
bool isSessionExpiredError(Object error) {
  if (error is AuthException) return true;
  final text = error.toString().toLowerCase();
  return text.contains('jwt expired') || text.contains('invalid jwt') || text.contains('pgrst303');
}

/// Call this from any catch block instead of just showing the raw error.
/// If it's a session-expiry error, this signs the user out, clears the
/// navigation stack, and takes them to the login screen with a friendly
/// message — instead of a scary raw exception dump. Returns true if it
/// handled the error this way, so the caller can skip its own generic
/// error handling in that case.
Future<bool> handleIfSessionExpired(Object error) async {
  if (!isSessionExpiredError(error)) return false;

  await Supabase.instance.client.auth.signOut();

  final nav = navigatorKey.currentState;
  if (nav != null) {
    nav.pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (route) => false,
    );
    ScaffoldMessenger.of(nav.context).showSnackBar(
      const SnackBar(content: Text('Your session expired — please log in again.')),
    );
  }
  return true;
}
