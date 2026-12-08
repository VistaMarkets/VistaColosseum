import 'package:decimal/decimal.dart';
import 'package:flutter/painting.dart';

import '../../design_system/design_system.dart';
import '../calls/take.dart';
import '../calls/calls_store.dart';
import '../live/market_prices.dart';
import '../markets/markets_mock.dart';
import '../markets/trader_standing.dart';
import '../people/follow_mock.dart';
import '../portfolio/portfolio_mock.dart';
import '../portfolio/trade_history.dart';
import 'profile_mock.dart';

/// One trader's profile figures: record, followers, bio, market, what they
/// hold and their call receipts. maya.eth (you) keeps the designed profile
/// (Figma 303:102); everyone else's comes from their own calls and market.
/// Mock.
class TraderProfile {
  const TraderProfile({
    required this.handle,
    required this.recordSince,
    required this.settled,
    required this.right,
    required this.open,
    required this.followers,
    required this.followerCount,
    required this.bio,
    required this.holdings,
    required this.cashShare,
    required this.receipts,
    this.closed = const [],
  });

  final String handle;
  final String recordSince;
  final int settled;
  final int right;
  final int open;
  final String followers;

  /// [followers] as a number, for ranking.
  final int followerCount;
  final String bio;
  final List<Holding> holdings;
  final String cashShare;
  final List<ProfileReceipt> receipts;

  /// Their settled plays, newest first; yours come from your closed
  /// trades.
  final List<ProfilePlay> closed;

  /// Every finished play, newest first, each with its P/L.
  List<ProfilePlay> get plays => handle == PortfolioMock.handle
      ? [
          for (final t in TradeHistory.closed.value)
            ProfilePlay(
              ticker: t.symbol,
              side: t.side,
              leverage: t.leverage,
              pnl: t.pnlPercent,
              amount: t.pnl,
              entry: MarketPrices.formatDecimal(t.entry, compact: true),
              exit: MarketPrices.formatDecimal(t.exit, compact: true),
              when: t.closed == 'now' ? 'closed now' : 'closed ${t.closed} ago',
            ),
        ]
      : closed;

  int get wrong => settled - right;

  /// Share of settled calls that came true, in percent.
  int get mostRight => settled == 0 ? 0 : (right * 100 / settled).round();

  // Steady made-up figures for the profile's stats and Overview. Mock.
  int get following => (12 + _seed(handle, 20) * 180).round();
  double get return30 => -12 + _seed(handle, 21) * 60;
  double get profitFactor => 0.8 + _seed(handle, 22) * 1.8;

  /// Their current run, counted back from the newest play on Record: wins
  /// as a positive count, losses as a negative one; 0 with no plays.
  int get streak {
    final p = plays;
    if (p.isEmpty) return 0;
    final up = p.first.inProfit;
    final n = p.takeWhile((x) => x.inProfit == up).length;
    return up ? n : -n;
  }

  /// Their market (symbol, cap); null without one.
  ({String symbol, String cap, double capM})? get market =>
      TraderStanding.of(handle);

  /// The market's 7d change, e.g. "+4.27%"; null without a market.
  double? get change =>
      MarketsMock.traders.where((m) => m.id == handle).firstOrNull?.changePct;

  /// The cash share alone, e.g. "9%", from [cashShare]'s "Cash   9%".
  String get cashPct => cashShare.replaceFirst('Cash', '').trim();

  List<(String, Color)> get summary => [
    ('$settled settled', VistaColors.textPrimary),
    ('$right right', VistaColors.long),
    ('$wrong wrong', VistaColors.short),
    ('$open open', VistaColors.textMuted),
  ];

  static const _bios = {
    'kaito.eth':
        'ETH maxi with a stop loss. Breakouts only, no averaging down.',
    '0xreal': 'Fades crowded trades. Funding tells you who is trapped.',
    'nara': 'Swing trades on the majors. I post calls, then hold them.',
    'kilo.sol':
        'SOL ecosystem and unlock calendars. Short the hype, long the dip.',
    'lunaq': 'Scalps and quick ones. Tight stops, no overnight risk.',
    'deltaone': 'Delta-neutral most days. When I lean, I lean hard.',
    'kestrel': 'Higher timeframes, fewer trades, bigger conviction.',
    'renatafx': 'Ex-FX desk. Flows first, charts second.',
    'voskov':
        'Contrarian on purpose. If everyone agrees, I check the other side.',
    'vega': 'Range trader. I sell the third tap.',
    'pip.eth': 'Two-week-old market, two-year-old process.',
    'orca.sol': 'SOL beta. Patient entries, quick exits.',
    // The People tab's traders.
    'Orion':
        'Finding asymmetry across global markets. High conviction, low noise.',
    'Kairo': 'Rides strength on the majors. Cuts losers fast.',
    'Zenith': 'Reads funding and basis before price.',
    'Nova': 'Fades the crowd when it gets loud.',
    'Atlas': 'Weekly swings, sized to sleep at night.',
    'Lyra': 'Breakouts on SOL. In early, out on the first stall.',
    'Mako': 'Scalps the open, flat by lunch.',
    'Vexa': 'Short-biased. Sells rips into resistance.',
  };

  /// A steady 0–1 per handle, so made-up figures don't jump around.
  static double _seed(String handle, int salt) {
    var h = salt;
    for (final c in handle.codeUnits) {
      h = (h * 31 + c) & 0x7fffffff;
    }
    h = ((h ^ (h >> 13)) * 0x5bd1e995) & 0x7fffffff;
    return (h % 1000) / 1000;
  }

  static TraderProfile of(String handle) {
    if (handle == PortfolioMock.handle) return _yours;
    final pct =
        int.tryParse((CallsStore.recordOf(handle) ?? '').split('%').first) ??
        60;
    final market = MarketsMock.traders.where((m) => m.id == handle).firstOrNull;
    final card = MarketsMock.traderCards[handle];
    // Settled calls: their market's call count, or a steady made-up one.
    final settled =
        int.tryParse(market?.subline.split(' ').first ?? '') ??
        (20 + _seed(handle, 1) * 90).round();
    final mine = [
      for (final t in CallsStore.all.value)
        if (t.handle == handle) t,
    ];
    final calls = [
      for (final t in mine)
        if (t.backed) t,
    ];
    final months = card != null
        ? (card.days / 30).ceil().clamp(1, 36)
        : (3 + _seed(handle, 2) * 20).round();
    final followers = card != null
        ? card.holders * 4 + (_seed(handle, 3) * 200).round()
        : (80 + _seed(handle, 3) * 2400).round();
    final cash = (5 + _seed(handle, 4) * 30).round();
    return TraderProfile(
      handle: handle,
      recordSince: card != null && card.days < 30
          ? 'Record since ${card.days}d ago'
          : 'Record since $months mo',
      settled: settled,
      right: (settled * pct / 100).round(),
      open: mine.length,
      followers: followers >= 1000
          ? '${(followers / 1000).toStringAsFixed(1)}k'
          : '$followers',
      followerCount: followers,
      bio: _bios[handle] ?? 'Calls with a position behind every one.',
      holdings: _holdings(calls, cash),
      cashShare: 'Cash   $cash%',
      receipts: [for (final t in mine) _receipt(t), ..._settled(handle, pct)],
      closed: _closedPlays(handle, pct),
    );
  }

  static Decimal _entry(Take t) =>
      MarketPrices.shown(MarketPrices.base(t.ticker)) * t.call!.entryRatio;

  /// Their backed calls as holdings, each with its share of the portfolio:
  /// its size over all their positions' sizes, scaled to the part not in
  /// [cash] percent.
  static List<Holding> _holdings(List<Take> calls, int cash) {
    final total = calls.fold(Decimal.zero, (s, t) => s + t.call!.size);
    return [
      for (final t in calls)
        _holding(
          t,
          share: total == Decimal.zero
              ? null
              : '${(t.call!.size * Decimal.fromInt(100 - cash) / total).toDecimal(scaleOnInfinitePrecision: 2).round().toBigInt()}%',
        ),
    ];
  }

  static Holding _holding(Take t, {String? share}) {
    final c = t.call!;
    final entry = _entry(t);
    final now = MarketPrices.shown(MarketPrices.base(t.ticker));
    final pnl = c.pnlPct(entry, now);
    return Holding(
      ticker: t.ticker,
      side: c.side,
      leverage: c.leverage,
      entry: MarketPrices.formatDecimal(entry, compact: true),
      current: MarketPrices.formatDecimal(now, compact: true),
      pnl: signedPctOf(pnl),
      share: share,
    );
  }

  /// Their last few settled calls, right or wrong in line with their
  /// record, with the leverage behind each. Mock.
  static List<
    ({
      String date,
      String title,
      String ticker,
      int leverage,
      double entry,
      double settle,
      bool long,
      bool right,
    })
  >
  _picks(String handle, int pct) {
    const picks = [
      (
        'Sep 30',
        r'BTC holds $64,000 to Sep 30',
        'BTC',
        3,
        64000.0,
        64820.0,
        true,
      ),
      (
        'Sep 26',
        r'ETH reclaims $2,900 by Sep 26',
        'ETH',
        5,
        2900.0,
        2936.0,
        true,
      ),
      ('Sep 22', r'SOL loses $190 by Sep 22', 'SOL', 4, 190.0, 183.6, false),
      ('Sep 18', r'ARB holds $1.00 to Sep 18', 'ARB', 10, 1.0, 1.04, true),
    ];
    // Three of them, newest first.
    final start = (_seed(handle, 5) * 4).floor();
    final chosen = [for (var i = 0; i < 3; i++) (start + i) % picks.length]
      ..sort();
    return [
      for (final (i, k) in chosen.indexed)
        () {
          final (date, title, ticker, leverage, entry, settle, long) = picks[k];
          final right = _seed(handle, 10 + i) * 100 < pct;
          // A wrong call settled as far the other way.
          return (
            date: date,
            title: title,
            ticker: ticker,
            leverage: leverage,
            entry: entry,
            settle: right ? settle : 2 * entry - settle,
            long: long,
            right: right,
          );
        }(),
    ];
  }

  static ProfileReceipt _settledReceipt(
    ({
      String date,
      String title,
      String ticker,
      int leverage,
      double entry,
      double settle,
      bool long,
      bool right,
    })
    p,
  ) => ProfileReceipt(
    rail: p.right ? VistaAssets.railRecordRight : VistaAssets.railRecordWrong,
    title: p.title,
    side: p.long ? TradeSide.long : TradeSide.short,
    entry: MarketPrices.format(p.entry, compact: true),
    close: 'Settled ${MarketPrices.format(p.settle, compact: true)}',
    lead: p.right ? 'Right' : 'Wrong',
    leadColor: p.right ? VistaColors.long : VistaColors.short,
    detail: 'settled ${p.date}',
  );

  static List<ProfileReceipt> _settled(String handle, int pct) => [
    for (final p in _picks(handle, pct)) _settledReceipt(p),
  ];

  /// The same settled calls as plays, with the P/L the move made at their
  /// leverage.
  static List<ProfilePlay> _closedPlays(String handle, int pct) => [
    for (final p in _picks(handle, pct))
      () {
        final move = (p.settle - p.entry) / p.entry * 100 * p.leverage;
        final pnl = p.long ? move : -move;
        return ProfilePlay(
          ticker: p.ticker,
          side: p.long ? TradeSide.long : TradeSide.short,
          leverage: p.leverage,
          pnl: signedPct(pnl),
          entry: MarketPrices.format(p.entry, compact: true),
          exit: MarketPrices.format(p.settle, compact: true),
          when: 'settled ${p.date}',
          settled: true,
        );
      }(),
  ];

  /// An open call as a receipt.
  static ProfileReceipt _receipt(Take t) {
    final c = t.call;
    if (c == null) {
      return ProfileReceipt(
        rail: VistaAssets.railCallOpen,
        title: '${t.side.label} ${t.ticker}',
        side: t.side,
        entry: MarketPrices.formatDecimal(
          MarketPrices.base(t.ticker),
          compact: true,
        ),
        close:
            'Now ${MarketPrices.formatDecimal(MarketPrices.base(t.ticker), compact: true)}',
        lead: 'Open',
        leadColor: VistaColors.textMuted,
        detail: 'Called ${t.age} ago',
      );
    }
    final entry = _entry(t);
    final now = MarketPrices.shown(MarketPrices.base(t.ticker));
    final pnl = c.pnlPct(entry, now);
    return ProfileReceipt(
      rail: VistaAssets.railCallOpen,
      title: '${c.side.label} ${t.ticker} ${c.leverage}x',
      side: c.side,
      entry: MarketPrices.formatDecimal(entry, compact: true),
      close: 'Now ${MarketPrices.formatDecimal(now, compact: true)}',
      lead: '${signedPctOf(pnl)} so far',
      leadColor: pnl >= Decimal.zero ? VistaColors.long : VistaColors.short,
      detail: 'Called ${t.age} ago   still open',
    );
  }

  static final _yours = TraderProfile(
    handle: PortfolioMock.handle,
    recordSince: ProfileMock.recordSince,
    settled: int.parse(ProfileMock.settled),
    right: int.parse(ProfileMock.right),
    open: 3,
    followers: FollowMock.followerCount,
    followerCount: int.parse(FollowMock.followerCount.replaceAll(',', '')),
    bio: ProfileMock.bio,
    holdings: ProfileMock.holdings,
    cashShare: ProfileMock.cashShare,
    receipts: ProfileMock.receipts,
  );
}
