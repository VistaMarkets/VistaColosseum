import 'dart:math' as math;

import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../api/repositories.dart';
import '../../charting/charting.dart';
import '../../core/numeric/decimal_ops.dart';
import '../../design_system/design_system.dart';
import '../assets/live_assets.dart';
import '../calls/calls_session.dart';
import '../calls/calls_store.dart';
import '../calls/take.dart';
import '../calls/take_post.dart';
import '../live/market_prices.dart';
import '../live/prices_repository.dart';
import '../moderation/moderation.dart';
import '../people/follow_state.dart';
import '../people/trader_avatar.dart';
import '../trade/caller_play_screen.dart';
import '../profile/profile_screen.dart';
import '../trade/caller_thread.dart' show CallerFace, ThreadPost, callerPins;
import '../trade/trade_mock.dart';
import '../watchlist/watchlist_state.dart';
import 'explore_boxes.dart';
import 'explore_markets.dart';
import 'live_explore.dart';
import 'market_chart_card.dart';
import 'markets_mock.dart';
import 'trader_sections.dart';

const _gutter = EdgeInsets.symmetric(horizontal: 16);
const _line = VistaColors.leader;

TextStyle _bold(double size) =>
    VistaType.titleDense.copyWith(fontSize: size, height: 1.15);
TextStyle _muted(double size) => VistaType.bodyCalm.copyWith(
  fontSize: size,
  height: 1.2,
  color: VistaColors.textSecondary,
);

List<Widget> exploreForYou({
  required List<MarketItem> assets,
  required ValueChanged<MarketItem> onAsset,
  required VoidCallback onTraders,
}) {
  final highlights = _traderHighlights(includeLargest: true);
  final trends = _trending(assets);
  return [
    ExploreTickerPills(assets: assets, onAsset: onAsset),
    _MostCalled(assets: assets, onAsset: onAsset),
    const _Rule(),
    const _Heading('Trending assets', trailing: 'Past 24h'),
    for (final (i, (asset, detail)) in trends.indexed)
      ExploreAssetRow(
        market: asset,
        detail: detail,
        trending: true,
        divided: i < trends.length - 1,
        onTap: () => onAsset(asset),
      ),
    if (trends.isEmpty) const _EmptyLine('No markets listed'),
    const _Rule(),
    _Heading('Active trader markets', trailing: 'View all', onTap: onTraders),
    SingleChildScrollView(
      padding: _gutter,
      scrollDirection: Axis.horizontal,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (i, (market, reason)) in highlights.indexed) ...[
            if (i > 0) const SizedBox(width: 12),
            _TraderCard(market: market, reason: reason),
          ],
        ],
      ),
    ),
    const SizedBox(height: 16),
    const _Rule(),
  ];
}

List<Widget> exploreAssets(
  List<MarketItem> assets, {
  required ValueChanged<MarketItem> onOpen,
}) {
  // This contract supplies prices and 24h changes. It has no open interest.
  final openInterest = Repositories.assetsLive
      ? const <MarketItem>[]
      : rankedAssets('Open interest').take(3).toList();
  return [
    const _Heading(
      'Market movers',
      subtitle: 'Ranked by size of 24h price change',
    ),
    for (final (i, market) in assets.indexed)
      ExploreAssetRow(
        market: market,
        detail: [
          '${i + 1}',
          if (_demoAssetKinds[market.id] case final kind?
              when !Repositories.assetsLive)
            kind,
        ].join(' · '),
        divided: i < assets.length - 1,
        onTap: () => onOpen(market),
      ),
    if (assets.isEmpty) const _EmptyLine('No markets listed'),
    // Your favorites and where traders lean, two cards on one row as on
    // People (owner, 2026-12-02).
    if (assets.isNotEmpty) ExploreAssetBoxes(assets: assets),
    if (openInterest.isNotEmpty) ...[
      const SizedBox(height: 10),
      const _Rule(),
      const _Heading('Open interest', subtitle: 'Value of open contracts'),
      for (final (i, market) in openInterest.indexed)
        _Row(
          height: 46,
          title: market.fullName,
          value: market.subline.replaceFirst('OI ', ''),
          divided: i < openInterest.length - 1,
          onTap: () => onOpen(market),
        ),
    ],
  ];
}

List<Widget> exploreTraderMarkets() {
  final highlights = _traderHighlights(under24h: true);
  final ranked = rankedTraders('Market cap').take(5).toList();
  return [
    const _Heading(
      'Active trader markets',
      subtitle: 'Standouts in the past 24h',
    ),
    for (final (i, (market, reason)) in highlights.indexed)
      _TraderRow(market, reason, divided: i < highlights.length - 1),
    if (highlights.isEmpty) const _EmptyLine('No trader markets'),
    // Your favorites and best record, two cards on one row as on Assets
    // and People (owner, 2026-12-02).
    if (highlights.isNotEmpty) const ExploreTraderBoxes(),
    const SizedBox(height: 10),
    const _Rule(),
    const _Heading('By market cap'),
    for (final market in ranked) _TraderRow(market, '${market.third} cap'),
  ];
}

const _demoAssetKinds = {
  'SOL': 'Layer 1',
  'ARB': 'Layer 2',
  'AVAX': 'Layer 1',
  'BTC': 'Layer 1',
  'ETH': 'Layer 1',
};

List<(MarketItem, String?)> _trending(List<MarketItem> assets) {
  if (Repositories.assetsLive) {
    return [for (final market in assets.take(3)) (market, null)];
  }
  final bestGainer = assets
      .where((market) => market.changePct > 0)
      .reduceOrNull((a, b) => a.changePct >= b.changePct ? a : b);
  final largest = rankedAssets('Open interest')
      .where((market) => market.id != bestGainer?.id)
      .firstOrNull;
  final watched = assets
      .where(
        (market) =>
            market.id != bestGainer?.id &&
            market.id != largest?.id &&
            WatchlistState.assets.value.contains(market.id),
      )
      .firstOrNull;
  return [
    if (bestGainer != null) (bestGainer, 'Top 24h gainer'),
    if (largest != null)
      (largest, '${largest.subline.replaceFirst('OI ', '')} open interest'),
    if (watched != null) (watched, 'On your watchlist'),
  ];
}

/// [under24h]: the rows sit under "Standouts in the past 24h", so the
/// volume line drops its own "in 24h" and fits beside the row's chart.
List<(MarketItem, String)> _traderHighlights({
  bool includeLargest = false,
  bool under24h = false,
}) {
  final markets = exploreTraders();
  final volumes = [
    for (final market in markets)
      if (MarketsMock.traderVolumeM(market) case final volume?)
        (market, volume),
  ]..sort((a, b) => b.$2.compareTo(a.$2));
  final mostTraded = volumes.firstOrNull;
  final gainer = markets
      .where((market) => market.changePct > 0)
      .reduceOrNull((a, b) => a.changePct >= b.changePct ? a : b);
  final biggest = includeLargest
      ? rankedTraders('Market cap').firstOrNull
      : null;
  return [
    if (mostTraded case (final market, final volume))
      (
        market,
        '\$${volume.toStringAsFixed(1)}M traded${under24h ? '' : ' in 24h'}',
      ),
    if (gainer != null && gainer.id != mostTraded?.$1.id)
      (gainer, 'Largest 24h gain'),
    if (biggest != null &&
        biggest.id != mostTraded?.$1.id &&
        biggest.id != gainer?.id)
      (biggest, 'Largest market · ${biggest.third} cap'),
  ];
}

typedef _Quote = ({
  String price,
  Decimal? change,
  String? venue,
  AssetPrice? raw,
});

class _MarketQuote extends StatelessWidget {
  const _MarketQuote(this.market, {required this.builder});

  final MarketItem market;
  final Widget Function(BuildContext, _Quote) builder;

  @override
  Widget build(BuildContext context) {
    final venue = LiveAssets.venues.value?[market.id];
    if (Repositories.assetsLive && venue != null) {
      return LiveQuote(
        asset: market.id,
        venue: venue,
        builder: (context, quote) => builder(context, (
          price: quote == null
              ? 'No price'
              : MarketPrices.formatQuote(quote.price.value, compact: true),
          change: quote?.change24hPct?.value,
          venue: venueLine(market.id, venue, quote),
          raw: quote,
        )),
      );
    }
    return ValueListenableBuilder(
      valueListenable: MarketPrices.of(market.id),
      builder: (context, price, _) => builder(context, (
        price: MarketPrices.formatDecimal(price, compact: true),
        change: d('${market.changePct}'),
        venue: null,
        raw: null,
      )),
    );
  }
}

/// A row's line: the Gateway's sparkline for a live asset, else the
/// simulated history the Favorites cards and search results draw
/// ([MarketLineChart]), in Figma's dot-matrix fill. Trending, Market movers,
/// search and the trader lists all draw it, so every market row on Explore
/// shows where the market has been (owner, 2026-12-06).
Widget _marketLine(MarketItem market, _Quote quote) => quote.venue != null
    ? liveMarketLine(market, quote.raw, height: 32.762, brand: true)
    : MarketLineChart(
        id: market.id,
        changePct: market.changePct,
        price: toPixels(MarketPrices.of(market.id).value),
        height: 32.762,
        brand: true,
      );

/// Below this width a row's line draws narrower, so the name keeps room at
/// 1.3x text (RESPONSIVE.md: 320 must fit).
const double _narrowScreen = 360;

/// A row line's width, and the least width of the price beside it so the
/// lines stand in one column: narrower on a small phone.
double _lineWidth(BuildContext context) =>
    MediaQuery.sizeOf(context).width < _narrowScreen ? 48 : 86;
double _priceWidth(BuildContext context) =>
    MediaQuery.sizeOf(context).width < _narrowScreen ? 0 : 84;

class ExploreAssetRow extends StatelessWidget {
  const ExploreAssetRow({
    super.key,
    required this.market,
    required this.onTap,
    this.detail,
    this.trending = false,
    this.divided = true,
  });

  final MarketItem market;
  final String? detail;
  final VoidCallback onTap;
  final bool trending;
  final bool divided;

  static const _sparks = {
    'SOL': 'assets/figma/explore_sol_spark.svg',
    'BTC': 'assets/figma/explore_btc_spark.svg',
    'ETH': 'assets/figma/explore_eth_spark.svg',
  };

  @override
  Widget build(BuildContext context) => _MarketQuote(
    market,
    builder: (context, quote) {
      final description = [
        ?detail,
        if (quote.venue != null) quote.venue!,
      ].join(' · ');
      final spark = _sparks[market.id];
      return _Row(
        height: trending ? 85 : 75,
        title: market.fullName,
        titleSize: 20,
        ticker: market.id,
        above: !trending && description.isNotEmpty ? description : null,
        subtitle: trending && description.isNotEmpty ? description : null,
        value: quote.price,
        valueSize: 19,
        change: quote.change,
        // Figma's drawn sparks on the three trending rows it drew; every
        // other row, and any live one, the market's own line.
        middle: trending && quote.venue == null && spark != null
            ? SvgPicture.asset(spark, excludeFromSemantics: true)
            : _marketLine(market, quote),
        middleWidth: trending ? 86 : _lineWidth(context),
        valueMinWidth: trending ? 0 : _priceWidth(context),
        divided: divided,
        onTap: onTap,
      );
    },
  );
}

/// One of Explore search's results (Figma 873:6122): the market's picture,
/// its name over what it is ("Asset · ETH", "Trader market"), its line, and
/// its price over the move. Figma draws the row without the line; the owner
/// asked for one (2026-12-05), so each result shows where it has been.
/// The line is the Favorites cards' ([MarketLineChart]), simulated in the
/// demo; a live asset draws the Gateway's sparkline or nothing.
class ExploreSearchRow extends StatelessWidget {
  const ExploreSearchRow({
    super.key,
    required this.market,
    required this.onTap,
    this.trader = false,
    this.divided = true,
  });

  final MarketItem market;
  final VoidCallback onTap;

  /// A trader's market, not an asset.
  final bool trader;
  final bool divided;

  /// Figma's picture: 40 across, a coin drawn at 32 inside it.
  static const double _picture = 40;

  @override
  Widget build(BuildContext context) => _MarketQuote(
    market,
    builder: (context, quote) => _Row(
      height: 72,
      middleWidth: _lineWidth(context),
      valueMinWidth: _priceWidth(context),
      title: trader ? market.name : market.fullName,
      subtitle: trader ? 'Trader market' : 'Asset · ${market.id}',
      avatar: trader
          ? _TraderAvatar(market.id, _picture)
          : SizedBox.square(
              dimension: _picture,
              child: Center(child: VistaIcon(market.rowIcon, size: 32)),
            ),
      dividerInset: _picture + 12,
      middle: _marketLine(market, quote),
      value: quote.price,
      change: quote.change,
      divided: divided,
      onTap: onTap,
    ),
  );
}

class _TraderAvatar extends StatelessWidget {
  const _TraderAvatar(this.handle, this.size);

  final String handle;
  final double size;

  static const _portraits = {
    '0xreal': 'assets/figma/explore_real.png',
    'lunaq': 'assets/figma/explore_lunaq.png',
    'Orion': 'assets/figma/explore_orion.png',
    'deltaone': 'assets/figma/explore_orion.png',
    'kestrel': 'assets/figma/explore_kestrel.png',
    'kilo.sol': 'assets/figma/explore_kilo.png',
  };

  @override
  Widget build(BuildContext context) {
    final path = _portraits[handle];
    if (path == null) return TraderAvatar(handle: handle, size: size);
    return ClipOval(
      child: Image.asset(path, width: size, height: size, fit: BoxFit.cover),
    );
  }
}

class _TraderRow extends StatelessWidget {
  const _TraderRow(this.market, this.reason, {this.divided = true});

  final MarketItem market;
  final String reason;
  final bool divided;

  @override
  Widget build(BuildContext context) => _MarketQuote(
    market,
    builder: (context, quote) => _Row(
      height: 68,
      title: market.name,
      titleSize: 19,
      subtitle: reason,
      avatar: _TraderAvatar(market.id, 42),
      dividerInset: 54,
      middle: _marketLine(market, quote),
      middleWidth: _lineWidth(context),
      valueMinWidth: _priceWidth(context),
      value: quote.price,
      change: quote.change,
      divided: divided,
      onTap: () => openTraderMarket(context, market),
    ),
  );
}

class _TraderCard extends StatelessWidget {
  const _TraderCard({required this.market, required this.reason});

  final MarketItem market;
  final String reason;

  @override
  Widget build(BuildContext context) => _MarketQuote(
    market,
    builder: (context, quote) => VistaPressable(
      onTap: () => openTraderMarket(context, market),
      child: Container(
        width: 214,
        constraints: const BoxConstraints(minHeight: 128),
        padding: const EdgeInsets.fromLTRB(16, 13, 16, 16),
        decoration: BoxDecoration(
          color: VistaColors.surface,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                _TraderAvatar(market.id, 30),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    market.name,
                    style: _bold(18),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 9),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Row(
                children: [
                  Text(quote.price, style: _bold(24)),
                  const SizedBox(width: 8),
                  if (quote.change case final change?)
                    _Change(change, size: 15),
                  const SizedBox(width: 8),
                  Text('24h', style: _muted(12)),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Text(
              reason,
              style: _muted(14),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    ),
  );
}

class ExploreFollowedCalls extends StatelessWidget {
  const ExploreFollowedCalls({
    super.key,
    required this.showAssets,
    required this.showTraders,
  });

  final bool showAssets;
  final bool showTraders;

  @override
  Widget build(BuildContext context) {
    final calls = CallsSession.live
        ? CallsSession.following.value
        : [
            for (final take in CallsStore.all.value)
              if (FollowState.isFollowing(take.handle)) take,
          ];
    final filtered =
        calls.where((take) {
          final traderMarket =
              MarketsMock.traderCards.containsKey(take.ticker) ||
              (take.idea?.traderMarket ?? false);
          return !Moderation.isBlocked(take.handle) &&
              (traderMarket ? showTraders : showAssets);
        }).toList()..sort(
          (a, b) =>
              CallsStore.minutesAgo(a.age)
                  .compareTo(CallsStore.minutesAgo(b.age)),
        );
    final visible = filtered.take(showAssets && showTraders ? 4 : 3).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Heading('Calls from people you follow'),
        if (CallsSession.live && !CallsSession.loaded.value)
          const VistaSkeletonList(count: 3, label: 'Loading calls')
        else if (visible.isEmpty &&
            CallsSession.live &&
            CallsSession.problem.value != null)
          VistaEmptyState.error(what: 'calls', onRetry: CallsSession.refresh)
        else if (visible.isEmpty)
          const _EmptyLine('No calls from people you follow')
        else
          // The call cards the profile's Calls use (owner, 2026-12-02:
          // they were plain rows here).
          Padding(
            padding: const EdgeInsets.fromLTRB(
              VistaSpace.gutter,
              VistaSpace.xs,
              VistaSpace.gutter,
              0,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, take) in visible.indexed)
                  TakePost(
                    take: take,
                    avatar: _TraderAvatar(take.handle, ThreadPost.avatarSize),
                    threaded: i < visible.length - 1,
                    onCaller: () =>
                        Navigator.of(context)
                            .push(ProfileScreen.route(take.handle)),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

void _openCall(BuildContext context, Take take) =>
    Navigator.of(context).push(CallerPlayScreen.takeRoute(take));

class _MostCalled extends StatelessWidget {
  const _MostCalled({required this.assets, required this.onAsset});

  final List<MarketItem> assets;
  final ValueChanged<MarketItem> onAsset;

  @override
  Widget build(BuildContext context) {
    final rails = LiveExplore.rails.value;
    final byId = {for (final market in assets) market.id: market};
    final served = rails?.mostCalled
        .where((card) => byId.containsKey(card.symbol))
        .firstOrNull;
    final source = CallsSession.live
        ? CallsSession.forYou.value
        : CallsStore.all.value;
    final markets = {
      ...byId,
      if (!Repositories.assetsLive)
        for (final market in exploreTraders()) market.id: market,
    };
    final calls = <String, List<Take>>{};
    for (final take in source) {
      if (markets.containsKey(take.ticker) &&
          !Moderation.isBlocked(take.handle) &&
          CallsStore.minutesAgo(take.age) <= 24 * 60) {
        (calls[take.ticker] ??= []).add(take);
      }
    }
    final ranked = calls.entries.toList()
      ..sort((a, b) => b.value.length.compareTo(a.value.length));
    final market = served != null
        ? markets[served.symbol]
        : Repositories.assetsLive && !CallsSession.live
        ? null
        : markets[ranked.firstOrNull?.key];
    final marketCalls = calls[market?.id] ?? const <Take>[];
    final count =
        served?.callCount ?? (served == null ? marketCalls.length : null);
    final isTrader = market != null && !byId.containsKey(market.id);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Heading('Most called', trailing: 'Past 24h'),
        if (market == null)
          const _EmptyLine('No calls in the past 24h')
        else
          _MarketQuote(
            market,
            builder: (context, quote) {
              final history =
                  market.line ??
                  served?.sparkline
                      .map((point) => toPixels(point.value))
                      .toList();
              final hasHistory = (history?.length ?? 0) > 1;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Row(
                    height: 46,
                    title: isTrader ? '${market.name} market' : market.fullName,
                    titleSize: 18,
                    subtitle: count == null
                        ? quote.venue
                        : '$count ${count == 1 ? 'call' : 'calls'}',
                    avatar: isTrader
                        ? _TraderAvatar(market.id, 34)
                        : VistaIcon(market.rowIcon, size: 34),
                    value: quote.price,
                    valueSize: 20,
                    change: quote.change,
                    inlineChangeLabel: '24h',
                    onTap: () => isTrader
                        ? openTraderMarket(context, market)
                        : onAsset(market),
                  ),
                  if (!Repositories.assetsLive || hasHistory)
                    _CallHistory(
                      market: market,
                      calls: marketCalls,
                      last: quote.raw?.price.value,
                      history: history,
                    ),
                ],
              );
            },
          ),
      ],
    );
  }
}

/// Most called's chart: the market's price with each caller's face pinned
/// where they called, as the trade page's Callers chart pins them
/// ([callerPins]): their side's ring at the moment of the call, sitting on
/// the line at the price then. Tap one for their play.
///
/// The demo draws [TradeMock.pathOf], the one price path every trade chart
/// draws, which passes through each caller's entry, so a pin here sits
/// where it does on the trade page. Live mode draws the Gateway's
/// sparkline, and a pin sits on it at the call's time. The window is the
/// shortest of [_windows] that holds the oldest pinned call, so calls from
/// the last few hours spread out instead of crowding the right edge.
class _CallHistory extends StatelessWidget {
  const _CallHistory({
    required this.market,
    required this.calls,
    this.last,
    this.history,
  });

  final MarketItem market;
  final List<Take> calls;
  final Decimal? last;
  final List<double>? history;
  static const _height = 141.0;

  /// The chart's spans, in hours; the first that fits the calls.
  static const _windows = [6, 12, 24];

  /// The trade page's caller mark size.
  static const _face = 28.0;

  /// The most faces drawn, newest kept.
  static const _maxPins = 6;

  /// Line samples across the window.
  static const _samples = 48;

  @override
  Widget build(BuildContext context) {
    const style = DotMatrixStyle.portfolio;
    final isLive = Repositories.assetsLive;
    // Callers only: a call backed by a position has an entry to pin.
    final callers =
        [
          for (final take in calls)
            if (take.call != null) take,
        ]..sort(
          (a, b) =>
              CallsStore.minutesAgo(a.age)
                  .compareTo(CallsStore.minutesAgo(b.age)),
        );
    final oldest = callers.isEmpty
        ? 0
        : CallsStore.minutesAgo(callers.last.age);
    final hours = _windows.firstWhere(
      (h) => oldest <= h * 60 * 0.9,
      orElse: () => _windows.last,
    );
    final minutes = hours * 60;
    final close = last == null
        ? history?.lastOrNull ?? toPixels(MarketPrices.of(market.id).value)
        : toPixels(last!);
    final values = isLive ? _liveLine(hours, close) : _demoLine(minutes, close);
    if (values.length < 2) return const SizedBox.shrink();
    final shown = [
      for (final take in callers.take(_maxPins))
        if (CallsStore.minutesAgo(take.age) <= minutes) take,
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      child: Column(
        children: [
          SizedBox(
            height: _height,
            child: LayoutBuilder(
              builder: (context, box) {
                final size = Size(box.maxWidth, _height);
                final (points, _) = DotMatrixChartPainter.layout(
                  values,
                  values.first,
                  size,
                  style,
                );
                final plotLeft = points.first.dx;
                final plotRight = points.last.dx;
                // Where the line is at [minutesAgo]: between its two
                // nearest samples.
                Offset onLine(int minutesAgo) {
                  final x =
                      plotLeft +
                      (plotRight - plotLeft) * (1 - minutesAgo / minutes);
                  for (var i = 1; i < points.length; i++) {
                    final a = points[i - 1], b = points[i];
                    if (x <= b.dx) {
                      final t = b.dx == a.dx ? 0.0 : (x - a.dx) / (b.dx - a.dx);
                      return Offset(x, a.dy + (b.dy - a.dy) * t);
                    }
                  }
                  return points.last;
                }

                const r = _face / 2;
                return Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned.fill(
                      child: VistaDotMatrixChart(
                        values: values,
                        open: values.first,
                        height: _height,
                        style: style,
                      ),
                    ),
                    // Oldest first, so the newest call is on top.
                    for (final take in shown.reversed)
                      () {
                        final at = onLine(CallsStore.minutesAgo(take.age));
                        final x = at.dx.clamp(r, size.width - r);
                        final y = at.dy.clamp(r, _height - r);
                        final call = take.call!;
                        return Positioned(
                          left: x - VistaSize.tapTarget / 2,
                          top: y - VistaSize.tapTarget / 2,
                          width: VistaSize.tapTarget,
                          height: VistaSize.tapTarget,
                          child: Semantics(
                            button: true,
                            label:
                                "${call.handle}'s "
                                '${call.side.label.toLowerCase()} call, '
                                '${take.age} ago',
                            excludeSemantics: true,
                            child: VistaPressable(
                              onTap: () => _openCall(context, take),
                              child: Center(
                                child: CallerFace(
                                  handle: call.handle,
                                  side: call.side,
                                  size: _face,
                                  ring: true,
                                ),
                              ),
                            ),
                          ),
                        );
                      }(),
                  ],
                );
              },
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (final label in [
                '${hours}h ago',
                '${hours ~/ 2}h ago',
                'Now',
              ])
                // The chart's time axis in the ledger face (brand kit 08).
                Text(label, style: VistaType.monoAxis),
            ],
          ),
        ],
      ),
    );
  }

  /// The trade page's demo history over the last [minutes], through every
  /// caller's entry, ending on [close].
  List<double> _demoLine(int minutes, double close) {
    final path = TradeMock.pathOf(
      market.id,
      last: toPixels(MarketPrices.base(market.id)),
      anchors: CallsStore.entriesOn(market.id),
    );
    final end = TradeMock.chartEnd;
    return [
      for (var i = 0; i < _samples - 1; i++)
        path.at(
          end.subtract(
            Duration(
              seconds: (minutes * 60 * (1 - i / (_samples - 1))).round(),
            ),
          ),
        ),
      close,
    ];
  }

  /// The Gateway's 24h sparkline, cut to the last [hours] of it, ending on
  /// [close].
  List<double> _liveLine(int hours, double close) {
    final h = history;
    if (h == null || h.length < 2) return const [];
    final keep = math.max(2, (h.length * hours / 24).ceil());
    final cut = h.sublist(math.max(0, h.length - keep));
    return [...cut.take(cut.length - 1), close];
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.title, {this.subtitle, this.trailing, this.onTap});

  final String title;
  final String? subtitle;
  final String? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 17, 16, 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text(title, style: _bold(25))),
            if (trailing case final label?) ...[
              const SizedBox(width: 12),
              if (onTap == null)
                Text(label, style: _muted(13))
              else
                VistaPressable(
                  onTap: onTap,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 44),
                    child: Center(child: Text(label, style: _muted(13))),
                  ),
                ),
            ],
          ],
        ),
        if (subtitle case final text?) ...[
          const SizedBox(height: 4),
          Text(text, style: _muted(14)),
          const SizedBox(height: 5),
        ],
      ],
    ),
  );
}

class _Rule extends StatelessWidget {
  const _Rule();

  @override
  Widget build(BuildContext context) => const SizedBox(
    height: 1,
    width: double.infinity,
    child: ColoredBox(color: _line),
  );
}

class _EmptyLine extends StatelessWidget {
  const _EmptyLine(this.message);

  final String message;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
    child: Text(message, style: _muted(14)),
  );
}

/// The strip at the top of For you: one pill per asset, scrolling sideways,
/// each with its coin, ticker, live price and 4h change. Tapping one opens
/// the asset. The change comes from the same history the charts draw: the
/// Gateway's 24h line when live, the trade page's price path in the demo.
/// With no history there is no change, and the pill shows only the price.
class ExploreTickerPills extends StatelessWidget {
  const ExploreTickerPills({
    super.key,
    required this.assets,
    required this.onAsset,
  });

  final List<MarketItem> assets;
  final ValueChanged<MarketItem> onAsset;

  /// The window the change is measured over.
  static const hours = 4;

  /// One pill's height: the tap target.
  static const double height = VistaSize.tapTarget;

  @override
  Widget build(BuildContext context) {
    if (assets.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: VistaSpace.sm),
      child: SizedBox(
        height: height,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: _gutter,
          itemCount: assets.length,
          separatorBuilder: (_, _) => const SizedBox(width: VistaSpace.sm),
          itemBuilder: (context, i) =>
              _TickerPill(market: assets[i], onTap: () => onAsset(assets[i])),
        ),
      ),
    );
  }

  /// The percent move from [hours] ago to [now], or null with no history.
  static Decimal? change(MarketItem market, Decimal? now) {
    if (now == null) return null;
    final open = _openOf(market);
    if (open == null || open == Decimal.zero) return null;
    return ((now - open) * Decimal.fromInt(100) / open).toDecimal(
      scaleOnInfinitePrecision: 4,
    );
  }

  static final _demoOpens = <String, Decimal>{};

  static Decimal? _openOf(MarketItem market) {
    if (Repositories.assetsLive) {
      final line = market.line;
      if (line == null || line.length < 2) return null;
      // The line spans 24h; step back the share of it that is [hours].
      final back = ((line.length - 1) * hours / 24).ceil();
      return quantize(line[line.length - 1 - back], scale: 6);
    }
    final anchors = CallsStore.entriesOn(market.id);
    return _demoOpens.putIfAbsent('${market.id}:${anchors.length}', () {
      final path = TradeMock.pathOf(
        market.id,
        last: toPixels(MarketPrices.base(market.id)),
        anchors: anchors,
      );
      return quantize(
        path.at(TradeMock.chartEnd.subtract(const Duration(hours: hours))),
        scale: 6,
      );
    });
  }
}

class _TickerPill extends StatelessWidget {
  const _TickerPill({required this.market, required this.onTap});

  final MarketItem market;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => _MarketQuote(
    market,
    builder: (context, quote) {
      final now = Repositories.assetsLive
          ? quote.raw?.price.value
          : MarketPrices.now(market.id);
      final change = ExploreTickerPills.change(market, now);
      return Semantics(
        button: true,
        label:
            '${market.id}, ${quote.price}'
            '${change == null ? '' : ', ${change.round(scale: 2)}% in 4 hours'}',
        excludeSemantics: true,
        child: VistaPressable(
          onTap: onTap,
          child: Container(
            key: ValueKey('ticker-pill-${market.id}'),
            height: ExploreTickerPills.height,
            padding: const EdgeInsets.only(left: 6, right: 14),
            decoration: BoxDecoration(
              color: VistaColors.surface,
              borderRadius: BorderRadius.circular(ExploreTickerPills.height),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                VistaIcon(market.rowIcon, size: 32),
                const SizedBox(width: VistaSpace.sm),
                Text(market.id, style: VistaType.row, maxLines: 1),
                const SizedBox(width: VistaSpace.sm),
                Text(
                  quote.price,
                  style: VistaType.figures(VistaType.rowMedium)
                      .copyWith(color: VistaColors.textSecondary),
                  maxLines: 1,
                ),
                if (change != null) ...[
                  const SizedBox(width: VistaSpace.sm),
                  _Change(change, size: 14),
                ],
              ],
            ),
          ),
        ),
      );
    },
  );
}

class _Change extends StatelessWidget {
  const _Change(this.value, {this.size = 14});

  final Decimal value;
  final double size;

  @override
  Widget build(BuildContext context) {
    final rounded = value.round(scale: 2);
    final text = rounded
        .abs()
        .toStringAsFixed(2)
        .replaceFirst(RegExp(r'0$'), '');
    return Text(
      '${rounded < Decimal.zero
          ? '−'
          : rounded > Decimal.zero
          ? '+'
          : ''}$text%',
      style: _bold(size).copyWith(
        color: rounded < Decimal.zero
            ? VistaColors.short
            : rounded > Decimal.zero
            ? VistaColors.long
            : VistaColors.textSecondary,
      ),
      maxLines: 1,
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.height,
    required this.title,
    required this.value,
    required this.onTap,
    this.titleSize = 17,
    this.valueSize = 17,
    this.divided = false,
    this.dividerInset = 0,
    this.ticker,
    this.above,
    this.subtitle,
    this.inlineChangeLabel,
    this.avatar,
    this.middle,
    this.change,
    this.valueMinWidth = 0,
    this.middleWidth = 86,
  });

  final double height;
  final String title;
  final double titleSize;
  final String value;
  final double valueSize;
  final VoidCallback onTap;
  final bool divided;
  final double dividerInset;
  final String? ticker;
  final String? above;
  final String? subtitle;
  final String? inlineChangeLabel;
  final Widget? avatar;
  final Widget? middle;
  final Decimal? change;

  /// Keeps the price column at least this wide, so a list of rows lines its
  /// charts up in one column whatever each price's length.
  final double valueMinWidth;

  /// The chart's width ([middle]).
  final double middleWidth;

  @override
  Widget build(BuildContext context) => Padding(
    padding: _gutter,
    child: Column(
      children: [
        VistaPressable(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: height),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  if (avatar case final photo?) ...[
                    photo,
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (above case final text?) ...[
                          Text(
                            text,
                            style: _muted(13),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 5),
                        ],
                        Text.rich(
                          TextSpan(
                            text: title,
                            children: [
                              if (ticker case final symbol?)
                                TextSpan(
                                  text: '  $symbol',
                                  style: _muted(12)
                                      .copyWith(fontWeight: FontWeight.w700),
                                ),
                            ],
                          ),
                          style: _bold(titleSize),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (subtitle case final text?) ...[
                          const SizedBox(height: 4),
                          Text(
                            text,
                            style: _muted(14),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (middle case final chart?)
                    SizedBox(width: middleWidth, height: 32.762, child: chart),
                  const SizedBox(width: 8),
                  Flexible(
                    flex: 0,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(minWidth: valueMinWidth),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          if (value.isNotEmpty)
                            Text(value, style: _bold(valueSize), maxLines: 1),
                          if (change case final move?) ...[
                            if (value.isNotEmpty) const SizedBox(height: 3),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                _Change(move, size: 14),
                                if (inlineChangeLabel case final label?) ...[
                                  const SizedBox(width: 4),
                                  Text(label, style: _muted(12)),
                                ],
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (divided)
          Padding(
            padding: EdgeInsets.only(left: dividerInset),
            child: const _Rule(),
          ),
      ],
    ),
  );
}

extension<T> on Iterable<T> {
  T? reduceOrNull(T Function(T, T) combine) => isEmpty ? null : reduce(combine);
}
