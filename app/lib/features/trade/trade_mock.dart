import 'dart:math' as math;

import 'package:decimal/decimal.dart';
import 'package:flutter/painting.dart';

import '../../charting/charting.dart';
import '../../core/numeric/decimal_ops.dart';

import '../../design_system/design_system.dart';
import '../calls/calls_store.dart';
import '../live/live_feed.dart';
import 'book_view.dart';

/// Header quote for an asset's trade page.
class AssetQuote {
  const AssetQuote({
    required this.ticker,
    required this.name,
    required this.leverage,
    required this.price,
    required this.changeUsd,
    required this.changePct,
  });

  final String ticker;
  final String name;
  final String leverage;
  final String price;
  final String changeUsd;
  final double changePct;

  bool get up => changePct >= 0;
  Color get color => up ? VistaColors.long : VistaColors.short;
  String get pctLabel => signedPct(changePct, dp: 2);
}

/// A caller's post on an asset (Callers panel): why they traded, and their
/// order. Levels are ratios of the market's price, so every asset's page
/// shows levels in its own prices.
class CallerPost {
  const CallerPost({
    required this.handle,
    required this.age,
    required this.side,
    required this.leverage,
    required this.entryRatio,
    required this.size,
    required this.takeProfit,
    required this.stopLoss,
    required this.message,
    this.following = true,
    this.exitRatio,
    this.exitAge,
  });

  final String handle;
  final String age;
  final TradeSide side;
  final int leverage;

  /// Entry as a share of the market's session price. Every figure here is
  /// an exact Decimal (#4).
  final Decimal entryRatio;

  /// Position size in dollars.
  final Decimal size;

  /// Exits as shares of the entry.
  final Decimal takeProfit;
  final Decimal stopLoss;
  final String message;

  /// Where they closed, as a share of the entry; null while still open.
  /// Call cards show the exit and its P/L only once there is one.
  final Decimal? exitRatio;
  bool get exited => exitRatio != null;

  /// How long ago they closed ("20m"), in [age]'s form; null while open or
  /// when it isn't known. Places the exit on the market's history; a close
  /// without one shows its price but isn't pinned on a chart.
  final String? exitAge;

  /// Whether the viewer followed the caller when the post was seeded; the
  /// Callers panel filters on the live follow set, not this.
  final bool following;

  /// P/L in % at [price] (live), or at the exit once closed: exact, then
  /// rounded once to the one place it is shown at.
  Decimal pnlPct(Decimal entry, Decimal price) {
    final at = exitRatio == null ? price : entry * exitRatio!;
    final pct =
        divide(
          (at - entry) * Decimal.fromInt(leverage * 100),
          entry,
          scale: 1,
        ) ??
        Decimal.zero;
    return side == TradeSide.long ? pct : -pct;
  }
}

/// Mock content from Figma 206:110 and 214:110 / 214:428 / 214:746
/// ("Trade — BTC"). The chart and panels are the BTC sample for every
/// asset; the header uses each asset's own quote. Simulated.
/// One asset's open interest, funding, long share and volume, for its
/// Market panel.
class AssetMarketStats {
  const AssetMarketStats({
    required this.oiUsd,
    required this.fundingPct,
    required this.longShare,
    required this.volumeUsd,
    required this.paidPeriods,
    required this.oiHistory,
  });

  final double oiUsd;

  /// Per 8h; positive when longs pay shorts.
  final double fundingPct;

  /// Longs' share of open interest, 0 to 1.
  final double longShare;
  final double volumeUsd;

  /// Of the last [TradeMock.fundingPeriods], how many the side paying now
  /// also paid.
  final int paidPeriods;

  /// Open interest at twelve points over the last 24h, oldest first: the
  /// Open interest widget's bars. The last is now ([oiUsd]).
  final List<double> oiHistory;

  /// Open interest's change over the 24h [oiHistory] covers, in percent
  /// (Figma's "+6.1%  24h").
  double get oiChangePct =>
      (oiHistory.last - oiHistory.first) / oiHistory.first * 100;

  bool get longsPay => fundingPct >= 0;
}

abstract final class TradeMock {
  /// Trading fees in basis points: taker 0.05%, maker 0.02%.
  static const takerFeeBps = 5;
  static const makerFeeBps = 2;

  /// The scripted failure: AVAX's price context starts expired, so a market
  /// order on it fails with "Price expired" until Retry refreshes it.
  static const stalePrices = {'AVAX'};

  static const quotes = {
    'BTC': AssetQuote(
      ticker: 'BTC',
      name: 'Bitcoin',
      leverage: '20x',
      price: r'$67,412.00',
      changeUsd: r'+$798',
      changePct: 1.2,
    ),
    'ETH': AssetQuote(
      ticker: 'ETH',
      name: 'Ethereum',
      leverage: '50x',
      price: r'$2,968.40',
      changeUsd: r'−$12',
      changePct: -0.4,
    ),
    'SOL': AssetQuote(
      ticker: 'SOL',
      name: 'Solana',
      leverage: '20x',
      price: r'$214.90',
      changeUsd: r'+$7.87',
      changePct: 3.8,
    ),
    'ARB': AssetQuote(
      ticker: 'ARB',
      name: 'Arbitrum',
      leverage: '10x',
      price: r'$1.04',
      changeUsd: r'+$0.01',
      changePct: 0.9,
    ),
    'AVAX': AssetQuote(
      ticker: 'AVAX',
      name: 'Avalanche',
      leverage: '10x',
      price: r'$38.20',
      changeUsd: r'−$0.42',
      changePct: -1.1,
    ),
  };

  /// Every timeframe a chart offers, shortest first. The bar shows
  /// [barIntervals] and the viewer's recent picks; the ⌄ panel shows the
  /// rest in [intervalGroups] (Figma TIMEFRAME, Mix 2).
  ///
  /// Hours in capitals, as Account's 1H / 4H and the D, W and M here print
  /// them; minutes keep a small m, since 1M is a month.
  static const intervals = [
    '1m', '3m', '5m', '15m', '30m', //
    '1H', '2H', '4H', '8H', '12H', //
    '1D', '3D', '1W', '1M',
  ];
  static const defaultInterval = 3; // 15m

  /// Candle length for each entry in [intervals].
  static const periods = [
    Duration(minutes: 1),
    Duration(minutes: 3),
    Duration(minutes: 5),
    Duration(minutes: 15),
    Duration(minutes: 30),
    Duration(hours: 1),
    Duration(hours: 2),
    Duration(hours: 4),
    Duration(hours: 8),
    Duration(hours: 12),
    Duration(days: 1),
    Duration(days: 3),
    Duration(days: 7),
    Duration(days: 30),
  ];

  /// Always in the bar: 1m 5m 15m 1H 4H 1D.
  static const barIntervals = [0, 2, 3, 5, 7, 10];

  /// The ⌄ panel's groups, as indices into [intervals].
  static const intervalGroups = [
    ('Minutes', [0, 1, 2, 3, 4]),
    ('Hours', [5, 6, 7, 8, 9]),
    ('Days', [10, 11, 12, 13]),
  ];

  /// Open time of the newest sample candle: the demo's now.
  static final chartEnd = DateTime(2026, 9, 26, 14, 45);

  /// [ticker]'s one demo price path, ending on [last] at [chartEnd] and
  /// passing through every entry in [anchors] (its callers' entries), so
  /// each chart interval draws the same history and a caller's pin sits on
  /// it.
  static PricePath pathOf(
    String ticker, {
    required double last,
    List<(DateTime, double)> anchors = const [],
  }) => PricePath(key: ticker, last: last, now: chartEnd, anchors: anchors);

  // Market panel.

  /// Each asset's Market panel figures. Open interest and funding are the
  /// ones Explore shows for it (`MarketsMock.assets`), so the two screens
  /// agree; the long share leans the way funding does (the crowded side
  /// pays). Simulated.
  static const markets = {
    'BTC': AssetMarketStats(
      oiUsd: 412e6,
      fundingPct: 0.009,
      longShare: 0.58,
      volumeUsd: 1.2e9,
      paidPeriods: 8,
      oiHistory: [
        380e6,
        376e6,
        384e6,
        388e6,
        386e6,
        392e6,
        398e6,
        396e6,
        402e6,
        405e6,
        409e6,
        412e6,
      ],
    ),
    'ETH': AssetMarketStats(
      oiUsd: 290e6,
      fundingPct: -0.004,
      longShare: 0.46,
      volumeUsd: 610e6,
      paidPeriods: 6,
      oiHistory: [
        273.3e6,
        271e6,
        275e6,
        277e6,
        275e6,
        279e6,
        283e6,
        281e6,
        284e6,
        286e6,
        288e6,
        290e6,
      ],
    ),
    'SOL': AssetMarketStats(
      oiUsd: 180e6,
      fundingPct: 0.012,
      longShare: 0.63,
      volumeUsd: 340e6,
      paidPeriods: 9,
      oiHistory: [
        190e6,
        192e6,
        189e6,
        191e6,
        188e6,
        186e6,
        187e6,
        184e6,
        183e6,
        182e6,
        181e6,
        180e6,
      ],
    ),
    'ARB': AssetMarketStats(
      oiUsd: 41e6,
      fundingPct: 0.007,
      longShare: 0.54,
      volumeUsd: 46e6,
      paidPeriods: 7,
      oiHistory: [
        39.6e6,
        39.9e6,
        40.1e6,
        39.8e6,
        40.2e6,
        40.4e6,
        40.3e6,
        40.6e6,
        40.7e6,
        40.8e6,
        40.9e6,
        41e6,
      ],
    ),
    'AVAX': AssetMarketStats(
      oiUsd: 30e6,
      fundingPct: -0.002,
      longShare: 0.45,
      volumeUsd: 38e6,
      paidPeriods: 5,
      oiHistory: [
        30.9e6,
        30.8e6,
        30.7e6,
        30.8e6,
        30.6e6,
        30.5e6,
        30.4e6,
        30.4e6,
        30.3e6,
        30.2e6,
        30.1e6,
        30e6,
      ],
    ),
  };

  /// Funding periods in the panel's "last 3 days" (three a day).
  static const fundingPeriods = 9;

  /// One schedule for every asset: funding settles on the same 8h clock.
  static const fundingNext = 'Next in 3h 12m';

  /// [ticker]'s 24h low and high: its last 24 hourly candles (the 1h
  /// chart's history, ending on [last]), widened to take in the price a day
  /// ago that [changePct] implies, so the range always covers the move the
  /// header states. One per asset, never another asset's figures.
  static (double, double) range24h(
    String ticker, {
    required double last,
    required double changePct,
  }) {
    const hour = Duration(hours: 1);
    // The 1h chart's own history, so the range matches what it draws.
    final candles = pathOf(
      ticker,
      last: last,
      anchors: CallsStore.entriesOn(ticker),
    ).candles(period: hour, end: alignToPeriod(chartEnd, hour), count: 24);
    final dayAgo = last / (1 + changePct / 100);
    var low = math.min(dayAgo, last);
    var high = math.max(dayAgo, last);
    for (final c in candles) {
      low = math.min(low, c.low);
      high = math.max(high, c.high);
    }
    return (low, high);
  }

  // Book panel. The design's BTC book (at $67,412, ticks of 0.5) as a
  // template: each level's distance from the best bid in ticks and its size
  // in BTC. The depth bars follow from the sizes.
  static const _bidTicks = [0, -1, -4, -7, -12, -14, -17, -20, -23, -26];
  static const _askTicks = [1, 2, 5, 8, 13, 14, 19, 22, 25, 28];
  static const _bidSizes = [
    '0.88',
    '2.10',
    '0.53',
    '3.40',
    '1.27',
    '0.74',
    '2.66',
    '1.05',
    '3.12',
    '0.90',
  ];
  static const _askSizes = [
    '1.12',
    '0.41',
    '2.95',
    '0.62',
    '1.84',
    '0.95',
    '1.60',
    '2.04',
    '0.77',
    '3.25',
  ];
  static final _designPrice = d('67412');

  /// The book around [price]: the template's shape with a tick that suits
  /// the price (0.5 at BTC's, 0.02 at ETH's; at least a cent above $10 and a
  /// hundredth of a cent below) and sizes holding the same dollar depth,
  /// grouped to [group] ticks (one of [bookGroupings]). Rows are (price,
  /// size, depth fraction); the depth is the cumulative size against the
  /// deeper side's whole template, as the live book's is. Every price is
  /// exact (#4); only the depth bar is a double. Mock.
  static BookView book(Decimal price, {int group = 1}) {
    // About half a design tick at this price, to the nearest 1, 2, 5 or 10
    // of its power of ten.
    final raw = divide(price * d('0.5'), _designPrice, scale: 12)!;
    final unit = Decimal.one.shift(_magnitude(raw));
    var tick = [1, 2, 5, 10]
        .map((m) => unit * Decimal.fromInt(m))
        .firstWhere((t) => t >= raw * d('0.7'));
    final floor = d(price >= d('10') ? '0.01' : '0.0001');
    if (tick < floor) tick = floor;
    final decimals = tick.scale;
    final shown = math.max(decimals, price >= d('1000') ? 1 : 2);
    final bestBid = Decimal.fromBigInt((price / tick).floor()) * tick;
    Decimal size(String btc) =>
        divide(d(btc) * _designPrice, price, scale: 2) ?? Decimal.zero;
    String sizeText(Decimal v) {
      final places = v >= d('100')
          ? 0
          : v >= d('10')
          ? 1
          : 2;
      return groupDigits(toPixels(v, scale: places), places);
    }

    List<(Decimal, Decimal)> levels(List<int> ticks, List<String> sizes) => [
      for (var k = 0; k < ticks.length; k++)
        (bestBid + Decimal.fromInt(ticks[k]) * tick, size(sizes[k])),
    ];
    final bidLevels = levels(_bidTicks, _bidSizes);
    final askLevels = levels(_askTicks, _askSizes);
    Decimal total(List<(Decimal, Decimal)> ls) =>
        ls.fold(Decimal.zero, (sum, l) => sum + l.$2);
    final deeper = math.max(
      toPixels(total(bidLevels)),
      toPixels(total(askLevels)),
    );
    final step = tick * Decimal.fromInt(group);
    List<(String, String, double)> side(
      List<(Decimal, Decimal)> levels, {
      required bool bid,
    }) {
      var running = Decimal.zero;
      return [
        for (final (at, sz) in groupLevels(levels, step, bid: bid))
          () {
            running += sz;
            return (
              groupDigits(toPixels(at), shown),
              sizeText(sz),
              deeper == 0 ? 0.0 : toPixels(running) / deeper,
            );
          }(),
      ];
    }

    final bestAsk = askLevels.first.$1;
    final spread = bestAsk - bestBid;
    final mid = bestBid + (spread / Decimal.fromInt(2)).toDecimal();
    final pct = divide(spread * Decimal.fromInt(100), mid, scale: 3);
    String stepText(Decimal s) => groupDigits(toPixels(s), decimals);
    return (
      bids: side(bidLevels, bid: true),
      asks: side(askLevels, bid: false),
      spread: 'Spread ${groupDigits(toPixels(spread), decimals)}',
      summary: BookSummary(
        tick: stepText(step),
        mid: formatUsdDecimal(mid, decimals: math.max(shown, mid.scale)),
        spreadAbs: groupDigits(toPixels(spread), decimals),
        spreadPct: (pct ?? Decimal.zero).toStringAsFixed(3),
        groupings: [
          for (final m in bookGroupings) stepText(tick * Decimal.fromInt(m)),
        ],
      ),
    );
  }

  /// [v]'s power of ten, exactly: 0 for 5, -1 for 0.25.
  static int _magnitude(Decimal v) {
    var e = 0;
    for (var x = v; x >= d('10'); x = x.shift(-1)) {
      e++;
    }
    for (var x = v; x > Decimal.zero && x < Decimal.one; x = x.shift(1)) {
      e--;
    }
    return e;
  }
}
