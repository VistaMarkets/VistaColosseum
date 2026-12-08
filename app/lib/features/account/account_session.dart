import 'package:flutter/foundation.dart';

import '../../api/gateway_client.dart';
import '../profile/edit_profile_screen.dart';
import '../settings/settings_state.dart';
import 'account_repository.dart';

/// Live mode's signed-in account. [account] stays null in mock mode, and
/// every screen that reads it falls back to the demo's values, so the demo
/// is unchanged.
///
/// On load the account's bio, trade visibility and trading permission are
/// copied into the in-memory state the screens already read
/// ([ProfileEdits], [SettingsState]), so those screens did not have to
/// change to show real values.
abstract final class AccountSession {
  static final account = ValueNotifier<Account?>(null);

  /// Why the last load or save failed, or null.
  static final problem = ValueNotifier<GatewayException?>(null);

  /// True once this session created the account and it has no handle yet: a
  /// sign-up, as against a returning user. It makes the gate show Build your
  /// feed, Add funds and "You're in", once. Nothing records
  /// it on the Gateway (no `onboardingStep`), so it lasts the session; it is
  /// cleared by [stop].
  static final createdThisSession = ValueNotifier<bool>(false);

  static AccountRepository? _repository;

  /// Bumped by [start] and [stop]. A load, save or failure that began under
  /// an older number belongs to a user who has gone, so it is dropped.
  static int _generation = 0;

  /// Which user's session this is: it changes on every [start] and [stop].
  /// A page that waits on the Gateway compares it before it acts on the answer.
  static int get generation => _generation;

  /// True once live mode has a repository; the screens then save through it.
  static bool get live => _repository != null;

  static Future<void> start(AccountRepository repository) {
    _generation++;
    _repository = repository;
    return refresh();
  }

  /// Reloads the account. A failure leaves the last account in place and is
  /// recorded in [problem] (e.g. `ACCOUNT_MISSING` before sign-up, which the
  /// gate answers with onboarding).
  static Future<void> refresh() async {
    final repository = _repository;
    if (repository == null) return;
    final generation = _generation;
    try {
      final a = await repository.me();
      if (generation == _generation) _apply(a);
    } on Object catch (e) {
      if (generation != _generation) return;
      // A body the app cannot read is still a failure the gate must show.
      final failure = e is GatewayException
          ? e
          : const GatewayException(0, 'unexpected_body');
      problem.value = failure;
      debugPrint('AccountSession: $failure');
    }
  }

  /// Retry after a failed load: clears [problem] so the gate shows loading
  /// instead of the error while the new read runs.
  static Future<void> retry() {
    problem.value = null;
    return refresh();
  }

  /// Creates the account at the end of "Before you start". Throws
  /// [GatewayException] so the page can say why (a blocked region, a stale
  /// terms version); on success the account replaces `ACCOUNT_MISSING` and
  /// the gate moves on.
  static Future<void> bootstrap({
    required String termsVersion,
    required String country,
    required String loginMethod,
  }) async {
    final repository = _repository;
    if (repository == null) throw StateError('AccountSession not started');
    final generation = _generation;
    final a = await repository.bootstrap(
      termsVersion: termsVersion,
      country: country,
      loginMethod: loginMethod,
    );
    if (generation != _generation) return;
    _apply(a);
  }

  /// Saves the bio. Throws [GatewayException] so the caller can keep the
  /// user's text on screen; nothing local changes until the server accepts.
  static Future<void> saveBio(String bio) => _update(bio: bio);

  /// Saves who can see your trades, with the same failure rule.
  static Future<void> saveTradeVisibility(TradeVisibility v) =>
      _update(tradeVisibility: v);

  /// Saves the handle picked in onboarding. Throws [GatewayException]
  /// (`HANDLE_TAKEN`, `HANDLE_RESERVED`, `HANDLE_INVALID`) so the page can say
  /// why; the account gains its handle only once the server accepts.
  static Future<void> saveHandle(String handle) => _update(handle: handle);

  /// Accepts the terms at [version], the one the Gateway just returned. Throws
  /// [GatewayException] (`TERMS_VERSION_UNKNOWN` if it moved on); the account
  /// replaces the old one only once the server accepts. Returns whether the
  /// account now has current terms, so a save that changed nothing is not
  /// taken for an agreement.
  static Future<bool> acceptTerms(String version) async {
    await _update(termsVersion: version);
    return account.value?.termsCurrent ?? false;
  }

  /// Whether [handle] looks free. Advisory: null when it could not be asked
  /// (offline, no session), and a later save can still find it taken. Logs
  /// nothing, since the draft is the user's.
  static Future<bool?> handleAvailable(String handle) async {
    final repository = _repository;
    if (repository == null) return null;
    try {
      return await repository.handleAvailable(handle);
    } on Object {
      return null;
    }
  }

  /// Reads the account again without touching [problem] or the log, for a page
  /// that only wants to know where things stand. True when the read worked (and
  /// an answer for a user who has since gone is not applied).
  static Future<bool> reread() async {
    final repository = _repository;
    if (repository == null) return false;
    final generation = _generation;
    try {
      final a = await repository.me();
      if (generation != _generation) return false;
      _apply(a);
      return true;
    } on Object {
      return false;
    }
  }

  static Future<void> _update({
    String? bio,
    TradeVisibility? tradeVisibility,
    String? handle,
    String? termsVersion,
  }) async {
    final repository = _repository;
    if (repository == null) throw StateError('AccountSession not started');
    final generation = _generation;
    final a = await repository.update(
      bio: bio,
      tradeVisibility: tradeVisibility,
      handle: handle,
      termsVersion: termsVersion,
    );
    if (generation == _generation) _apply(a);
  }

  /// The terms in force (their version and where they're published).
  /// Null in mock mode or when the read fails.
  static Future<Terms?> currentTerms() async {
    final repository = _repository;
    if (repository == null) return null;
    try {
      return await repository.currentTerms();
    } on GatewayException catch (e) {
      debugPrint('AccountSession terms: $e');
      return null;
    }
  }

  /// Deletes the account on the Gateway. Throws [GatewayException] so the
  /// caller can say why it was refused.
  static Future<void> delete() {
    final repository = _repository;
    if (repository == null) throw StateError('AccountSession not started');
    return repository.delete();
  }

  /// Puts the loaded account back into the screens' state after the demo
  /// reset overwrote it with fixture values. No-op in mock mode.
  static void reapply() {
    final a = account.value;
    if (a != null) _apply(a);
  }

  static void _apply(Account a) {
    // The account was missing and now is, with no handle: this session made it
    // (by bootstrap, or by a re-read after a bootstrap whose answer was lost).
    // Set before the account, so the gate never shows the app between. One
    // that already has a handle was made earlier, on another device.
    if (problem.value?.error == 'ACCOUNT_MISSING' &&
        (a.handle?.isEmpty ?? true)) {
      createdThisSession.value = true;
    }
    account.value = a;
    problem.value = null;
    ProfileEdits.bio.value = a.bio ?? '';
    SettingsState.tradesPublic.value =
        a.tradeVisibility == TradeVisibility.public;
  }

  /// Ends the signed-in account (sign-out): no repository, no account.
  static void stop() {
    _generation++;
    _repository = null;
    createdThisSession.value = false;
    account.value = null;
    problem.value = null;
  }

  /// Back to mock mode. For tests.
  @visibleForTesting
  static void reset() => stop();
}
