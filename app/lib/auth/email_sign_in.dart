import 'auth_session.dart';

/// Email sign-in by one-time code: no passwords. Privy emails a 6-digit
/// code (`privy.email.sendCode`) and signing in with it
/// (`privy.email.loginWithCode`) creates the account if there isn't one,
/// so new and returning users take the same two steps.
abstract class EmailSignIn {
  /// Emails a code to [email]. Throws [EmailSignInException].
  Future<void> sendCode(String email);

  /// Signs in with the [code] sent to [email]; the session then reports
  /// [Authenticated]. Throws [EmailSignInException].
  Future<void> verify(String email, String code);
}

/// Why a step failed, said in words a user can act on.
class EmailSignInException implements Exception {
  const EmailSignInException(this.message);

  final String message;

  @override
  String toString() => 'EmailSignInException: $message';
}

/// Digits in a sign-in code.
const emailCodeLength = 6;

/// A plausible address: something@something.tld, no spaces. The provider
/// decides what is deliverable; this only keeps Send code off until the
/// address could be one.
bool looksLikeEmail(String s) =>
    RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]{2,}$').hasMatch(s.trim());

/// The dev build's stand-in when no Privy IDs are set: no email is sent, any
/// six digits sign in with the developer's Gateway token.
/// Only offered when [AppConfig.devTools] is on.
class DevEmailSignIn implements EmailSignIn {
  DevEmailSignIn(this.session);

  final DevTokenAuthSession session;

  @override
  Future<void> sendCode(String email) =>
      Future<void>.delayed(const Duration(milliseconds: 400));

  @override
  Future<void> verify(String email, String code) async {
    await Future<void>.delayed(const Duration(milliseconds: 400));
    if (!session.available) {
      throw const EmailSignInException(
        'No developer token: run the dev build with GATEWAY_TOKEN set.',
      );
    }
    await session.signIn(loginMethod: 'email');
  }
}

/// Every other build until Privy is connected: says so, rather than
/// pretending to send a code.
class UnavailableEmailSignIn implements EmailSignIn {
  const UnavailableEmailSignIn();

  static const _message = 'Email sign-in is coming next.';

  @override
  Future<void> sendCode(String email) async =>
      throw const EmailSignInException(_message);

  @override
  Future<void> verify(String email, String code) async =>
      throw const EmailSignInException(_message);
}
