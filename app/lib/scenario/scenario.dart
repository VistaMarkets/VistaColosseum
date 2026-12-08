import '../features/market/chart_sheet.dart' show TimeframeRecents;
import '../features/moderation/moderation.dart';
import '../features/portfolio/portfolio_session.dart';

import 'package:decimal/decimal.dart';
import 'package:flutter/foundation.dart';

import '../charting/time_marks.dart';
import '../core/numeric/decimal_ops.dart';
import '../design_system/design_system.dart';
import '../features/live/live_feed.dart';
import '../features/live/market_prices.dart';
import '../features/make_market/make_market_mock.dart';
import '../features/market/market_mock.dart';
import '../features/markets/markets_mock.dart';
import '../features/people/follow_mock.dart';
import '../features/portfolio/portfolio_mock.dart';
import '../features/trade/trade_mock.dart';
import '../features/funding/funding_repository.dart';

/// A trader's record (VC-MKT-002), as [Scenario.record] derives it:
/// settled calls (right + wrong), open ones, unavailable ones (calls with
/// no outcome the record can count, in no other figure), the hit rate as
/// an integer percent (null with nothing settled), and the clock it is as
/// of.
typedef RecordMetrics = ({
  int settled,
  int right,
  int wrong,
  int open,
  int unavailable,
  int? hitRatePct,
  DateTime asOf,
});

/// Settled calls a hit rate needs before the app shows it as a record.
/// Below it, "% right" says nothing (1 of 1 is 100%, 0 of 1 is 0%), and
/// PRODUCT_STRATEGY.md §6 bans figures that look verified and aren't: the
/// record reads as new, with its count, instead.
const minSettledForRate = 10;

/// A record as screens show it: a hit rate only once [minSettledForRate]
/// calls have settled, and always with how many it covers.
extension RecordShown on RecordMetrics {
  /// [hitRatePct] once the record is established; null before.
  int? get shownHitRatePct => settled >= minSettledForRate ? hitRatePct : null;

  /// "71% right · 24 calls", "New · 3 settled", or null with nothing
  /// settled.
  String? get rightLabel => rightLabelOf(settled, hitRatePct);
}

/// [RecordShown.rightLabel] for any settled count and hit rate.
String? rightLabelOf(int settled, int? pct) {
  if (settled == 0 || pct == null) return null;
  return settled >= minSettledForRate
      ? '$pct% right · $settled calls'
      : 'New · $settled settled';
}

/// All mutable demo state, in one place. Seeded from the mocks, which are
/// the fixture and never live state; [reset] puts every value back to that
/// seed. Identities, prices and calls stay const fixtures and are not here.
///
/// Simulated: nothing is sent, and nothing survives a restart. Money is
/// `int` cents.
abstract final class Scenario {
  /// Which fixture the demo runs on; shown when the demo is reset.
  static const fixtureVersion = 'fixture-v1';

  /// `--dart-define=HAS_MARKET=true` starts with the user's market listed.
  static const _startWithMarket = bool.fromEnvironment('HAS_MARKET');

  static final cashCents = ValueNotifier<int>(PortfolioMock.cashCents);
  static final positions = ValueNotifier<List<PortfolioPosition>>(
    PortfolioMock.positions,
  );
  static final openOrders = ValueNotifier<List<OpenOrder>>(
    OpenOrdersMock.orders,
  );

  /// The user's own market: whether it is listed, its ticker (suggested
  /// before listing), its id once listed (the symbol, as markets use), and
  /// when it was listed: the clock at listing, or the seed's
  /// [YourMarketMock.listedAt] when `HAS_MARKET` starts with it listed.
  static final hasMarket = ValueNotifier<bool>(_startWithMarket);
  static final ticker = ValueNotifier<String>(PortfolioMock.marketSymbol);
  static final marketId = ValueNotifier<String?>(_seedMarketId);
  static final listedAt = ValueNotifier<DateTime?>(_seedListedAt);

  /// The user's own market cap in int cents (VC-MKT-001), derived each
  /// time it is read from [hasMarket], [listedAt] and [marketId]; nothing
  /// stores it, so listing sets it and [reset] clears it. Null with no
  /// market, or before [listedAt] is written. The `HAS_MARKET` seed
  /// ([ownCapHasHistory]) keeps its fixture cap; any other listing starts
  /// at [MakeMarketMock.startingCapCents].
  static int? get ownCapCents {
    if (!hasMarket.value || listedAt.value == null) return null;
    return ownCapHasHistory
        ? YourMarketMock.seededCapCents
        : MakeMarketMock.startingCapCents;
  }

  /// Whether the listed market is the `HAS_MARKET` seed: listed at
  /// [YourMarketMock.listedAt] under [PortfolioMock.marketSymbol]. Only the
  /// seed has cap history. App code never writes [clock] (only [reset] and
  /// tests do), so a fresh listing's [listedAt] never equals the seed's.
  /// A test that lists the symbol at an equal [DateTime] reads as the
  /// seed; `==` also compares the zone, so a UTC copy reads as fresh.
  static bool get ownCapHasHistory =>
      hasMarket.value &&
      listedAt.value == YourMarketMock.listedAt &&
      marketId.value == PortfolioMock.marketSymbol;

  /// What the cap moved by over [span] (an index of [PortfolioMock.spans]),
  /// in int cents: the seed's fixture moves, or 0 for a fresh listing or
  /// no market. Throws a [RangeError] for an index out of range.
  static int ownCapMoveCents(int span) {
    RangeError.checkValidIndex(span, PortfolioMock.spans);
    return ownCapHasHistory ? YourMarketMock.seededCapMovesCents[span] : 0;
  }

  /// Fires when any value [ownCapCents] derives from changes. One
  /// instance, so a builder keeps its subscription across builds.
  static final Listenable ownCap = Listenable.merge([
    hasMarket,
    listedAt,
    marketId,
  ]);

  /// Liked calls, keyed `callerHandle/ticker`.
  static final liked = ValueNotifier<Set<String>>(const {});

  /// Starred assets and trader markets, in the order starred.
  static final favoriteAssets = ValueNotifier<List<String>>(
    MarketsMock.assetFavorites,
  );
  static final favoriteTraders = ValueNotifier<List<String>>(
    MarketsMock.traderFavorites,
  );

  /// The user's Followers and Following lists, and the handles the user
  /// follows (every Follow button reads this).
  static final followers = ValueNotifier<List<FollowPerson>>(
    FollowMock.followers,
  );
  static final following = ValueNotifier<List<FollowPerson>>(
    FollowMock.following,
  );
  static final followed = ValueNotifier<Set<String>>(_seedFollowed);

  /// The demo's "now", fixed at the fixture's start (where charts end).
  static final clock = ValueNotifier<DateTime>(TradeMock.chartEnd);

  /// Filled paper orders, newest first.
  static final receipts = ValueNotifier<List<OrderReceipt>>(const []);

  /// Markets whose price context has expired: a market order on one fails
  /// until [refreshPrice] (the ticket's Retry).
  static final stalePrices = ValueNotifier<Set<String>>(TradeMock.stalePrices);

  /// Fee credits to the user's market, newest first: the demo ledger
  /// (VC-MKT-004). Every fee total is summed from these, never stored.
  static final feeEntries = ValueNotifier<List<FeeEntry>>(YourMarketMock.fees);

  /// Published calls' receipts (VC-REC-001). Record lists and Call details
  /// resolve to these; paper fills stay in [receipts].
  static final callReceipts = ValueNotifier<List<CallReceipt>>(seedCalls);

  /// Presenter-only (Settings › Simulate load failure): the Explore list
  /// shows its failed state until Retry turns this off. Nothing else
  /// reads it.
  static final marketsLoadFails = ValueNotifier<bool>(false);

  /// Who the demo acts as (VC-DEM-004). [cashCents], [positions],
  /// [openOrders] and [receipts] hold this persona's books; the other's
  /// wait in [_parked]. Everything else is shared, and
  /// the fee ledger is the creator's.
  static final activePersona = ValueNotifier<Persona>(Persona.creator);
  static Books _parked = _copierSeed;

  static const Books _copierSeed = (
    cashCents: PortfolioMock.copierCashCents,
    positions: [],
    openOrders: [],
    receipts: [],
  );

  static Books get _active => (
    cashCents: cashCents.value,
    positions: positions.value,
    openOrders: openOrders.value,
    receipts: receipts.value,
  );

  /// [p]'s books, active or parked.
  static Books booksOf(Persona p) =>
      p == activePersona.value ? _active : _parked;

  /// Acts as the other persona. Each keeps its own books; nothing
  /// financial changes, it only changes hands.
  static void switchPersona() {
    final next = _parked;
    _parked = _active;
    cashCents.value = next.cashCents;
    positions.value = next.positions;
    openOrders.value = next.openOrders;
    receipts.value = next.receipts;
    activePersona.value = activePersona.value == Persona.creator
        ? Persona.copier
        : Persona.creator;
  }

  /// The copy fee [intent] pays on a fill: [kCopyFeeCents] when it comes
  /// from a call someone other than the active persona made, else 0.
  /// The accounts that have accepted the first-trade leverage warning
  /// (Terms §8, §15): once per account, before its first order. The
  /// creator has traded before; the copier hasn't. Kept for the session.
  static final riskAccepted = ValueNotifier<Set<Persona>>(_seedRiskAccepted);
  static const _seedRiskAccepted = {Persona.creator};

  /// Whether the active account still has to see the warning.
  static bool get needsRiskWarning =>
      !riskAccepted.value.contains(activePersona.value);

  /// The active account accepts the warning.
  static void acceptRisk() =>
      riskAccepted.value = {...riskAccepted.value, activePersona.value};

  /// The accounts that have seen the public-record notice (Terms §9):
  /// once per account, before its first post. The creator has posted
  /// before; the copier hasn't. Kept for the session.
  static final recordNoticeSeen = ValueNotifier<Set<Persona>>(
    _seedRecordNoticeSeen,
  );
  static const _seedRecordNoticeSeen = {Persona.creator};

  /// Whether the active account still has to see the notice.
  static bool get needsRecordNotice =>
      !recordNoticeSeen.value.contains(activePersona.value);

  /// The active account has seen the notice.
  static void seeRecordNotice() =>
      recordNoticeSeen.value = {...recordNoticeSeen.value, activePersona.value};

  static int copyFeeCents(OrderIntent intent) {
    final author = intent.sourceAuthorHandle;
    return author == null || author == activePersona.value.handle
        ? 0
        : kCopyFeeCents;
  }

  /// Copy fees the creator earned, newest first (the ledger's copy
  /// section). Fee totals elsewhere count market credits only.
  static List<FeeEntry> get copyFees => [
    for (final e in feeEntries.value)
      if (e.kind == FeeKind.copyFee) e,
  ];

  static String? get _seedMarketId =>
      _startWithMarket ? PortfolioMock.marketSymbol : null;

  static DateTime? get _seedListedAt =>
      _startWithMarket ? YourMarketMock.listedAt : null;

  /// A handle's last entry wins, as the follow lists showed it.
  static Set<String> get _seedFollowed => Set.unmodifiable({
    for (final MapEntry(:key, :value) in {
      for (final p in [...FollowMock.followers, ...FollowMock.following])
        p.handle: p.following,
    }.entries)
      if (value) key,
  });

  /// Follows or unfollows [handle]. Local only: nothing is sent anywhere.
  static void toggleFollow(String handle) {
    final f = followed.value;
    followed.value = Set.unmodifiable(
      f.contains(handle) ? f.where((h) => h != handle) : {...f, handle},
    );
  }

  /// The credits of the user's listed market dated at or after its listing:
  /// none before listing, none for a market listed under another ticker,
  /// and none from before a fresh listing existed to earn them.
  static List<FeeEntry> get marketFees {
    final since = listedAt.value;
    if (since == null) return const [];
    return [
      for (final e in feeEntries.value)
        if (e.kind == FeeKind.credit &&
            e.marketId == marketId.value &&
            !e.at.isBefore(since))
          e,
    ];
  }

  /// What [marketFees] add up to, in int cents.
  static int get marketFeesCents =>
      marketFees.fold(0, (sum, e) => sum + e.amountCents);

  /// [author]'s record, derived from [callReceipts] as of [clock] each
  /// time it is read; nothing stores it. Each call counts by its outcome
  /// at the clock ([outcomeAt]): right and wrong calls have
  /// settled, open ones have not, and a call with no outcome is counted
  /// as unavailable and in no other figure, never dropped. The hit rate is
  /// right ÷ settled as an integer percent, rounded half up in integer
  /// arithmetic.
  ///
  /// Capital-independent: it counts outcomes only and never reads a
  /// call's paper trade size ([CallReceipt.sizeCents]), so two traders
  /// with the same outcomes get the same record whatever they staked.
  static RecordMetrics record(String author) {
    var right = 0, wrong = 0, open = 0, unavailable = 0;
    for (final c in callReceipts.value) {
      if (c.author != author) continue;
      switch (outcomeAt(c, clock.value)) {
        case CallOutcome.right:
          right++;
        case CallOutcome.wrong:
          wrong++;
        case CallOutcome.open:
          open++;
        case null:
          unavailable++;
      }
    }
    final settled = right + wrong;
    return (
      settled: settled,
      right: right,
      wrong: wrong,
      open: open,
      unavailable: unavailable,
      hitRatePct: settled == 0 ? null : (right * 100 + settled ~/ 2) ~/ settled,
      asOf: clock.value,
    );
  }

  /// [c]'s outcome as of [at]. A right or wrong call has settled only once
  /// its settlement date ([CallReceipt.settledAt], "Sep 12", read in
  /// [at]'s year) is on or before [at]'s day; settling later, it is still
  /// open at [at]. A verdict with no settlement date in that form cannot be
  /// placed against the clock, so it has no outcome there (unavailable).
  static CallOutcome? outcomeAt(CallReceipt c, DateTime at) {
    final result = c.result;
    if (result == null || result == CallOutcome.open) return result;
    if (c.settledAt?.split(' ') case [final m, final d]) {
      final month = monthAbbrs.indexOf(m) + 1;
      final day = int.tryParse(d);
      if (month > 0 && day != null) {
        final on = DateTime(at.year, month, day);
        return on.isAfter(at) ? CallOutcome.open : result;
      }
    }
    return null;
  }

  /// Retry's refresh: [symbol]'s price context is current again.
  static void refreshPrice(String symbol) => stalePrices.value =
      Set.unmodifiable(stalePrices.value.where((s) => s != symbol));

  /// Whether [symbol] is an asset with a quote. A trader market's handle
  /// is not: trader-index tickets are not built (VC-MKT-005).
  static bool tradable(String symbol) => TradeMock.quotes.containsKey(symbol);

  /// Why [intent] can't be placed, or null. Tickets show it on their
  /// button. [placeOrder] refuses with it, so no caller places a trader
  /// market above 1x, a bad size, price or exit, a leverage under 1x, a
  /// reduce-only market order, or more than cash covers.
  static String? problem(OrderIntent intent) {
    // A real portfolio is on screen: a paper fill must not join it.
    if (PortfolioSession.live) return paperTradingOff;
    // A trader's market trades at 1x, paid in full (TPX).
    if (!tradable(intent.symbol) && intent.leverage != 1) return traderOneX;
    if (intent.leverage < 1) return 'Choose a leverage';
    if (intent.units <= Decimal.zero) return 'Enter a size';
    if (intent.price <= Decimal.zero) return 'Enter a price';
    if (!_level(intent.takeProfit)) return 'Enter a take profit';
    if (!_level(intent.stopLoss)) return 'Enter a stop loss';
    // Reduce only shrinks a position the other way; it never opens one.
    if (intent.reduceOnly && intent.kind == OrderKind.market) {
      if (reducible(intent) == null) {
        final other = intent.side == TradeSide.long ? 'short' : 'long';
        return 'No ${intent.symbol} $other to reduce';
      }
      // It frees margin rather than using it: only the fee comes from cash.
      return intent.feeCents > cashCents.value ? notEnoughFunds : null;
    }
    // Adding needs the position still open, on this market and side.
    if (intent.addTo != null) {
      final p = addingTo(intent);
      if (p == null) return 'Position closed';
      if (intent.leverage != p.leverage) return 'Keep its leverage';
    }
    // Margin alone first: past cash, margin + fee need not fit an int.
    if (intent.marginCents > cashCents.value) return notEnoughFunds;
    if (intent.notionalCents > OrderIntent.maxNotionalCents) {
      return 'Size too large';
    }
    if (intent.marginCents <= 0) return 'Size too small';
    // A copy that would fill pays its copy fee from the same cash.
    final copyFee = intent.kind == OrderKind.market ? copyFeeCents(intent) : 0;
    if (intent.totalCents + copyFee > cashCents.value) return notEnoughFunds;
    return null;
  }

  /// An exit is unset, or a real price.
  static bool _level(Decimal? price) => price == null || price > Decimal.zero;

  /// The most margin cash covers at [leverage], leaving room for the fee
  /// and any [copyFeeCents] on top.
  static int maxMarginCents(int leverage, int feeBps, {int copyFeeCents = 0}) =>
      (cashCents.value - copyFeeCents) * 10000 ~/ (10000 + leverage * feeBps);

  /// The one write path for orders. A market order debits margin + fee,
  /// adds one position and one receipt; a limit or stop rests in Open
  /// orders. A repeat of an action that changed state returns what it did
  /// and changes nothing more; a failure changed nothing, so the same
  /// action may be retried.
  static OrderResult placeOrder(OrderIntent intent) {
    final id = intent.actionId;
    for (final r in receipts.value) {
      if (r.id == id) return OrderFilled(r);
    }
    for (final o in openOrders.value) {
      if (o.id == id) return OrderResting(o);
    }
    if (_reduced[id] case final done?) return done;
    final problem = Scenario.problem(intent);
    if (problem != null) return OrderFailed(problem);
    if (intent.reduceOnly && intent.kind == OrderKind.market) {
      return _reduce(intent);
    }
    final price = intent.price;
    final decimals = MarketPrices.decimalsOf(price, compact: true);
    if (intent.kind != OrderKind.market) {
      final order = OpenOrder(
        id: id,
        asset: intent.name,
        symbol: intent.symbol,
        coinAsset: intent.icon,
        side: intent.side,
        leverage: intent.leverage,
        limitPrice: price,
        quantity: intent.units,
        filled: Decimal.zero,
        decimals: decimals,
        quantityDecimals: intent.unitDecimals,
        takeProfit: intent.takeProfit,
        stopLoss: intent.stopLoss,
        reduceOnly: intent.reduceOnly,
        addTo: intent.addTo,
      );
      openOrders.value = List.unmodifiable([order, ...openOrders.value]);
      return OrderResting(order);
    }
    if (stalePrices.value.contains(intent.symbol)) {
      return const OrderFailed(priceExpired);
    }
    final long = intent.side == TradeSide.long;
    final copyFee = copyFeeCents(intent);
    final receipt = OrderReceipt(
      id: id,
      symbol: intent.symbol,
      name: intent.name,
      side: intent.side,
      leverage: intent.leverage,
      units: intent.units,
      price: price,
      notionalCents: intent.notionalCents,
      marginCents: intent.marginCents,
      feeCents: intent.feeCents,
      at: clock.value,
      copyFeeCents: copyFee,
      sourceCallId: intent.sourceCallId,
      sourceAuthorHandle: intent.sourceAuthorHandle,
    );
    final position = PortfolioPosition(
      id: id,
      title: intent.name,
      side: intent.side,
      leverage: intent.leverage,
      coinAsset: intent.icon,
      sparkAsset: VistaAssets.spark24UpA,
      pnl: r'+$0.00',
      pnlPercent: '+0.0%',
      notionalCents: receipt.notionalCents,
      marginCents: receipt.marginCents,
      // Just filled: no funding period has passed yet.
      fundingCents: 0,
      detail: PositionDetail(
        avatar: intent.icon,
        opened: 'just now',
        pnl: r'+$0.00',
        size: '${formatCents(receipt.notionalCents)} position',
        symbol: intent.symbol,
        price: price,
        entry: price,
        // An order placed without exits has none: the sheets show no
        // line or row for them. These values only anchor the chart.
        takeProfit: intent.takeProfit ?? price * d(long ? '1.07' : '0.93'),
        stopLoss: intent.stopLoss ?? price * d(long ? '0.979' : '1.021'),
        takeProfitSet: intent.takeProfit != null,
        stopLossSet: intent.stopLoss != null,
        decimals: decimals,
      ),
    );
    cashCents.value -= receipt.totalCents;
    if (addingTo(intent) case final into?) {
      final rest = [...positions.value];
      rest[rest.indexOf(into)] = _grown(into, receipt);
      positions.value = List.unmodifiable(rest);
    } else {
      positions.value = List.unmodifiable([position, ...positions.value]);
    }
    receipts.value = List.unmodifiable([receipt, ...receipts.value]);
    // The ledger is the creator's: it earns a copier's copy fee. A copy
    // the creator makes of someone else's call pays that author, who has
    // no ledger in the demo.
    if (copyFee > 0 && activePersona.value != Persona.creator) {
      feeEntries.value = List.unmodifiable([
        FeeEntry(
          id: 'copy-$id',
          marketId: ticker.value,
          eventTitle: 'Copy fee',
          amountCents: copyFee,
          at: clock.value,
          kind: FeeKind.copyFee,
          sourceCallId: intent.sourceCallId,
          counterparty: activePersona.value.handle,
          asset: intent.symbol,
        ),
        ...feeEntries.value,
      ]);
    }
    return OrderFilled(receipt);
  }

  /// The open position [intent] adds to: its [OrderIntent.addTo], still
  /// open, on the same market and side. Null otherwise.
  static PortfolioPosition? addingTo(OrderIntent intent) {
    for (final p in positions.value) {
      if (p.id == intent.addTo &&
          p.detail.symbol == intent.symbol &&
          p.side == intent.side) {
        return p;
      }
    }
    return null;
  }

  /// [p]'s entry once [units] worth [notionalCents] join it: the
  /// size-weighted average of both.
  static Decimal _averaged(
    PortfolioPosition p,
    int notionalCents,
    Decimal units,
  ) {
    final held =
        divide(
          Decimal.fromInt(p.notionalCents).shift(-2),
          p.detail.entry,
          scale: 8,
        ) ??
        Decimal.zero;
    return divide(
          Decimal.fromInt(p.notionalCents + notionalCents).shift(-2),
          held + units,
          scale: 8,
        ) ??
        p.detail.entry;
  }

  /// The entry [intent]'s position would have once it fills: its own price,
  /// or, adding to a position, the average of the two.
  static Decimal entryAfter(OrderIntent intent) => switch (addingTo(intent)) {
    final p? => _averaged(p, intent.notionalCents, intent.units),
    null => intent.price,
  };

  /// The rough liquidation of [intent]'s position once it fills: adding,
  /// the whole position's at its averaged entry, not the added part's.
  static Decimal liquidationAfter(OrderIntent intent) => roughLiquidation(
    entryAfter(intent),
    intent.leverage,
    long: intent.side == TradeSide.long,
  );

  /// [p] with [fill] added: size and margin summed, the entry the
  /// size-weighted average of both, its exits and P/L kept (the added part
  /// fills at the price, so it has none yet).
  static PortfolioPosition _grown(PortfolioPosition p, OrderReceipt fill) {
    final d = p.detail;
    final notional = p.notionalCents + fill.notionalCents;
    final entry = _averaged(p, fill.notionalCents, fill.units);
    return PortfolioPosition(
      id: p.id,
      title: p.title,
      side: p.side,
      leverage: p.leverage,
      sparkAsset: p.sparkAsset,
      pnl: p.pnl,
      pnlPercent: p.pnlPercent,
      notionalCents: notional,
      marginCents: p.marginCents + fill.marginCents,
      fundingCents: p.fundingCents,
      coinAsset: p.coinAsset,
      initial: p.initial,
      detail: PositionDetail(
        avatar: d.avatar,
        opened: d.opened,
        pnl: d.pnl,
        size: '${formatCents(notional)} position',
        symbol: d.symbol,
        price: d.price,
        entry: entry,
        takeProfit: d.takeProfit,
        stopLoss: d.stopLoss,
        decimals: d.decimals,
        takeProfitSet: d.takeProfitSet,
        stopLossSet: d.stopLossSet,
        // A venue's figure no longer holds for the bigger position.
        liquidation: null,
      ),
    );
  }

  /// The open position a reduce-only market order would shrink: the same
  /// market, the other side. Null when there's none.
  static PortfolioPosition? reducible(OrderIntent intent) {
    for (final p in positions.value) {
      if (p.detail.symbol == intent.symbol && p.side != intent.side) return p;
    }
    return null;
  }

  /// Reduce-only results, by action, so a repeat changes nothing more.
  static final _reduced = <String, OrderReduced>{};

  /// Shrinks [intent]'s position by its size, or closes it when the order
  /// is at least as big; never past zero, so it never flips. The freed
  /// part goes to History as a close does; the fee comes from cash.
  static OrderReduced _reduce(OrderIntent intent) {
    final p = reducible(intent)!;
    final cut = intent.notionalCents < p.notionalCents
        ? intent.notionalCents
        : p.notionalCents;
    final closes = cut >= p.notionalCents;
    final rest = [...positions.value];
    final at = rest.indexOf(p);
    if (closes) {
      rest.removeAt(at);
    } else {
      rest[at] = _shrunk(p, p.notionalCents - cut);
    }
    positions.value = List.unmodifiable(rest);
    cashCents.value -= intent.feeCents;
    final done = OrderReduced(position: p, reducedCents: cut, closed: closes);
    _reduced[intent.actionId] = done;
    return done;
  }

  /// [p] at [notionalCents]: margin and P/L in proportion.
  static PortfolioPosition _shrunk(PortfolioPosition p, int notionalCents) {
    int part(int cents) => cents * notionalCents ~/ p.notionalCents;
    final pnl = _scaledMoney(p.pnl, notionalCents, p.notionalCents);
    final d = p.detail;
    return PortfolioPosition(
      id: p.id,
      title: p.title,
      side: p.side,
      leverage: p.leverage,
      sparkAsset: p.sparkAsset,
      pnl: pnl,
      pnlPercent: p.pnlPercent,
      notionalCents: notionalCents,
      marginCents: part(p.marginCents),
      fundingCents: switch (p.fundingCents) {
        final f? => part(f),
        null => null,
      },
      coinAsset: p.coinAsset,
      initial: p.initial,
      detail: PositionDetail(
        avatar: d.avatar,
        opened: d.opened,
        pnl: _scaledMoney(d.pnl, notionalCents, p.notionalCents),
        size: '${formatCents(notionalCents)} position',
        symbol: d.symbol,
        price: d.price,
        entry: d.entry,
        takeProfit: d.takeProfit,
        stopLoss: d.stopLoss,
        decimals: d.decimals,
        takeProfitSet: d.takeProfitSet,
        stopLossSet: d.stopLossSet,
        liquidation: d.liquidation,
      ),
    );
  }

  /// A signed amount like "+$90" or "−$1,204.50" times [n] / [of], in the
  /// same form; anything else unchanged.
  static String _scaledMoney(String money, int n, int of) {
    final m = RegExp(r'^([+−-])\$([\d,]+(?:\.\d+)?)$').firstMatch(money);
    if (m == null) return money;
    final cents =
        (Decimal.parse(m[2]!.replaceAll(',', '')) * Decimal.fromInt(100))
            .toBigInt()
            .toInt();
    final scaled = formatCents(cents * n ~/ of);
    final decimals = m[2]!.contains('.');
    return '${m[1]}${decimals ? scaled : scaled.replaceAll(RegExp(r'\.\d+$'), '')}';
  }

  /// Puts every value back to the fixture seed. [withMarket] overrides the
  /// `HAS_MARKET` start, for tests that need one or the other.
  static void reset({bool withMarket = _startWithMarket}) {
    // The demo's deposits, withdrawals and saved addresses go back too.
    DemoFundingRepository.reset();
    cashCents.value = PortfolioMock.cashCents;
    positions.value = PortfolioMock.positions;
    openOrders.value = OpenOrdersMock.orders;
    hasMarket.value = withMarket;
    ticker.value = PortfolioMock.marketSymbol;
    marketId.value = withMarket ? PortfolioMock.marketSymbol : null;
    listedAt.value = withMarket ? YourMarketMock.listedAt : null;
    liked.value = const {};
    favoriteAssets.value = MarketsMock.assetFavorites;
    favoriteTraders.value = MarketsMock.traderFavorites;
    followers.value = FollowMock.followers;
    following.value = FollowMock.following;
    followed.value = _seedFollowed;
    clock.value = TradeMock.chartEnd;
    receipts.value = const [];
    stalePrices.value = TradeMock.stalePrices;
    feeEntries.value = YourMarketMock.fees;
    callReceipts.value = seedCalls;
    marketsLoadFails.value = false;
    activePersona.value = Persona.creator;
    _parked = _copierSeed;
    riskAccepted.value = _seedRiskAccepted;
    _reduced.clear();
    recordNoticeSeen.value = _seedRecordNoticeSeen;
    Moderation.reset();
    TimeframeRecents.reset();
  }
}

/// The demo's two identities: the creator (today's seed) and a copier
/// with its own paper cash.
enum Persona {
  creator(PortfolioMock.handle, 'Creator'),
  copier(PortfolioMock.copierHandle, 'Copier');

  const Persona(this.handle, this.label);
  final String handle;
  final String label;
}

/// One persona's books: its financial state.
typedef Books = ({
  int cashCents,
  List<PortfolioPosition> positions,
  List<OpenOrder> openOrders,
  List<OrderReceipt> receipts,
});

/// What a copier pays per confirmed copy, flat (fixture constant).
const kCopyFeeCents = 500;

/// The copy line a review and a receipt show.
String copyLine(String author, int cents) =>
    'Copying @$author   ${formatCents(cents)} copy fee';

/// What a ticket can place: market fills at once, limit and stop rest.
enum OrderKind { market, limit, stop }

/// The funds failure, worded the same on both tickets and in the store.
const notEnoughFunds = 'Not enough funds';

/// Why tickets refuse while live mode shows the user's real portfolio.
const paperTradingOff = 'Paper trading is off with a real portfolio';

/// The stale-price failure, the one a ticket offers Retry for.
const priceExpired = 'Price expired';

/// What a trader-index ticket says instead of placing (VC-MKT-005).
/// Why a trader-market order at any other leverage is refused.
const traderOneX = 'Trader markets trade at 1x';

/// The rough liquidation price the demo shows where no venue sends one:
/// entry less the margin, plus a half-percent maintenance buffer (flipped
/// for a short), worked out exactly and rounded once to the places a price
/// at [entry] is kept.
Decimal roughLiquidation(Decimal entry, int leverage, {required bool long}) {
  final l = Decimal.fromInt(leverage);
  final buffered = entry * d(long ? '1.005' : '0.995') * l;
  final places = MarketPrices.decimalsOf(entry);
  return divide(long ? buffered - entry : buffered + entry, l, scale: places) ??
      entry;
}

/// One order as a ticket asks for it. [actionId] is minted once when the
/// ticket opens and reused on every confirm of it. Its size and prices are
/// exact Decimals and its costs int cents (VC-ORD-003, #4): the notional is
/// [units] × [price] rounded once into cents, unless a ticket hands over
/// [notionalCents] it already holds exactly (the feed ticket's margin ×
/// leverage). The review shows the costs and [Scenario.placeOrder] stores
/// them in the receipt and the position; nothing recomputes them.
class OrderIntent {
  OrderIntent({
    required this.actionId,
    required this.symbol,
    required this.name,
    required this.side,
    required this.units,
    required this.price,
    required this.leverage,
    this.kind = OrderKind.market,
    this.icon = VistaAssets.coinPlaceholder,
    this.takeProfit,
    this.stopLoss,
    this.reduceOnly = false,
    this.addTo,
    this.sourceCallId,
    this.sourceAuthorHandle,
    int? notionalCents,
  }) : notionalCents = (notionalCents ?? centsOf(units * price)).clamp(
         0,
         maxNotionalCents + 1,
       );

  final String actionId;

  /// The call this order was opened from, and its author: a copy when
  /// the author is not the active persona.
  final String? sourceCallId;
  final String? sourceAuthorHandle;
  final String symbol;
  final String name;
  final TradeSide side;

  /// Size in the market's units, and the reference price (the live price
  /// for a market order, the limit or trigger otherwise).
  final Decimal units;
  final Decimal price;
  final int leverage;
  final OrderKind kind;
  final String icon;
  final Decimal? takeProfit;
  final Decimal? stopLoss;
  final bool reduceOnly;

  /// The open position, by id, this order adds to: on a fill its size
  /// grows and its entry averages, rather than a second position opening
  /// beside it. Same market, side and leverage; a limit rests until then.
  final String? addTo;

  /// Places a size is shown to: finer for dearer markets.
  int get unitDecimals => price >= d('1000')
      ? 4
      : price >= d('10')
      ? 2
      : price >= Decimal.one
      ? 1
      : 0;

  int get feeBps =>
      kind == OrderKind.limit ? TradeMock.makerFeeBps : TradeMock.takerFeeBps;
  final int notionalCents;

  /// The notional over the leverage, rounded once, half away from zero.
  late final int marginCents =
      divide(
        Decimal.fromInt(notionalCents),
        Decimal.fromInt(leverage),
        scale: 0,
      )?.toBigInt().toInt() ??
      0;
  late final int feeCents = notionalCents * feeBps ~/ 10000;

  /// The largest notional the store takes, about $9 billion: times any fee
  /// rate the cent math stays under 2^53, exact as an `int` on every
  /// platform, so no cost wraps.
  static const maxNotionalCents = 900719925474;

  // A notional past [maxNotionalCents] is held just past it, so a ticket
  // still renders; [Scenario.problem] refuses it.

  /// Paper funds required: what a fill takes from cash.
  int get totalCents => marginCents + feeCents;
}

/// A filled paper order (unit 06 lists these apart from call receipts).
/// Simulated — no real order.
class OrderReceipt {
  const OrderReceipt({
    required this.id,
    required this.symbol,
    required this.name,
    required this.side,
    required this.leverage,
    required this.units,
    required this.price,
    required this.notionalCents,
    required this.marginCents,
    required this.feeCents,
    required this.at,
    this.copyFeeCents = 0,
    this.sourceCallId,
    this.sourceAuthorHandle,
  });

  /// The copy fee paid (0 unless a copy), and the call it copied.
  final int copyFeeCents;
  final String? sourceCallId;
  final String? sourceAuthorHandle;

  /// The order's action id.
  final String id;
  final String symbol;
  final String name;
  final TradeSide side;
  final int leverage;
  final Decimal units;
  final Decimal price;
  final int notionalCents;
  final int marginCents;
  final int feeCents;
  final DateTime at;

  /// What the fill took from cash.
  int get totalCents => marginCents + feeCents + copyFeeCents;
}

/// What [Scenario.placeOrder] did.
sealed class OrderResult {
  const OrderResult();
}

final class OrderFilled extends OrderResult {
  const OrderFilled(this.receipt);
  final OrderReceipt receipt;
}

final class OrderResting extends OrderResult {
  const OrderResting(this.order);
  final OpenOrder order;
}

/// A reduce-only market order: [position] as it was, shrunk by
/// [reducedCents], or [closed] when that was all of it.
final class OrderReduced extends OrderResult {
  const OrderReduced({
    required this.position,
    required this.reducedCents,
    required this.closed,
  });
  final PortfolioPosition position;
  final int reducedCents;
  final bool closed;
}

final class OrderFailed extends OrderResult {
  const OrderFailed(this.reason);
  final String reason;
}
