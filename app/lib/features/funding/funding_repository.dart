import 'dart:async';

import 'package:decimal/decimal.dart';
import 'package:flutter/foundation.dart';

import '../../api/gateway_client.dart';
import '../../api/wire_decimal.dart';
import '../../scenario/scenario.dart';
import '../settings/settings_mock.dart';

/// The two assets money moves in and out as (VBE withdrawal spec
/// §4; crypto deposit spec §2).
enum FundingAsset {
  usdc('USDC', 6),
  sol('SOL', 9);

  const FundingAsset(this.symbol, this.decimals);

  final String symbol;

  /// On-chain decimals; the keypad never accepts more than these.
  final int decimals;

  static FundingAsset parse(String wire) => switch (wire) {
    'USDC' => usdc,
    'SOL' => sol,
    _ => throw FormatException('Unknown funding asset', wire),
  };
}

/// What one asset can be withdrawn as, per `GET /v1/funding/withdrawable`.
class Withdrawable {
  const Withdrawable({
    required this.asset,
    required this.available,
    required this.sweepAmount,
    required this.reserve,
    required this.feeLamports,
  });

  factory Withdrawable.fromJson(Map<String, dynamic> j) => Withdrawable(
    asset: FundingAsset.parse(j['asset'] as String),
    available: WireDecimal.parse(j['available']).value,
    sweepAmount: WireDecimal.parse(j['sweepAmount']).value,
    reserve: WireDecimal.parse(j['reserve']).value,
    feeLamports: BigInt.parse(j['feeEstimateLamports'] as String),
  );

  final FundingAsset asset;

  /// The most a normal withdrawal may send; for SOL the operating reserve is
  /// already kept back.
  final Decimal available;

  /// What "Max" sends: the whole balance less the fee (`sweepAll`).
  final Decimal sweepAmount;

  /// SOL kept for future fees unless the user sweeps.
  final Decimal reserve;
  final BigInt feeLamports;

  /// The network fee in SOL.
  Decimal get feeSol =>
      (Decimal.fromBigInt(feeLamports) / Decimal.fromInt(1000000000)).toDecimal(
        scaleOnInfinitePrecision: 9,
      );
}

/// A saved withdrawal address (`WithdrawalDestination`).
class SavedAddress {
  const SavedAddress({
    required this.id,
    required this.address,
    required this.createdAt,
    required this.usableAt,
    this.label,
  });

  factory SavedAddress.fromJson(Map<String, dynamic> j) => SavedAddress(
    id: j['destinationId'] as String,
    address: j['address'] as String,
    label: j['label'] as String?,
    createdAt: DateTime.parse(j['createdAt'] as String),
    usableAt: DateTime.parse(j['usableAt'] as String),
  );

  final String id;
  final String address;
  final String? label;
  final DateTime createdAt;

  /// When the address can receive money. The app adds no wait; a server
  /// that holds new addresses back says so here.
  final DateTime usableAt;

  bool readyAt(DateTime now) => !now.isBefore(usableAt);

  /// The name to show: the label, else "Saved address".
  String get name => (label == null || label!.trim().isEmpty)
      ? 'Saved address'
      : label!.trim();
}

/// `Withdrawal.state` (withdrawal spec §5.3).
enum WithdrawalState {
  pending,
  dryRun,
  rejected,
  submitted,
  confirmed,
  failed;

  static WithdrawalState parse(String wire) => switch (wire) {
    'PENDING' => pending,
    'DRY_RUN' => dryRun,
    'REJECTED' => rejected,
    'SUBMITTED' => submitted,
    'CONFIRMED' => confirmed,
    'FAILED' => failed,
    _ => throw FormatException('Unknown withdrawal state', wire),
  };

  /// The backend has stopped working on it. One terminal row can still
  /// change: a [failed] one Solana did not refuse ([Withdrawal.unconfirmed]),
  /// which the backend moves to [confirmed] if the transaction lands after
  /// all. So ask [Withdrawal.stillChecking] before treating a failed row as
  /// final.
  bool get terminal => this != pending && this != submitted;
}

/// One withdrawal, as the Gateway returns it.
class Withdrawal {
  const Withdrawal({
    required this.id,
    required this.asset,
    required this.amount,
    required this.sweepAll,
    required this.destinationId,
    required this.destinationAddress,
    required this.state,
    required this.feeLamports,
    required this.createdAt,
    this.rejectReason,
    this.txSignature,
    this.submittedAt,
    this.finalizedAt,
    this.recheckUntil,
  });

  factory Withdrawal.fromJson(Map<String, dynamic> j) => Withdrawal(
    id: j['withdrawalId'] as String,
    asset: FundingAsset.parse(j['asset'] as String),
    amount: WireDecimal.parse(j['amount']).value,
    sweepAll: j['sweepAll'] as bool,
    destinationId: j['destinationId'] as String,
    destinationAddress: j['destinationAddress'] as String,
    state: WithdrawalState.parse(j['state'] as String),
    rejectReason: j['rejectReason'] as String?,
    feeLamports: BigInt.parse(j['feeLamports'] as String),
    txSignature: j['txSignature'] as String?,
    createdAt: DateTime.parse(j['createdAt'] as String),
    submittedAt: _date(j['submittedAt']),
    finalizedAt: _date(j['finalizedAt']),
    recheckUntil: _date(j['recheckUntil']),
  );

  /// The `rejectReason` of a withdrawal Solana finalized with an error. It
  /// is the only reason on a failed row that proves the amount did not move
  /// (VBE withdrawal spec FR-19b), so it is the only one [refused] accepts.
  static const refusedReason = 'WITHDRAWAL_TX_ERROR';

  final String id;
  final FundingAsset asset;
  final Decimal amount;
  final bool sweepAll;
  final String destinationId;
  final String destinationAddress;
  final WithdrawalState state;
  final String? rejectReason;
  final BigInt feeLamports;
  final String? txSignature;
  final DateTime createdAt;
  final DateTime? submittedAt;
  final DateTime? finalizedAt;

  /// Until when the backend keeps looking this withdrawal's transaction up
  /// and can still move it to confirmed (VBE withdrawal spec FR-19b). The
  /// Gateway sends it only on a failed row whose transaction expired
  /// unconfirmed. It is null on every other row, and on any row from a
  /// Gateway that predates the field. Read it from the latest row, not from
  /// an earlier read.
  final DateTime? recheckUntil;

  /// Failed, and Solana said so: the transaction was finalized with an
  /// error, so the amount stayed in the wallet. The only failure the app may
  /// describe that way, and the only one it may offer to send again.
  bool get refused =>
      state == WithdrawalState.failed && rejectReason == refusedReason;

  /// Failed with nothing proving the amount stayed. Today that is a
  /// transaction Solana had not confirmed when its blockhash expired
  /// (`WITHDRAWAL_EXPIRED`): it was sent and can still land, so a second
  /// withdrawal could arrive as well as the first. Every reason other than
  /// [refusedReason] counts, a missing or unrecognised one included, so a
  /// reason the backend adds later is read as unknown and not as safe to
  /// send again.
  bool get unconfirmed => state == WithdrawalState.failed && !refused;

  /// True while the backend is still looking a failed withdrawal up at
  /// [now]: its outcome is unknown, neither sent nor failed. It follows
  /// [recheckUntil] alone and not the reason, because the backend sets that
  /// only on a row it is re-checking. False once it has passed, and when the
  /// Gateway sent none, because then nothing says a check is still running.
  bool stillChecking(DateTime now) {
    final until = recheckUntil;
    return state == WithdrawalState.failed &&
        until != null &&
        !now.isAfter(until);
  }

  Withdrawal copyWith({
    WithdrawalState? state,
    String? txSignature,
    DateTime? submittedAt,
    DateTime? finalizedAt,
    String? rejectReason,
    DateTime? recheckUntil,
  }) => Withdrawal(
    id: id,
    asset: asset,
    amount: amount,
    sweepAll: sweepAll,
    destinationId: destinationId,
    destinationAddress: destinationAddress,
    state: state ?? this.state,
    rejectReason: rejectReason ?? this.rejectReason,
    feeLamports: feeLamports,
    txSignature: txSignature ?? this.txSignature,
    createdAt: createdAt,
    submittedAt: submittedAt ?? this.submittedAt,
    finalizedAt: finalizedAt ?? this.finalizedAt,
    recheckUntil: recheckUntil ?? this.recheckUntil,
  );
}

DateTime? _date(Object? v) => v == null ? null : DateTime.parse(v as String);

/// A MoonPay checkout the server signed (`POST /v1/funding/onramp/sessions`).
class CardSession {
  const CardSession({required this.orderId, required this.url});

  factory CardSession.fromJson(Map<String, dynamic> j) => CardSession(
    orderId: j['orderId'] as String,
    url: Uri.parse(j['widgetUrl'] as String),
  );

  final String orderId;
  final Uri url;
}

/// One deposit that landed, for history and receipts. Live mode builds
/// these from the wallet's deposit rows (`GET /v1/accounts/me/wallet/
/// deposits`); the demo records its card deposits.
class FundingDeposit {
  const FundingDeposit({
    required this.asset,
    required this.amount,
    required this.arrived,
    this.txSignature,
    this.account,
    this.slot,
  });

  final String asset;
  final Decimal amount;
  final DateTime arrived;
  final String? txSignature;

  /// The user's own account it landed in (the token account).
  final String? account;
  final int? slot;
}

/// Where a cash-out is paid: a debit card or a bank account.
enum CashOutMethod { card, bank }

/// A cash-out's progress (MoonPay sell).
enum CashOutStep { sending, paying, paid, failed }

/// USDC sold for US dollars through MoonPay and paid to a card or bank.
class CashOut {
  const CashOut({
    required this.id,
    required this.usdc,
    required this.method,
    required this.lastFour,
    required this.createdAt,
    this.step = CashOutStep.sending,
  });

  final String id;
  final Decimal usdc;
  final CashOutMethod method;

  /// The card's or account's last four digits.
  final String lastFour;
  final DateTime createdAt;
  final CashOutStep step;

  CashOut copyWith({CashOutStep? step}) => CashOut(
    id: id,
    usdc: usdc,
    method: method,
    lastFour: lastFour,
    createdAt: createdAt,
    step: step ?? this.step,
  );

  String get destination => method == CashOutMethod.card
      ? 'Card ending $lastFour'
      : 'Bank account ending $lastFour';
}

/// A card deposit's progress.
enum CardOrderStep { paying, sending, settled, failed }

/// A card deposit as far as the app can know it: its [step], and the USDC
/// that reached the wallet once it [CardOrderStep.settled].
///
/// [delivered] is null before settlement on purpose. Until then MoonPay's
/// quote is only a claim (`OnrampOrder.cryptoAmount`, VBE
/// `gateway-openapi.yaml`); at `SETTLED` the backend has confirmed the
/// amount on chain, so only then is it shown as money that arrived.
@immutable
class CardOrder {
  const CardOrder(this.step, {this.delivered});

  /// Reads `GET /v1/funding/onramp/orders/{orderId}`.
  ///
  /// `CREATED` and `PENDING_PAYMENT` are still at checkout; `PENDING_DELIVERY`
  /// is paid and on its way; `SETTLED` is final. `FAILED` and `EXPIRED` read
  /// as failed: the contract lets them return to `PENDING_DELIVERY` if
  /// MoonPay later reports a delivery, and the balance shows that when it
  /// lands.
  factory CardOrder.fromJson(Map<String, dynamic> j) {
    final step = switch (j['status']) {
      'CREATED' || 'PENDING_PAYMENT' => CardOrderStep.paying,
      'PENDING_DELIVERY' => CardOrderStep.sending,
      'SETTLED' => CardOrderStep.settled,
      'FAILED' || 'EXPIRED' => CardOrderStep.failed,
      final other => throw FormatException('Unknown on-ramp status', other),
    };
    return CardOrder(
      step,
      delivered: step == CardOrderStep.settled
          ? WireDecimal.parseOrNull(j['cryptoAmount'])?.value
          : null,
    );
  }

  final CardOrderStep step;
  final Decimal? delivered;

  bool get done =>
      step == CardOrderStep.settled || step == CardOrderStep.failed;

  @override
  bool operator ==(Object other) =>
      other is CardOrder && other.step == step && other.delivered == delivered;

  @override
  int get hashCode => Object.hash(step, delivered);
}

/// Money in and out of the user's own wallet.
abstract interface class FundingRepository {
  /// True when this repository moves no real money (the demo).
  bool get simulated;

  /// Starts a card deposit of [dollars] whole US dollars.
  Future<CardSession> startCardDeposit(int dollars);

  /// Card order progress, as far as this repository can know it. Emits
  /// only changes, and ends once the order is settled or failed.
  Stream<CardOrder> cardOrder(String orderId);

  Future<List<Withdrawable>> withdrawable();
  Future<List<SavedAddress>> addresses();

  /// Saves [address]. [stepUpProof] is the `X-Vista-Step-Up` proof.
  Future<SavedAddress> saveAddress(
    String address, {
    String? label,
    String? stepUpProof,
  });
  Future<void> removeAddress(String id);

  /// Sends [amount] of [asset] to the saved address [addressId]. Reuse
  /// [idempotencyKey] when retrying the same request.
  Future<Withdrawal> withdraw({
    required FundingAsset asset,
    required Decimal amount,
    required String addressId,
    required bool sweepAll,
    required String idempotencyKey,
  });

  Future<Withdrawal> withdrawal(String id);

  /// Newest first.
  Future<List<Withdrawal>> withdrawals();

  /// True when USDC can be cashed out to a card or bank (MoonPay sell).
  /// The Gateway has no sell route yet, so live mode hides the option.
  bool get supportsCashOut;

  /// Sells [usdc] and pays it to [method] ending [lastFour].
  Future<CashOut> cashOut({
    required Decimal usdc,
    required CashOutMethod method,
    required String lastFour,
  });

  /// A cash-out's progress.
  Stream<CashOutStep> cashOutProgress(String id);

  /// Newest first.
  Future<List<CashOut>> cashOuts();
}

/// The demo: no backend, no money. Balances come from [Scenario.cashCents]
/// (as USDC) plus a fixed SOL balance; a card deposit adds to the cash, a
/// withdrawal takes from it, and both walk through their states on timers
/// so every screen can be seen.
class DemoFundingRepository implements FundingRepository {
  DemoFundingRepository({DateTime Function()? now, this.step = _step})
    : _now = now ?? DateTime.now;

  static const _step = Duration(milliseconds: 1600);

  /// How long each simulated state lasts.
  final Duration step;
  final DateTime Function() _now;

  /// The demo wallet's SOL, observable so the Account tab's cash line
  /// follows a demo withdrawal.
  static final solBalance = ValueNotifier<Decimal>(Decimal.parse('0.42'));
  static Decimal get sol => solBalance.value;
  static set sol(Decimal v) => solBalance.value = v;
  static const _feeLamports = 5000;
  static final _reserve = Decimal.parse('0.01');

  static final List<SavedAddress> _addresses = [];

  /// Deposits the demo has made, newest first.
  static final List<FundingDeposit> deposits = [];

  /// Cash-outs the demo has made, newest first.
  static final List<CashOut> _cashOuts = [];
  static final List<Withdrawal> _withdrawals = [];
  static int _seq = 0;

  /// Back to the fixture (Scenario.reset).
  static void reset() {
    sol = Decimal.parse('0.42');
    _addresses.clear();
    _withdrawals.clear();
    deposits.clear();
    _cashOuts.clear();
  }

  @override
  bool get simulated => true;

  @override
  Future<CardSession> startCardDeposit(int dollars) async {
    _pendingCard['demo-${++_seq}'] = dollars;
    return CardSession(
      orderId: 'demo-$_seq',
      url: Uri.parse('https://buy-sandbox.moonpay.com/'),
    );
  }

  static final Map<String, int> _pendingCard = {};

  @override
  Stream<CardOrder> cardOrder(String orderId) async* {
    yield const CardOrder(CardOrderStep.paying);
    await Future<void>.delayed(step);
    yield const CardOrder(CardOrderStep.sending);
    await Future<void>.delayed(step);
    final dollars = _pendingCard.remove(orderId);
    if (dollars != null) {
      Scenario.cashCents.value += dollars * 100;
      deposits.insert(
        0,
        FundingDeposit(
          asset: 'USDC',
          amount: Decimal.fromInt(dollars),
          arrived: _now(),
          txSignature: '4kPqDemo${_seq++}Xm2w',
        ),
      );
    }
    yield CardOrder(
      CardOrderStep.settled,
      delivered: dollars == null ? null : Decimal.fromInt(dollars),
    );
  }

  Decimal get _usdc =>
      (Decimal.fromInt(Scenario.cashCents.value) / Decimal.fromInt(100))
          .toDecimal();

  Decimal get _feeSol =>
      (Decimal.fromInt(_feeLamports) / Decimal.fromInt(1000000000)).toDecimal(
        scaleOnInfinitePrecision: 9,
      );

  @override
  Future<List<Withdrawable>> withdrawable() async {
    final solMax = sol - _feeSol;
    final solAvail = sol - _feeSol - _reserve;
    return [
      Withdrawable(
        asset: FundingAsset.usdc,
        available: _usdc,
        sweepAmount: _usdc,
        reserve: _reserve,
        feeLamports: BigInt.from(_feeLamports),
      ),
      Withdrawable(
        asset: FundingAsset.sol,
        available: solAvail < Decimal.zero ? Decimal.zero : solAvail,
        sweepAmount: solMax < Decimal.zero ? Decimal.zero : solMax,
        reserve: _reserve,
        feeLamports: BigInt.from(_feeLamports),
      ),
    ];
  }

  @override
  Future<List<SavedAddress>> addresses() async => List.of(_addresses);

  @override
  Future<SavedAddress> saveAddress(
    String address, {
    String? label,
    String? stepUpProof,
  }) async {
    if (address == SettingsMock.wallet) {
      throw const GatewayException(409, 'DESTINATION_IS_SELF');
    }
    if (_addresses.any((a) => a.address == address)) {
      throw const GatewayException(409, 'DESTINATION_EXISTS');
    }
    final now = _now();
    final saved = SavedAddress(
      id: 'dest-${++_seq}',
      address: address,
      label: label,
      createdAt: now,
      usableAt: now,
    );
    _addresses.add(saved);
    return saved;
  }

  @override
  Future<void> removeAddress(String id) async =>
      _addresses.removeWhere((a) => a.id == id);

  @override
  Future<Withdrawal> withdraw({
    required FundingAsset asset,
    required Decimal amount,
    required String addressId,
    required bool sweepAll,
    required String idempotencyKey,
  }) async {
    final existing = _withdrawals.where((w) => w.id == idempotencyKey);
    if (existing.isNotEmpty) return existing.first;
    if (Scenario.openOrders.value.isNotEmpty) {
      throw const GatewayException(409, 'ORDERS_OPEN');
    }
    if (_withdrawals.any((w) => !w.state.terminal)) {
      throw const GatewayException(409, 'WITHDRAWAL_IN_FLIGHT');
    }
    final dest = _addresses.where((a) => a.id == addressId);
    if (dest.isEmpty) throw const GatewayException(404, 'DESTINATION_UNKNOWN');
    if (!dest.first.readyAt(_now())) {
      throw const GatewayException(409, 'DESTINATION_COOLING_OFF');
    }
    final limits = {for (final w in await withdrawable()) w.asset: w};
    final ceiling = sweepAll
        ? limits[asset]!.sweepAmount
        : limits[asset]!.available;
    if (amount > ceiling) {
      throw const GatewayException(409, 'INSUFFICIENT_BALANCE');
    }
    // The money leaves now, as a submitted transfer does.
    if (asset == FundingAsset.usdc) {
      Scenario.cashCents.value -= (amount * Decimal.fromInt(100))
          .toBigInt()
          .toInt();
      sol -= _feeSol;
    } else {
      sol -= amount + _feeSol;
    }
    final now = _now();
    final w = Withdrawal(
      id: idempotencyKey,
      asset: asset,
      amount: amount,
      sweepAll: sweepAll,
      destinationId: addressId,
      destinationAddress: dest.first.address,
      state: WithdrawalState.submitted,
      feeLamports: BigInt.from(_feeLamports),
      txSignature: '5vGtDemo${_seq++}9kQe',
      createdAt: now,
      submittedAt: now,
    );
    _withdrawals.insert(0, w);
    unawaited(
      Future<void>.delayed(step * 2, () {
        final i = _withdrawals.indexWhere((x) => x.id == w.id);
        if (i >= 0) {
          _withdrawals[i] = w.copyWith(
            state: WithdrawalState.confirmed,
            finalizedAt: _now(),
          );
        }
      }),
    );
    return w;
  }

  @override
  Future<Withdrawal> withdrawal(String id) async =>
      _withdrawals.firstWhere((w) => w.id == id);

  @override
  Future<List<Withdrawal>> withdrawals() async => List.of(_withdrawals);

  @override
  bool get supportsCashOut => true;

  @override
  Future<CashOut> cashOut({
    required Decimal usdc,
    required CashOutMethod method,
    required String lastFour,
  }) async {
    if (Scenario.openOrders.value.isNotEmpty) {
      throw const GatewayException(409, 'ORDERS_OPEN');
    }
    if (usdc <= Decimal.zero || usdc > _usdc) {
      throw const GatewayException(409, 'INSUFFICIENT_BALANCE');
    }
    Scenario.cashCents.value -= (usdc * Decimal.fromInt(100))
        .toBigInt()
        .toInt();
    final c = CashOut(
      id: 'co-${++_seq}',
      usdc: usdc,
      method: method,
      lastFour: lastFour,
      createdAt: _now(),
    );
    _cashOuts.insert(0, c);
    return c;
  }

  @override
  Stream<CashOutStep> cashOutProgress(String id) async* {
    yield CashOutStep.sending;
    await Future<void>.delayed(step);
    _setCashOut(id, CashOutStep.paying);
    yield CashOutStep.paying;
    await Future<void>.delayed(step);
    _setCashOut(id, CashOutStep.paid);
    yield CashOutStep.paid;
  }

  void _setCashOut(String id, CashOutStep s) {
    final i = _cashOuts.indexWhere((c) => c.id == id);
    if (i >= 0) _cashOuts[i] = _cashOuts[i].copyWith(step: s);
  }

  @override
  Future<List<CashOut>> cashOuts() async => List.of(_cashOuts);
}
