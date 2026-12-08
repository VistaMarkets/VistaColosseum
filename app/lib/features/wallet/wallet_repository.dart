import 'package:decimal/decimal.dart';

import '../../api/wire_decimal.dart';

/// The user's own embedded Solana wallet as the Gateway serves it
/// (`Wallet` in VBE's `docs/api/gateway-openapi.yaml`, spec
/// 2026-10-28 §6). No route takes an address: the server always answers
/// for the signed-in DID's wallet.
///
/// Every model here decodes strictly: a field that breaks the contract (a
/// money value as a JSON number, an `amountRaw` that is not an unsigned
/// integer, an integer sent as `1.0` or a string, a missing field) throws
/// [FormatException], so the poll that read it fails and nothing guessed
/// reaches the screen. Fields the contract adds later are ignored, as the
/// other repositories do.
class Wallet {
  const Wallet({required this.walletAddress, required this.assets});

  factory Wallet.fromJson(Map<String, dynamic> j) {
    _oneOf(j, 'network', const {'solana'});
    return Wallet(
      walletAddress: _req<String>(j, 'walletAddress'),
      assets: [
        for (final a in _req<List<dynamic>>(j, 'assets'))
          WalletAsset.fromJson(_object(a, 'assets')),
      ],
    );
  }

  /// Base58. Shown only after the receive check (`receiveCheck`) passes.
  final String walletAddress;
  final List<WalletAsset> assets;
}

/// An asset the wallet can receive (`WalletAsset`).
class WalletAsset {
  const WalletAsset({required this.symbol, required this.decimals, this.mint});

  factory WalletAsset.fromJson(Map<String, dynamic> j) => WalletAsset(
    symbol: _oneOf(j, 'symbol', _symbols),
    mint: _optional<String>(j, 'mint'),
    decimals: _int(j, 'decimals', max: _maxDecimals),
  );

  final String symbol;

  /// The SPL mint; null for native SOL.
  final String? mint;
  final int decimals;
}

/// One finalized chain read of the wallet (`WalletBalance`). The chain is
/// the only balance source: the app shows this read and never sums deposit
/// rows into a balance.
class WalletBalance {
  const WalletBalance({
    required this.walletAddress,
    required this.slot,
    required this.slotTime,
    required this.readAt,
    required this.sol,
    required this.usdc,
    required this.unsupported,
    required this.unsupportedTruncated,
  });

  factory WalletBalance.fromJson(Map<String, dynamic> j) {
    // The owner's rule is finalized only; anything else is not this read.
    _oneOf(j, 'commitment', const {'finalized'});
    return WalletBalance(
      walletAddress: _req<String>(j, 'walletAddress'),
      slot: _int(j, 'slot'),
      slotTime: _time(j, 'slotTime'),
      readAt: _time(j, 'readAt'),
      sol: AssetAmount.fromJson(_object(j['sol'], 'sol'), symbol: 'SOL'),
      usdc: AssetAmount.fromJson(_object(j['usdc'], 'usdc'), symbol: 'USDC'),
      unsupported: [
        for (final u in _req<List<dynamic>>(j, 'unsupported'))
          UnsupportedToken.fromJson(_object(u, 'unsupported')),
      ],
      unsupportedTruncated: _req<bool>(j, 'unsupportedTruncated'),
    );
  }

  final String walletAddress;

  /// The lowest slot of the read's RPC answers. A later read with a lower
  /// slot is older, so it never replaces this one on screen.
  final int slot;

  /// Chain time of [slot]. Shown, never compared with the phone's clock.
  final DateTime slotTime;

  /// Server time of the read.
  final DateTime readAt;
  final AssetAmount sol;
  final AssetAmount usdc;

  /// Token accounts that are neither USDC nor SOL: not tradeable, shown by
  /// mint, raw amount and decimals only.
  final List<UnsupportedToken> unsupported;

  /// True when the server's cap cut [unsupported].
  final bool unsupportedTruncated;
}

/// A supported balance (`AssetAmount`).
class AssetAmount {
  const AssetAmount({
    required this.symbol,
    required this.decimals,
    required this.amountRaw,
    required this.amount,
    this.mint,
  });

  /// Reads the [symbol] field of a balance (`sol` or `usdc`): the field
  /// fixes the symbol, so a `usdc` entry that calls itself anything else is
  /// refused. [amount] must be [amountRaw] scaled by [decimals] exactly,
  /// checked here. That [decimals] and [mint] are the wallet's own for
  /// [symbol] is checked against `Wallet.assets` by `WalletController`.
  factory AssetAmount.fromJson(
    Map<String, dynamic> j, {
    required String symbol,
  }) {
    _oneOf(j, 'symbol', {symbol});
    final decimals = _int(j, 'decimals', max: _maxDecimals);
    final raw = _raw(j, 'amountRaw');
    final amount = WireDecimal.parse(j['amount']);
    _checkScaled(raw, decimals, amount);
    return AssetAmount(
      symbol: symbol,
      mint: _optional<String>(j, 'mint'),
      decimals: decimals,
      amountRaw: raw,
      amount: amount,
    );
  }

  final String symbol;
  final String? mint;
  final int decimals;

  /// Base units, an unsigned integer as text.
  final String amountRaw;
  final WireDecimal amount;
}

/// A token account the app does not support (`UnsupportedToken`). It has
/// no symbol, name or image on purpose, so a lookalike "USDC" cannot be
/// planted; [decimals] is as the RPC reported it, display only.
///
/// A frozen classic USDC account is listed here too and shown by mint like
/// any other entry. Whether it counts as, or is labelled, the user's USDC
/// is the repo owner's open decision (spec "Open owner decisions", "Frozen
/// USDC").
class UnsupportedToken {
  const UnsupportedToken({
    required this.mint,
    required this.tokenAccount,
    required this.program,
    required this.amountRaw,
    required this.decimals,
  });

  factory UnsupportedToken.fromJson(Map<String, dynamic> j) => UnsupportedToken(
    mint: _req<String>(j, 'mint'),
    tokenAccount: _req<String>(j, 'tokenAccount'),
    program: _oneOf(j, 'program', const {'spl-token', 'spl-token-2022'}),
    amountRaw: _raw(j, 'amountRaw'),
    decimals: _int(j, 'decimals', max: 255),
  );

  final String mint;
  final String tokenAccount;
  final String program;
  final String amountRaw;
  final int decimals;
}

/// One finalized inbound transfer (`Deposit`): an observation row, never
/// summed into a balance.
class Deposit {
  const Deposit({
    required this.depositId,
    required this.asset,
    required this.decimals,
    required this.amountRaw,
    required this.amount,
    required this.txSignature,
    required this.tokenAccount,
    required this.slot,
    required this.blockTime,
    required this.observedAt,
    this.mint,
  });

  factory Deposit.fromJson(Map<String, dynamic> j) {
    final decimals = _int(j, 'decimals', max: _maxDecimals);
    final raw = _raw(j, 'amountRaw');
    final amount = WireDecimal.parse(j['amount']);
    _checkScaled(raw, decimals, amount);
    return Deposit(
      depositId: _int(j, 'depositId', min: 1),
      asset: _oneOf(j, 'asset', _symbols),
      mint: _optional<String>(j, 'mint'),
      decimals: decimals,
      amountRaw: raw,
      amount: amount,
      txSignature: _req<String>(j, 'txSignature'),
      tokenAccount: _req<String>(j, 'tokenAccount'),
      slot: _int(j, 'slot'),
      blockTime: _time(j, 'blockTime'),
      observedAt: _time(j, 'observedAt'),
    );
  }

  /// The wallet's own sequence; rows are merged by it.
  final int depositId;

  /// `SOL` or `USDC`.
  final String asset;
  final String? mint;
  final int decimals;
  final String amountRaw;
  final WireDecimal amount;
  final String txSignature;
  final String tokenAccount;
  final int slot;
  final DateTime blockTime;
  final DateTime observedAt;
}

/// Deposit-detection health, judged on the server (`HistoryStatus`, spec
/// §4.4). The client shows it as given and judges no age of its own.
enum HistoryState { ok, catchingUp, degraded }

/// One page of deposits, newest first by `(slot, depositId)`.
class DepositPage {
  const DepositPage({
    required this.items,
    required this.history,
    this.nextBefore,
  });

  factory DepositPage.fromJson(Map<String, dynamic> j) {
    final h = _object(j['history'], 'history');
    return DepositPage(
      items: [
        for (final d in _req<List<dynamic>>(j, 'items'))
          Deposit.fromJson(_object(d, 'items')),
      ],
      nextBefore: _optional<String>(j, 'nextBefore'),
      history: switch (_req<String>(h, 'state')) {
        'OK' => HistoryState.ok,
        'CATCHING_UP' => HistoryState.catchingUp,
        'DEGRADED' => HistoryState.degraded,
        final v => throw FormatException('Wallet: bad history.state', v),
      },
    );
  }

  final List<Deposit> items;

  /// The cursor for the next, older page; null on the last page.
  final String? nextBefore;
  final HistoryState history;
}

/// The wallet reads, behind an interface so tests can fake them. They stay
/// the screen's only display path: the `/v1/ws` `balances` socket only
/// triggers a poll and never replaces them (owner decision 2026-10-28).
abstract interface class WalletRepository {
  /// `GET /v1/accounts/me/wallet`.
  Future<Wallet> wallet();

  /// `GET /v1/accounts/me/wallet/balance`: one live finalized read.
  Future<WalletBalance> balance();

  /// `GET /v1/accounts/me/wallet/deposits`: the newest page, or the page
  /// older than [before] (a previous page's `nextBefore`). The server's
  /// default page size is used.
  Future<DepositPage> deposits({String? before});
}

const _symbols = {'SOL', 'USDC'};

/// The contract's bound on a supported asset's decimals.
const _maxDecimals = 18;

/// Every `amountRaw`: an unsigned integer of base units, no sign, no
/// fraction, no leading zero.
final _rawPattern = RegExp(r'^(0|[1-9][0-9]*)$');

Never _bad(String field, Object? value) =>
    throw FormatException('Wallet: bad $field', value);

T _req<T extends Object>(Map<String, dynamic> j, String key) {
  final v = j[key];
  return v is T ? v : _bad(key, v);
}

T? _optional<T extends Object>(Map<String, dynamic> j, String key) {
  final v = j[key];
  return v == null || v is T ? v as T? : _bad(key, v);
}

Map<String, dynamic> _object(Object? v, String field) =>
    v is Map<String, dynamic> ? v : _bad(field, v);

/// A JSON integer within [min]..[max]. `1.0` and `"1"` are refused on the
/// Dart VM. A web build decodes JSON numbers as JS doubles, so there `1.0`
/// reads as the int 1 and a value past 2^53 is rounded; no field read here
/// is money, and no slot, decimals or depositId nears 2^53.
/// The largest integer a JS number holds exactly. On web a larger one may
/// already have been rounded by `jsonDecode`, so it is refused everywhere.
/// (On web `1.0` also decodes as the int 1: same value, so it is accepted.)
const _maxExactInt = 9007199254740991;

int _int(
  Map<String, dynamic> j,
  String key, {
  int min = 0,
  int max = _maxExactInt,
}) {
  final v = j[key];
  if (v is! int || v < min || v > max) _bad(key, v);
  return v;
}

String _oneOf(Map<String, dynamic> j, String key, Set<String> allowed) {
  final v = j[key];
  return v is String && allowed.contains(v) ? v : _bad(key, v);
}

/// Every `amountRaw` is a u64 on chain (lamports and SPL token amounts;
/// D1's `NUMERIC(20,0)`), so a larger one is not a real read.
final _u64End = BigInt.one << 64;

String _raw(Map<String, dynamic> j, String key) {
  final v = j[key];
  return v is String && _rawPattern.hasMatch(v) && BigInt.parse(v) < _u64End
      ? v
      : _bad(key, v);
}

/// An RFC 3339 UTC time ending in `Z`, the server's `Instant.toString()`
/// form (spec §6: "RFC 3339 UTC strings"). `DateTime.parse` alone takes
/// more: no offset (read as the phone's local time), an offset, even an
/// out-of-range one such as `+99:99` (read days away), a bare date, a
/// space or basic format, and a field out of range such as `2026-13-45`
/// or `24:00`, which it rolls over to another time. All are refused.
final _timePattern = RegExp(r'^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d(\.\d+)?Z$');

DateTime _time(Map<String, dynamic> j, String key) {
  final v = _req<String>(j, key);
  if (!_timePattern.hasMatch(v)) _bad(key, v);
  // A rolled-over field reads back as a different date and time.
  final written = v.substring(0, 19);
  final read = DateTime.parse('${written}Z').toIso8601String();
  return read.startsWith(written) ? DateTime.parse(v) : _bad(key, v);
}

/// Refuses an [amount] whose text is not [raw] moved [decimals] places
/// left with exactly [decimals] fraction digits, the server's own form
/// (spec §6, `movePointLeft(decimals).toPlainString()`): the text shown is
/// then the one canonical text, with no `-0`, leading zero or other scale.
void _checkScaled(String raw, int decimals, WireDecimal amount) {
  if (Decimal.parse(raw).shift(-decimals).toStringAsFixed(decimals) !=
      amount.text) {
    _bad('amount', amount.text);
  }
}
