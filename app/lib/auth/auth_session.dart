import 'dart:async';

import 'package:flutter/foundation.dart';

/// Why a session cannot go on, shown as an error screen with Retry and
/// Log out rather than as sign-in (which would loop).
enum SessionFailure {
  /// Privy did not answer: offline or bad IDs.
  init,

  /// The signed-in user has no email, Apple or Google login to record.
  loginMethod,

  /// Creating the user's embedded wallet failed.
  wallet,
}

/// Whether someone is signed in, and who (their Privy DID).
sealed class AuthState {
  const AuthState();

  /// Set when the session cannot go on; see [SessionFailure].
  SessionFailure? get failure => null;

  String? get did => null;
  bool get isAuthenticated => did != null;

  /// How the user signed in (`email`, `apple`, `google` or `siws`), which
  /// account creation records. Null when signed out or unknown.
  String? get loginMethod => null;
}

class Unauthenticated extends AuthState {
  const Unauthenticated();

  @override
  bool operator ==(Object other) => other is Unauthenticated;

  @override
  int get hashCode => 0;

  @override
  String toString() => 'Unauthenticated';
}

/// The session has not heard from its provider yet. Not signed out: a
/// returning user must not see sign-in first.
class AuthStarting extends AuthState {
  const AuthStarting({this.failure});

  @override
  final SessionFailure? failure;

  @override
  bool operator ==(Object other) =>
      other is AuthStarting && other.failure == failure;

  @override
  int get hashCode => Object.hash('starting', failure);

  @override
  String toString() => 'AuthStarting($failure)';
}

class Authenticated extends AuthState {
  const Authenticated({required this.did, this.loginMethod, this.failure});

  @override
  final String did;

  @override
  final SessionFailure? failure;

  @override
  final String? loginMethod;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Authenticated && other.did == did && other.failure == failure);

  @override
  int get hashCode => did.hashCode;

  @override
  String toString() => 'Authenticated(did: $did)';
}

/// The signed-in session the app runs on: who is signed in, the access token
/// for the Gateway, and sign-out. Ported from the original app's
/// `lib/core/auth/auth_session.dart`.
///
/// **Tokens are never stored by the app.** The Privy SDK keeps its own
/// session in the platform's secure storage (iOS Keychain, Android
/// Keystore) and hands out a fresh access token on each [accessToken] call;
/// the app only passes it on to the Gateway.
abstract class AuthSession {
  /// The current access token for the Gateway, or null when signed out.
  Future<String?> accessToken();

  /// Sign-in, sign-out and account switches.
  Stream<AuthState> get changes;

  AuthState get current;

  /// Signs out and ends the session.
  Future<void> signOut();

  /// Asks the provider again while [AuthStarting] (slow or offline start).
  Future<void> retry();
}

/// Why the sign-in screen is showing, when the app signed the user out
/// itself. Cleared by the next Log out the user starts and by the next login.
abstract final class SignInNotice {
  static final reason = ValueNotifier<String?>(null);
}

/// Every Log out button goes through [run]. Privy's sign-out can throw
/// (offline); then nothing changes and [failed] lets the gate say so on the
/// current screen, with Log out still there to try again.
abstract final class LogOut {
  static final failed = ValueNotifier<bool>(false);

  static Future<void>? _running;

  /// One at a time: a burst of `401`s asks for one sign-out, not many.
  /// [reason] is why the app is doing it (a `401`), shown on the sign-in
  /// screen; a Log out the user started passes none and clears any old one.
  static Future<void> run(AuthSession session, {String? reason}) {
    final running = _running;
    if (running != null) {
      // Joins the run in flight, but a user's own Log out still means no
      // "Session expired" on the next screen.
      if (reason == null) SignInNotice.reason.value = null;
      return running;
    }
    return _running = _signOut(
      session,
      reason,
    ).whenComplete(() => _running = null);
  }

  static Future<void> _signOut(AuthSession session, String? reason) async {
    SignInNotice.reason.value = reason;
    try {
      await session.signOut();
      failed.value = false;
    } on Object {
      // Not logged: the error may carry request detail. A sign-out that went
      // through locally and then failed is still a sign-out. Only a
      // confirmed sign-out counts: a session that is still starting may
      // still hold the user.
      final stillIn = session.current is! Unauthenticated;
      failed.value = stillIn;
      // Still signed in, so there is no sign-in screen to explain it on.
      if (stillIn) SignInNotice.reason.value = null;
    }
  }
}

/// A session driven by hand: for tests, and for wiring screens before a real
/// sign-in provider exists.
class FakeAuthSession implements AuthSession {
  FakeAuthSession({String? token, String? did, String? loginMethod})
    : _token = token,
      _current = did != null || token != null
          ? Authenticated(
              did: did ?? 'did:privy:test',
              loginMethod: loginMethod,
            )
          : const Unauthenticated();

  String? _token;
  AuthState _current;
  final _controller = StreamController<AuthState>.broadcast();

  int signOutCount = 0;

  /// For tests: makes [signOut] throw, as Privy's does when offline.
  bool failSignOut = false;

  @override
  AuthState get current => _current;

  @override
  Stream<AuthState> get changes => _controller.stream;

  @override
  Future<String?> accessToken() async => _token;

  int retryCount = 0;

  @override
  Future<void> retry() async => retryCount++;

  @override
  Future<void> signOut() async {
    signOutCount++;
    if (failSignOut) throw Exception('offline');
    setUnauthenticated();
  }

  void setAuthenticated({
    required String token,
    required String did,
    String? loginMethod,
  }) {
    _token = token;
    _current = Authenticated(did: did, loginMethod: loginMethod);
    _controller.add(_current);
  }

  /// For tests: the provider went quiet (offline resume).
  void setStarting() {
    _current = const AuthStarting();
    _controller.add(_current);
  }

  /// For tests: the provider failed to start while a user was signed in.
  void setStartFailed() {
    _current = const AuthStarting(failure: SessionFailure.init);
    _controller.add(_current);
  }

  void setUnauthenticated() {
    _token = null;
    _current = const Unauthenticated();
    _controller.add(_current);
  }

  void dispose() => _controller.close();
}

/// The dev build's stand-in for Privy until its IDs exist: "signing in" uses
/// a developer's short-lived Gateway token (`GATEWAY_TOKEN`, never
/// committed). Only offered when [AppConfig.devTools] is on; a release
/// build refuses to start with a dev token.
class DevTokenAuthSession extends FakeAuthSession {
  DevTokenAuthSession(this._devToken);

  final String _devToken;

  bool get available => _devToken.isNotEmpty;

  /// Signs in as if by [loginMethod] (`email`, `apple` or `google`).
  Future<void> signIn({String loginMethod = 'email'}) async {
    if (!available) return;
    setAuthenticated(
      token: _devToken,
      did: 'did:privy:dev',
      loginMethod: loginMethod,
    );
  }
}
