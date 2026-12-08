import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../api/gateway_client.dart';
import 'wallet_repository.dart';

/// How often the wallet screen reads the balance and the newest deposits
/// while it is visible (spec 2026-10-28 §7). These reads are the only
/// display path: the `/v1/ws` `balances` subscription
/// ([WalletController.frames]) keeps the backend scanning and can only ask
/// for an earlier poll (owner decision 2026-10-28).
/// The cadence is fixed by §7: a `429` or `5xx` is a failed poll, retried
/// at the next tick with no backoff. Sizing the Gateway's per-subject rate
/// limit for it is the backend owner's call (review QP4-16).
const walletPollInterval = Duration(seconds: 10);

/// How many poll intervals without a good read before the shown balance is
/// stale, by the phone's own clock (§7).
const _staleAfterPolls = 3;

/// What a wallet call can be refused for, and the line that says which
/// account state to fix. All are `403` but `REGION_UNVERIFIED`, a `503`
/// that asks the user to come back later.
const walletGates = {
  'ACCOUNT_MISSING': 'Finish creating your account to use your wallet.',
  'ACCOUNT_LOCKED': 'Your account is locked.',
  'ACCOUNT_DELETED': 'This account has been deleted.',
  'TERMS_STALE': 'Accept the updated terms to see your wallet.',
  'REGION_BLOCKED': "Your wallet isn't available in your region.",
  'WALLET_NOT_READY': 'Your wallet is still being set up.',
  'REGION_UNVERIFIED': "We couldn't confirm your region. Try again later.",
};

/// The gate token [e] carries, or null when it is any other failure.
String? walletGateOf(Object e) {
  if (e is! GatewayException || !walletGates.containsKey(e.error)) {
    return null;
  }
  final status = e.error == 'REGION_UNVERIFIED' ? 503 : 403;
  return e.status == status ? e.error : null;
}

/// How the balance is shown. [stale] keeps the last good read on screen but
/// never as live; [error] has nothing to show yet.
enum BalanceView { loading, live, stale, error }

/// How the server ended a `/v1/ws` socket: its close [code] and [reason],
/// both null when no close frame came. A transport raises it as an error,
/// so every close is logged and only `4029` changes what happens next.
class BalancesClosed implements Exception {
  const BalancesClosed(this.code, this.reason);

  final int? code;
  final String? reason;

  @override
  String toString() => 'BalancesClosed($code $reason)';
}

/// The close code for "the subject already holds its maximum of
/// simultaneous sockets", which the contract says is never a retry loop.
const _connectionLimitReached = 4029;

/// The wallet screen's reads: the receive address once, then the balance
/// and the newest deposits page every [interval] while [start]ed.
///
/// Fail-closed throughout: a failed or undecodable poll applies nothing
/// and marks the balance stale; a read with a lower slot than the one shown
/// is older, so the shown one stays; a gate answer stops polling until the
/// user acts. Nothing compares a server timestamp with the phone's clock.
///
/// The slot rule holds per read, not per asset: a read's slot is the lowest
/// of the server's separate SOL and token answers, which spec §3 decides
/// are not one snapshot, so one asset's figure can step back to an older
/// answer under a Live badge until the next read.
class WalletController extends ChangeNotifier {
  WalletController(
    this._repository, {
    this.interval = walletPollInterval,
    this.frames,
  });

  final WalletRepository _repository;
  final Duration interval;

  /// Opens the `/v1/ws` `balances` subscription, held between [start] and
  /// [stop]. The backend scans for deposits only while it is open; a
  /// `deposit` frame asks for a poll now, so what is shown still comes from
  /// the checked REST reads. Null: REST only (tests). Web passes the stub
  /// (`balances_socket_stub.dart`): its stream ends at once and each tick
  /// reopens it, so no socket is ever opened.
  final Stream<String> Function()? frames;
  StreamSubscription<String>? _frames;

  /// Set by a `4029` close and cleared by [stop], so only the next [start]
  /// opens another socket.
  bool _atConnectionLimit = false;

  /// The receive address, once read; [walletError] when that read failed.
  Wallet? wallet;
  Object? walletError;

  /// The last good balance read, kept through failures and older reads.
  WalletBalance? balance;

  /// Every deposit seen, newest first by `(slot, depositId)`; null until a
  /// first page arrives.
  List<Deposit>? deposits;

  /// The history state of the last page read (the server's judgement).
  HistoryState? history;

  /// The cursor for the next older page; null on the last page.
  String? nextBefore;

  /// True when the last "load more" failed, so the screen can say so.
  bool loadMoreFailed = false;

  /// The gate token (a [walletGates] key) that stopped polling, or null.
  String? gate;

  /// True from a good read until [_staleAfter] passes or polling stops. A
  /// timer judges the age, not the wall clock, so setting the phone's time
  /// back can't keep a read live.
  bool _fresh = false;
  Timer? _staleTimer;
  bool _lastFailed = false;
  bool _lowerSlot = false;
  bool _loadedOlder = false;

  /// True while a poll runs. A tick or a `deposit` frame meanwhile sends
  /// nothing, so frame polls run one at a time and follow the server's sync
  /// cadence (§6.1: `pollAfterSeconds`, 2 to 300 s, or at once after a sync
  /// that pushed 100 rows), not the frame count. Sizing the per-subject REST
  /// limit for them is the backend owner's call (review QP4-16, QF5-07).
  bool _inFlight = false;

  /// Bumped by [stop]; a poll sent under an older one applies nothing.
  int _generation = 0;
  bool _disposed = false;
  Timer? _timer;

  /// How long a good read stays live with no newer one (§7), and how long
  /// any one read may take before it counts as failed.
  Duration get _staleAfter => interval * _staleAfterPolls;

  BalanceView get view {
    if (balance == null) {
      return _lastFailed ? BalanceView.error : BalanceView.loading;
    }
    final fresh = _fresh && !_lastFailed && !_lowerSlot;
    return fresh ? BalanceView.live : BalanceView.stale;
  }

  /// Reads the receive address. A failure other than a gate is kept in
  /// [walletError] for the screen to offer a retry.
  Future<void> loadWallet() async {
    try {
      wallet = await _repository.wallet().timeout(_staleAfter);
      walletError = null;
    } catch (e) {
      if (!_gated(e)) walletError = e;
    }
    _changed();
  }

  /// Polls now and every [interval] after, unless already running or
  /// stopped by a gate.
  void start() {
    if (gate != null || _timer != null) return;
    // Poll first: a socket that fails to open must not stop the REST
    // reads, which are the only display path.
    _timer = Timer.periodic(interval, (_) {
      unawaited(poll());
      _listen();
    });
    unawaited(poll());
    _listen();
  }

  /// Opens the subscription unless it is open; one that ends or fails is
  /// reopened on the next tick. A `4029` close is the exception: the
  /// contract says it is never a retry loop, so only the next [start] opens
  /// another socket. Whether to retry sooner is an open owner decision
  /// (review QF5-02).
  void _listen() {
    final open = frames;
    if (open == null || _frames != null || _atConnectionLimit) return;
    // [frames] must not deliver an event inside `listen()` itself, which
    // neither transport does: the handlers below name `s`.
    late final StreamSubscription<String> s;
    void closed() {
      if (identical(_frames, s)) _frames = null;
    }

    s = open().listen(
      (frame) {
        final j = _decoded(frame);
        final payload = j?['payload'];
        if (j == null || payload is! Map) return;
        if (j['type'] == 'update' &&
            j['channel'] == 'balances' &&
            payload['kind'] == 'deposit') {
          unawaited(poll());
        } else if (j['type'] == 'error' &&
            payload['error'] != 'balance_unverified') {
          // After `balance_unverified` the server keeps polling. Any other
          // token, a terminal gate or one this client does not know, means
          // it dropped the subscription but kept the socket, so close it and
          // let the next tick open a fresh one, which re-resolves the country
          // (contract `ErrorFrame` and the `balances` gate table).
          debugPrint('WalletController: balances error ${payload['error']}');
          unawaited(s.cancel());
          closed();
        }
      },
      onError: (Object e) {
        debugPrint('WalletController: balances socket $e');
        if (e is BalancesClosed && e.code == _connectionLimitReached) {
          _atConnectionLimit = true;
        }
        closed();
      },
      onDone: closed,
      cancelOnError: true,
    );
    _frames = s;
  }

  /// [frame] as a JSON object, or null when it is not one.
  static Map<String, Object?>? _decoded(String frame) {
    try {
      final j = jsonDecode(frame);
      return j is Map<String, Object?> ? j : null;
    } on FormatException {
      return null;
    }
  }

  /// Stops polling. The shown read is stale from here until a read sent
  /// after the next [start] answers: a poll still in flight applies
  /// nothing (it may have straddled a pause or a device sleep, which holds
  /// back the stale timer), and the next [start] does not wait for it.
  ///
  /// Only this closes the socket: a sign-out with the screen still up
  /// (review QP4-15) keeps the old token's subscription, and the backend's
  /// scan of that wallet, until Back, a pause or the `4001` at the token's
  /// `exp`. Closing it at sign-out is an open owner decision (review
  /// QF5-12).
  void stop() {
    _timer?.cancel();
    _timer = null;
    unawaited(_frames?.cancel());
    _frames = null;
    _atConnectionLimit = false;
    _generation++;
    _inFlight = false;
    _expire();
  }

  /// One poll: the newest deposits page, then the balance. A tick, or a
  /// `deposit` frame, while this generation's poll is in flight sends
  /// nothing; a row that poll's deposits read missed shows at the next tick,
  /// the §7 cadence (review F5-10). A poll in flight
  /// when [stop] runs is abandoned: it sends no read after the stop and
  /// applies nothing, and the next [start] polls without waiting for it,
  /// so quick pause and resume cycles can leave several abandoned reads
  /// outstanding, each until its own timeout.
  ///
  /// Either read failing fails the poll and applies neither: §7 counts a
  /// poll as both reads, and "the last poll failed" makes the balance
  /// stale. So a deposits-only outage (`503 STORE_UNAVAILABLE`, one row
  /// that fails decode) shows a good balance read as stale, or as an error
  /// before the first good poll. Whether history should fail on its own is
  /// the repo owner's call (review QP4-05).
  Future<void> poll() async {
    if (_inFlight || gate != null) return _changed();
    _inFlight = true;
    final generation = _generation;
    try {
      // Deposits first, so the balance answers last and its age counts
      // from then. Each read that has not answered within `_staleAfter`
      // fails the poll instead of holding it in flight for good, so one
      // poll can take up to twice that; the shown read goes stale on its
      // own timer meanwhile.
      final page = await _repository.deposits().timeout(_staleAfter);
      if (generation != _generation) return;
      for (final d in page.items) {
        _checkAsset(d.asset, d.mint, d.decimals);
      }
      final read = await _repository.balance().timeout(_staleAfter);
      if (generation != _generation) return;
      // The server answers only for the verified DID's wallet (spec §6), so
      // a read naming another address is not this wallet's balance.
      final w = wallet;
      if (w != null && read.walletAddress != w.walletAddress) {
        throw const FormatException('Wallet: balance for another address');
      }
      for (final a in [read.sol, read.usdc]) {
        _checkAsset(a.symbol, a.mint, a.decimals);
      }
      final shown = balance;
      _lowerSlot = shown != null && read.slot < shown.slot;
      if (!_lowerSlot) {
        balance = read;
        _fresh = true;
        _staleTimer?.cancel();
        if (!_disposed) _staleTimer = Timer(_staleAfter, _expire);
      }
      _lastFailed = false;
      _merge(page);
      if (!_loadedOlder) nextBefore = page.nextBefore;
    } catch (e) {
      if (generation == _generation && !_gated(e)) {
        _lastFailed = true;
        debugPrint('WalletController: $e');
      }
    } finally {
      if (generation == _generation) _inFlight = false;
    }
    _changed();
  }

  /// Reads the page older than [nextBefore] into [deposits].
  Future<void> loadMore() async {
    final before = nextBefore;
    if (before == null) return;
    try {
      final page = await _repository
          .deposits(before: before)
          .timeout(_staleAfter);
      for (final d in page.items) {
        _checkAsset(d.asset, d.mint, d.decimals);
      }
      _merge(page);
      nextBefore = page.nextBefore;
      _loadedOlder = true;
      loadMoreFailed = false;
    } catch (e) {
      if (!_gated(e)) loadMoreFailed = true;
    }
    _changed();
  }

  /// The user's explicit retry after `REGION_UNVERIFIED`: clears the gate;
  /// the screen then starts again.
  void retry() {
    gate = null;
    _changed();
  }

  /// Merges [page] by `depositId`, since a backfilled row can be older than
  /// rows already shown, and re-sorts newest first.
  ///
  /// Only each poll's first page is re-read (§7), so once "load more" has
  /// run the list can miss rows with no sign: a row backfilled below the
  /// first page, or the tail of a burst of more than one page between two
  /// polls. Reopening the screen reads them. Whether that gap stands is the
  /// repo owner's call (review QP4-11).
  void _merge(DepositPage page) {
    final byId = {
      for (final d in deposits ?? const <Deposit>[]) d.depositId: d,
      for (final d in page.items) d.depositId: d,
    };
    deposits = byId.values.toList()
      ..sort((a, b) {
        final bySlot = b.slot.compareTo(a.slot);
        return bySlot != 0 ? bySlot : b.depositId.compareTo(a.depositId);
      });
    history = page.history;
  }

  /// Refuses an amount whose mint or decimals are not what [wallet]'s
  /// `assets` give for [symbol]. Both come from the server's verified
  /// source (spec §2), so a disagreement fails the poll rather than show a
  /// misplaced decimal. Polling starts only once [wallet] is read and
  /// passes the receive check, so it is set whenever a read can be shown.
  void _checkAsset(String symbol, String? mint, int decimals) {
    final w = wallet;
    if (w == null) return;
    // One entry per symbol: with two, the scaling would be a guess.
    final asset = w.assets.where((a) => a.symbol == symbol).singleOrNull;
    // USDC always names its mint and native SOL never has one (the
    // contract's "absent for native SOL"), so a null on both sides, or a
    // SOL mint on both, is no match.
    if (asset == null ||
        asset.mint != mint ||
        (mint == null) != (symbol == 'SOL') ||
        asset.decimals != decimals) {
      throw FormatException('Wallet: $symbol does not match the wallet');
    }
  }

  bool _gated(Object e) {
    final token = walletGateOf(e);
    if (token == null) return false;
    gate = token;
    stop();
    return true;
  }

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  /// Ends the shown read's freshness: its deadline passed or polling
  /// stopped.
  void _expire() {
    _staleTimer?.cancel();
    _fresh = false;
    _changed();
  }

  @override
  void dispose() {
    _disposed = true;
    stop();
    super.dispose();
  }
}
