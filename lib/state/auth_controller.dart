import 'dart:async';

import 'package:flutter/foundation.dart';

import '../services/chat_backend.dart';

class AuthController extends ChangeNotifier {
  AuthController(this._gateway) {
    _sub = _gateway.changes.listen((_) => notifyListeners());
  }

  final AuthGateway _gateway;
  late final StreamSubscription<void> _sub;

  bool busy = false;
  String? error;

  bool get signedIn => _gateway.signedIn;
  bool get isGuest => _gateway.isGuest;
  String? get email => _gateway.email;

  Future<void> signInGuest() => _run(_gateway.signInGuest);
  Future<void> signIn(String email, String password) =>
      _run(() => _gateway.signIn(email, password));
  Future<void> signUp(String name, String email, String password) =>
      _run(() => _gateway.signUp(name, email, password));
  Future<void> signOut() => _gateway.signOut();

  void clearError() {
    error = null;
    notifyListeners();
  }

  Future<void> _run(Future<void> Function() action) async {
    busy = true;
    error = null;
    notifyListeners();
    try {
      await action();
    } on AuthFailure catch (e) {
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
