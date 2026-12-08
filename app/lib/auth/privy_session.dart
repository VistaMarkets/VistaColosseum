import 'dart:async';

import 'auth_session.dart';
import 'email_sign_in.dart';

/// The URL scheme Apple and Google sign-in return to. It must match the one
/// in `ios/Runner/Info.plist` and `AndroidManifest.xml` (a test checks) and be
/// allowed in the Privy dashboard (the device-check plan lists it).
const privyOAuthScheme = 'xyz.vistamarkets.app';

/// The providers behind "Continue with Apple" and "Continue with Google".
enum SocialLogin { apple, google }

/// How a Privy account was linked. Only the kinds the app signs in with.
enum LoginKind { email, apple, google }

/// One linked login on the Privy user. [verifiedAt] is Privy's
/// `latest_verified_at` (null for email, which has none).
class LinkedLogin {
  const LinkedLogin(this.kind, {this.verifiedAt});

  final LoginKind kind;
  final int? verifiedAt;
}

/// What the app needs to know of Privy's auth state.
sealed class PrivyStatus {
  const PrivyStatus();
}

class PrivySignedOut extends PrivyStatus {
  const PrivySignedOut();
}

/// Not ready, or signed in but not yet verified with the server.
class PrivyStarting extends PrivyStatus {
  const PrivyStarting();
}

class PrivySignedIn extends PrivyStatus {
  const PrivySignedIn({
    required this.did,
    required this.linked,
    this.hasWallet = true,
  });

  final String did;
  final List<LinkedLogin> linked;

  /// Whether the user has an embedded Solana wallet yet.
  final bool hasWallet;
}

/// A Privy call failed. Carries no SDK text: errors are shown as fixed
/// strings, and the SDK's message may echo what the user typed.
class PrivyPortException implements Exception {
  const PrivyPortException();
}

/// The thin seam over `privy_flutter` (a native plugin, which `flutter test`
/// cannot run). tests
/// drive a fake. Names were checked against `privy_flutter 0.11.0`.
abstract interface class PrivyPort {
  Future<PrivyStatus> status();

  Stream<PrivyStatus> get statuses;

  /// `email.sendCode`. Throws [PrivyPortException].
  Future<void> sendEmailCode(String email);

  /// `email.loginWithCode`. Throws [PrivyPortException].
  Future<void> loginWithEmailCode({
    required String email,
    required String code,
  });

  /// `oAuth.login` with [privyOAuthScheme]: opens the provider's page and
  /// returns once the user is back. Throws [PrivyPortException] on failure or
  /// when the user backs out.
  Future<void> oAuthLogin(SocialLogin provider);

  /// Creates the user's embedded Solana wallet, and counts "already has one"
  /// as success. Throws [PrivyPortException].
  Future<void> createWallet();

  /// The user's access token, or null when signed out or Privy has none.
  Future<String?> accessToken();

  /// `onNetworkRestored`: tells Privy to retry what a missing network held up.
  Future<void> onNetworkRestored();

  Future<void> logout();
}

/// The login method to record at account creation, from the user's linked
/// logins: the newest Apple or Google verification wins, else email. Null when
/// none of the three is linked.
String? loginMethodFor(List<LinkedLogin> linked) {
  LinkedLogin? newest;
  for (final l in linked) {
    if (l.kind == LoginKind.email) continue;
    if (newest == null || (l.verifiedAt ?? 0) > (newest.verifiedAt ?? 0)) {
      newest = l;
    }
  }
  if (newest != null) return newest.kind.name;
  return linked.any((l) => l.kind == LoginKind.email) ? 'email' : null;
}

/// [AuthSession] on a [PrivyPort]. The app never stores tokens: Privy keeps
/// the session and [accessToken] asks it on every call.
class PrivyAuthSession implements AuthSession {
  PrivyAuthSession(
    this._port, {
    this.tokenTimeout = const Duration(seconds: 8),
    this.startTimeout = const Duration(seconds: 12),
    this.callTimeout = const Duration(seconds: 8),
    this.walletTimeout = const Duration(seconds: 20),
    this.oauthTimeout = const Duration(minutes: 2),
    this.emailTimeout = const Duration(seconds: 20),
  }) {
    _sub = _port.statuses.listen(
      _onEvent,
      onError: (Object _) => _initFailed(),
    );
    ready = _read();
  }

  final PrivyPort _port;
  final Duration tokenTimeout;
  final Duration startTimeout;

  /// For `logout` and `onNetworkRestored`, which have no timeout of their own.
  final Duration callTimeout;
  final Duration walletTimeout;

  /// How long the provider's page may stay open. Past it the buttons come
  /// back (the welcome screen disables all three while one runs); a login that
  /// still lands arrives on the status stream and keeps its method.
  final Duration oauthTimeout;

  /// For sending and checking an email code: Privy's calls have no timeout of
  /// their own, and a hung one would leave the screen spinning with its button
  /// disabled. Past it the screen says so and the user can try again.
  final Duration emailTimeout;
  late final StreamSubscription<PrivyStatus> _sub;
  final _changes = StreamController<AuthState>.broadcast();
  AuthState _current = const AuthStarting();

  // J6: one create per DID. [_walletDid] is the DID asked for; [_walletFailed]
  // says that ask failed. Both reset on sign-out and on Retry (Retry leaves
  // them while a create is in flight). [_walletAttempt] numbers the asks so an
  // old ask finishing late is ignored; [_latest] is Privy's newest report.
  String? _walletDid;
  bool _walletFailed = false;
  bool _walletBusy = false;
  int _walletAttempt = 0;
  PrivyStatus? _latest;

  // F6: the method used in this run of the app ('email' after a code login).
  // Privy lists every linked login, so the list alone cannot say which one
  // the user just used. Cleared at sign-out; a restored session uses the list.
  String? _usedMethod;

  // The user [_usedMethod] was used for: set by the first signed-in report
  // after it, so a different user arriving later does not inherit it.
  String? _usedDid;

  // F1: bumped on every stream event. A `status()` read that started before
  // a newer event is old news and is dropped, answer or failure.
  int _seq = 0;
  bool _disposed = false;
  Future<void>? _retrying;

  /// Completes after the first answer from Privy (or its failure).
  late final Future<void> ready;

  @override
  AuthState get current => _current;

  @override
  Stream<AuthState> get changes => _changes.stream;

  /// Asks Privy for its state. A throw or a timeout is [SessionFailure.init]
  /// (`getAuthState` has no timeout of its own).
  Future<void> _read() async {
    final seq = _seq;
    try {
      final s = await _port.status().timeout(startTimeout);
      if (seq == _seq) _apply(s);
    } on Object {
      if (seq == _seq) _initFailed();
    }
  }

  void _onEvent(PrivyStatus s) {
    _seq++;
    _apply(s);
  }

  /// Init failure is only for a session still waiting on its first answer: a
  /// signed-in or signed-out user is never knocked back by a late error.
  void _initFailed() {
    if (_current is AuthStarting) {
      _set(const AuthStarting(failure: SessionFailure.init));
    }
  }

  /// One in flight: a second tap shares the first.
  @override
  Future<void> retry() =>
      _retrying ??= _retry().whenComplete(() => _retrying = null);

  Future<void> _retry() async {
    if (!_walletBusy) {
      _walletDid = null;
      _walletFailed = false;
    }
    try {
      await _port.onNetworkRestored().timeout(callTimeout);
    } on Object {
      // Privy still gets asked below; only that read can show init failure.
    }
    await _read();
  }

  void _apply(PrivyStatus s) {
    if (_disposed) return;
    _latest = s;
    if (s is PrivySignedOut) {
      _walletDid = null;
      _walletFailed = false;
      _walletBusy = false;
      _walletAttempt++;
      _usedMethod = null;
      _usedDid = null;
    }
    if (s is PrivySignedIn && s.did.isNotEmpty && _usedMethod != null) {
      _usedDid ??= s.did;
      if (_usedDid != s.did) {
        _usedMethod = null;
        _usedDid = null;
      }
    }
    final next = switch (s) {
      // No user id yet: Privy is still settling, not signed in.
      PrivySignedIn() when s.did.isEmpty => const AuthStarting(),
      PrivySignedIn() => _signedIn(s),
      PrivySignedOut() => const Unauthenticated(),
      PrivyStarting() => const AuthStarting(),
    };
    _set(next);
    if (s is PrivySignedIn &&
        s.did.isNotEmpty &&
        !s.hasWallet &&
        next.failure == null) {
      unawaited(_ensureWallet(s.did));
    }
  }

  AuthState _signedIn(PrivySignedIn s) {
    final method = _usedMethod ?? loginMethodFor(s.linked);
    return Authenticated(
      did: s.did,
      loginMethod: method,
      failure: method == null
          ? SessionFailure.loginMethod
          : (!s.hasWallet && _walletFailed && _walletDid == s.did
                ? SessionFailure.wallet
                : null),
    );
  }

  /// Reports authenticated first (the account call can start); the wallet
  /// follows. A failure shows the wallet error screen; bootstrap's own
  /// retries absorb `WALLET_NOT_READY`.
  Future<void> _ensureWallet(String did) async {
    if (_walletDid == did) return;
    _walletDid = did;
    _walletFailed = false;
    _walletBusy = true;
    final attempt = ++_walletAttempt;
    try {
      await _port.createWallet().timeout(walletTimeout);
      if (attempt == _walletAttempt) _walletBusy = false;
    } on Object {
      if (attempt != _walletAttempt) return;
      _walletBusy = false;
      final l = _latest;
      if (l is PrivySignedIn && l.did == did && l.hasWallet) return;
      _walletFailed = true;
      final c = _current;
      if (c is Authenticated && c.did == did) {
        _set(
          Authenticated(
            did: did,
            loginMethod: c.loginMethod,
            failure: SessionFailure.wallet,
          ),
        );
      }
    }
  }

  void _set(AuthState next) {
    if (_disposed) return;
    final same = switch ((_current, next)) {
      (Authenticated a, Authenticated b) =>
        a.did == b.did &&
            a.loginMethod == b.loginMethod &&
            a.failure == b.failure,
      _ => _current == next,
    };
    if (same) return;
    _current = next;
    _changes.add(next);
  }

  /// Never throws or waits long: a slow or failing Privy is "no token", which
  /// the Gateway client reports as `no_token`.
  @override
  Future<String?> accessToken() async {
    if (!_current.isAuthenticated) return null;
    try {
      return await _port.accessToken().timeout(tokenTimeout);
    } on Object {
      return null;
    }
  }

  /// Fails unless Privy then reports signed out: a `logout()` that returns
  /// with the session still in place must not look like a sign-out.
  @override
  Future<void> signOut() async {
    await _port.logout().timeout(callTimeout);
    await _read();
    if (_current is! Unauthenticated) throw StateError('still signed in');
  }

  /// Sets the method before [call], because Privy's stream can report the
  /// login first, and forgets it if the call fails with nobody signed in.
  Future<void> _loginAs(String method, Future<void> Function() call) async {
    _usedMethod = method;
    try {
      await call();
    } on Object catch (e) {
      // A timeout is not a failure: the page may still be open and the login
      // may still land, and it must then be recorded as this method.
      if (e is! TimeoutException && !_current.isAuthenticated) {
        _usedMethod = null;
        _usedDid = null;
      }
      rethrow;
    }
  }

  /// Apple or Google sign-in. Throws [PrivyPortException] (no SDK text) when
  /// it fails, is cancelled, or the page stays open past [oauthTimeout].
  Future<void> signInWith(SocialLogin provider) async {
    try {
      await _loginAs(
        provider.name,
        () => _port.oAuthLogin(provider).timeout(oauthTimeout),
      );
    } on Object {
      throw const PrivyPortException();
    }
  }

  /// Email sign-in by one-time code on this session.
  EmailSignIn get emailSignIn => _PrivyEmailSignIn(this);

  void dispose() {
    _disposed = true;
    unawaited(_sub.cancel());
    unawaited(_changes.close());
  }
}

class _PrivyEmailSignIn implements EmailSignIn {
  const _PrivyEmailSignIn(this._session);

  final PrivyAuthSession _session;

  PrivyPort get _port => _session._port;

  Duration get _timeout => _session.emailTimeout;

  static const _sendFailed =
      "Couldn't send the code. Check your connection and try again.";

  @override
  Future<void> sendCode(String email) async {
    try {
      await _port.sendEmailCode(email.trim()).timeout(_timeout);
    } on Object {
      throw const EmailSignInException(_sendFailed);
    }
  }

  @override
  Future<void> verify(String email, String code) async {
    try {
      await _session._loginAs(
        'email',
        () => _port
            .loginWithEmailCode(email: email.trim(), code: code)
            .timeout(_timeout),
      );
    } on TimeoutException {
      // Not "didn't work": the code was never checked. The login may still
      // land, and _loginAs keeps the method 'email' for it; the session then
      // reports it and the gate moves on.
      throw const EmailSignInException(
        "Couldn't check the code. Check your connection and try again.",
      );
    } on Object {
      throw const EmailSignInException("That code didn't work. Try again.");
    }
  }
}
