import '../api/gateway_client.dart';

/// Which sign-in a Gateway answer belongs to. The gate bumps it whenever the
/// signed-in user goes away or changes, so an answer to a request sent for
/// the old user can be told apart from one for the new user.
abstract final class AuthEpoch {
  static int _value = 0;

  static int get value => _value;

  static void bump() => _value++;

  static int _accepted = -1;

  /// The Gateway has answered a call of this sign-in with anything but a `401`
  /// or a 5xx (a proxy may answer those without seeing the token): it knew the
  /// token. Tells "the Gateway rejected the sign-in" from
  /// "the session expired" when a `401` signs the user out.
  static bool get accepted => _accepted == _value;

  static void markAccepted() => _accepted = _value;

  /// A token source that gives nothing when the session changed while the
  /// token was being fetched: the token may be the old user's, and a request
  /// sent with it would be stamped with the new epoch.
  static TokenSource bind(TokenSource source) => () async {
    final epoch = _value;
    final token = await source();
    return epoch == _value ? token : null;
  };
}
