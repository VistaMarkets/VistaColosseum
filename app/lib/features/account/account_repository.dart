/// Who can see your positions next to your identity
/// (`Account.tradeVisibility`).
enum TradeVisibility { public, private }

/// The signed-in user's account as the Gateway serves it (`Account` in
/// VBE's `docs/api/gateway-openapi.yaml`). Only the fields this app
/// shows are read; the rest of the payload is ignored on the way in.
class Account {
  const Account({
    required this.status,
    required this.walletAddress,
    required this.walletReady,
    required this.tradeVisibility,
    required this.termsVersion,
    required this.termsCurrent,
    required this.country,
    required this.regionAllowed,
    required this.mfaEnrolled,
    required this.delegationActive,
    this.handle,
    this.handleDisplay,
    this.bio,
    this.avatarKey,
    this.delegationExpiresAt,
    this.onboardingStep,
  });

  factory Account.fromJson(Map<String, dynamic> j) => Account(
    status: j['status'] as String,
    walletAddress: j['walletAddress'] as String,
    walletReady: j['walletReady'] as bool,
    handle: j['handle'] as String?,
    handleDisplay: j['handleDisplay'] as String?,
    bio: j['bio'] as String?,
    avatarKey: j['avatarKey'] as String?,
    tradeVisibility: switch (j['tradeVisibility']) {
      'PUBLIC' => TradeVisibility.public,
      'PRIVATE' => TradeVisibility.private,
      final v => throw FormatException('Unknown tradeVisibility', v),
    },
    termsVersion: j['termsVersion'] as String,
    termsCurrent: j['termsCurrent'] as bool,
    country: j['country'] as String,
    regionAllowed: j['regionAllowed'] as bool,
    mfaEnrolled: j['mfaEnrolled'] as bool,
    delegationActive: j['delegationActive'] as bool,
    delegationExpiresAt: j['delegationExpiresAt'] == null
        ? null
        : DateTime.parse(j['delegationExpiresAt'] as String),
    onboardingStep: j['onboardingStep'] as String?,
  );

  /// `ACTIVE`, `LOCKED` or `DELETED`.
  final String status;

  /// The Privy embedded Solana wallet. Shown and copied, never sent back.
  final String walletAddress;
  final bool walletReady;

  /// Null until the user picks one during onboarding.
  final String? handle;
  final String? handleDisplay;
  final String? bio;
  final String? avatarKey;
  final TradeVisibility tradeVisibility;
  final String termsVersion;

  /// False when a newer terms version needs accepting (gate 2).
  final bool termsCurrent;

  /// The user's own two-letter attestation, e.g. `US`.
  final String country;
  final bool regionAllowed;
  final bool mfaEnrolled;

  /// Delegated signing: the backend may place trades the user confirms.
  final bool delegationActive;
  final DateTime? delegationExpiresAt;

  /// Whether delegated signing is on at [now]: the flag, and an expiry that
  /// has not passed. The status page uses it; Settings still shows the raw flag
  /// (its grant row is simulated, J4).
  bool delegationOnAt(DateTime now) =>
      delegationActive &&
      (delegationExpiresAt == null || delegationExpiresAt!.isAfter(now));

  /// `WALLET`, `DELEGATION`, `PROFILE`, `MARKETS` or `COMPLETE`, when sent.
  final String? onboardingStep;

  /// The name to show: the display form of the handle, else the handle,
  /// else the short wallet (a new account has no handle yet).
  String get displayName =>
      handleDisplay ?? handle ?? shortAddress(walletAddress);
}

/// First four and last four characters of an address, e.g. `7a3f…C41b`.
String shortAddress(String address) => address.length <= 9
    ? address
    : '${address.substring(0, 4)}…${address.substring(address.length - 4)}';

/// The terms the user must have accepted (`Terms`).
class Terms {
  const Terms({required this.version, required this.url});

  factory Terms.fromJson(Map<String, dynamic> j) =>
      Terms(version: j['version'] as String, url: j['url'] as String);

  final String version;
  final String url;
}

/// The signed-in user's account. Every route here is live on the Gateway.
abstract interface class AccountRepository {
  /// `GET /v1/accounts/me`. Fails with `403 ACCOUNT_MISSING` before the
  /// user has signed up.
  Future<Account> me();

  /// `PATCH /v1/accounts/me`: only the fields given are sent and changed.
  /// [bio] may be empty to clear it. [handle] is the lowercase handle the user
  /// picked; refused with `409 HANDLE_TAKEN`, `409 HANDLE_RESERVED` or
  /// `400 HANDLE_INVALID`. [termsVersion] accepts the terms at that version
  /// (the one `GET /v1/terms/current` returned), refused with
  /// `400 TERMS_VERSION_UNKNOWN` if it is no longer current.
  Future<Account> update({
    String? bio,
    TradeVisibility? tradeVisibility,
    String? handle,
    String? termsVersion,
  });

  /// `GET /v1/accounts/handle-available`. Advisory: a later save can still
  /// find the handle taken.
  Future<bool> handleAvailable(String handle);

  /// `GET /v1/terms/current`.
  Future<Terms> currentTerms();

  /// `POST /v1/accounts/me`: creates the caller's account (201), or returns
  /// it if it already exists (200), so a retry is safe. [country] is the
  /// ISO 3166-1 alpha-2 code the user attests to; [loginMethod] is how they
  /// signed in (`email`, `apple`, `google`, `siws`). Refused with
  /// `403 REGION_BLOCKED` for a restricted country or IP location, and
  /// `400 TERMS_VERSION_UNKNOWN` for a stale [termsVersion].
  ///
  /// The Gateway's request is closed (2026-10-24): a contact email and
  /// marketing choice (vbe#314) would join it if that ships.
  Future<Account> bootstrap({
    required String termsVersion,
    required String country,
    required String loginMethod,
  });

  /// `DELETE /v1/accounts/me` (204). Refused with `409 ORDERS_OPEN`,
  /// `409 ONRAMP_PENDING` or `409 BALANCE_NONZERO` until the account is
  /// empty, `403 ACCOUNT_LOCKED`, or `503` when the balance can't be read.
  /// Deleting an already deleted account succeeds.
  Future<void> delete();
}
