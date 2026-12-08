import '../api/gateway_client.dart';
import '../features/account/account_repository.dart';
import 'auth_session.dart';

/// The dev build's sign-in and account, on the phone alone, for walking
/// the sign-in and onboarding screens without a Gateway or a token (the
/// simulator). Any button, and any six digits on the email step, sign in;
/// the account doesn't exist until "Before you start" creates it.
///
/// Only when [AppConfig.devTools] is on and no `GATEWAY_TOKEN` is set; a
/// release build can't reach it, and nothing here ever leaves the device.
class PreviewAuthSession extends DevTokenAuthSession {
  /// Not a token: nothing in preview calls the Gateway.
  PreviewAuthSession() : super('preview');
}

/// An [AccountRepository] that answers from memory: no account until
/// [bootstrap], then one with no handle yet and the country chosen.
class PreviewAccounts implements AccountRepository {
  Account? _account;

  static const _latency = Duration(milliseconds: 500);

  /// The terms version the preview attests to; not a published version.
  static const termsVersion = 'preview';

  @override
  Future<Account> me() async {
    await Future<void>.delayed(_latency);
    return _account ?? (throw const GatewayException(403, 'ACCOUNT_MISSING'));
  }

  @override
  Future<Account> bootstrap({
    required String termsVersion,
    required String country,
    required String loginMethod,
  }) async {
    await Future<void>.delayed(_latency);
    return _account ??= Account(
      status: 'ACTIVE',
      walletAddress: '',
      walletReady: false,
      tradeVisibility: TradeVisibility.private,
      termsVersion: termsVersion,
      termsCurrent: true,
      country: country,
      regionAllowed: true,
      mfaEnrolled: false,
      delegationActive: false,
    );
  }

  @override
  Future<Account> update({
    String? bio,
    TradeVisibility? tradeVisibility,
    String? handle,
    String? termsVersion,
  }) async {
    final a = await me();
    return _account = Account(
      status: a.status,
      walletAddress: a.walletAddress,
      walletReady: a.walletReady,
      tradeVisibility: tradeVisibility ?? a.tradeVisibility,
      termsVersion: termsVersion ?? a.termsVersion,
      termsCurrent: termsVersion != null || a.termsCurrent,
      country: a.country,
      regionAllowed: a.regionAllowed,
      mfaEnrolled: a.mfaEnrolled,
      delegationActive: a.delegationActive,
      handle: handle ?? a.handle,
      handleDisplay: handle ?? a.handleDisplay,
      bio: bio ?? a.bio,
    );
  }

  @override
  Future<bool> handleAvailable(String handle) async => true;

  @override
  Future<Terms> currentTerms() async =>
      const Terms(version: termsVersion, url: '');

  @override
  Future<void> delete() async => _account = null;
}
