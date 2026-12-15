import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AuthController extends ChangeNotifier {
  AuthController(this._auth) {
    _sub = _auth.onAuthStateChange.listen((_) => notifyListeners());
  }

  final GoTrueClient _auth;
  late final StreamSubscription<AuthState> _sub;

  bool busy = false;
  String? error;

  User? get user => _auth.currentUser;
  bool get signedIn => _auth.currentSession != null;
  bool get isGuest => user?.isAnonymous ?? false;

  Future<void> signInGuest() => _run(() => _auth.signInAnonymously());

  Future<void> signIn(String email, String password) => _run(
    () => _auth.signInWithPassword(email: email.trim(), password: password),
  );

  Future<void> signUp(String name, String email, String password) =>
      _run(() async {
        final res = await _auth.signUp(
          email: email.trim(),
          password: password,
          data: {'display_name': name.trim()},
        );
        if (res.session == null) {
          throw const AuthException(
            'Check your inbox to confirm your email, then sign in.',
          );
        }
      });

  Future<void> signOut() => _auth.signOut();

  Future<void> _run(Future<void> Function() action) async {
    busy = true;
    error = null;
    notifyListeners();
    try {
      await action();
    } on AuthException catch (e) {
      error = e.message;
    } catch (_) {
      error = 'Something went wrong. Check your connection and try again.';
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }
}
