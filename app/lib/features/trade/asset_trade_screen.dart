import 'dart:async';
import 'dart:math' as math;

import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';

import '../../api/repositories.dart';
import '../../charting/charting.dart';
import '../../core/app_activity.dart';
import '../../core/numeric/decimal_ops.dart';
import '../../design_system/design_system.dart';
import '../../scenario/scenario.dart';
import '../portfolio/portfolio_mock.dart';
import '../portfolio/orders_state.dart';
import '../portfolio/position_levels.dart';
import '../portfolio/position_sheet.dart';
import '../live/live_feed.dart';
import '../live/market_prices.dart';
import '../live/prices_repository.dart';
import '../live/venues.dart';
import '../markets/markets_mock.dart';
import '../calls/calls_store.dart';
import '../market/chart_sheet.dart';
import '../settings/settings_state.dart';
import '../watchlist/watchlist_state.dart';
import '../assets/assets_repository.dart';
import 'activity_panel.dart';
import 'book_panel.dart';
import 'caller_play_screen.dart';
import 'callers_panel.dart';
import 'caller_thread.dart';
import 'candle_chart.dart';
import 'market_widgets.dart';
import 'order_ticket.dart';
import 'trade_mock.dart';
import '../notifications/notifications_session.dart';
import 'price_alert_sheet.dart';

/// An asset's trade page (Figma "Trade — BTC": 206:110 chart open, swiped-up
/// panels 214:110 Market, 214:428 Book, 214:746 Callers; Activity
/// 1070:6755). Opens with the panels up on Market.
class AssetTradeScreen extends StatefulWidget {
  const AssetTradeScreen({super.key, required this.ticker});

  /// Slides in as a plain page: the coin doesn't fly in from the list that
  /// opened it.
  static Route<void> route(String ticker) =>
      MaterialPageRoute(builder: (_) => AssetTradeScreen(ticker: ticker));

  final String ticker;

  @override
  State<AssetTradeScreen> createState() => _AssetTradeScreenState();
}

class _AssetTradeScreenState extends State<AssetTradeScreen> {
  bool _followingOnly = true;
  int _interval = TradeMock.defaultInterval;

  /// The panel under the chart; Callers pins its callers' faces on it.
  int _panel = 0;
  static const _activityPanelIndex = 1;
  static const _callersPanelIndex = 2;

  /// With the Gateway's assets: the page's figures from
  /// `GET /v1/assets/{assetId}`. Null in the demo and until the first read
  /// lands. A failed re-read keeps the last one ([_detailFailed]).
  AssetDetail? _detail;
  bool _detailFailed = false;

  /// The last detail read said this market isn't there.
  bool _missing = false;
  bool get _live => Repositories.assetsLive;

  /// The venue this page shows: chosen once when it opens, so a venue that
  /// comes back never switches an open page.
  String? _venue;
  Timer? _reread;

  /// Counts detail reads so a slow answer never replaces a newer one.
  int _detailLoad = 0;
  static final _random = math.Random();

  @override
  void initState() {
    super.initState();
    if (_live) {
      _follow();
      AppActivity.foreground.addListener(_follow);
    }
  }

  @override
  void dispose() {
    AppActivity.foreground.removeListener(_follow);
    _reread?.cancel();
    super.dispose();
  }

  /// Reads the detail while the app is on screen, at once when it comes back,
  /// and not at all in between.
  void _follow() {
    _reread?.cancel();
    _reread = null;
    if (AppActivity.foreground.value) unawaited(_loadDetail());
  }

  /// Reads the detail now and again each minute, 0 to 10 seconds late so
  /// clients don't arrive together. A new settled edge re-reads the candles.
  /// A read overtaken by a newer one is dropped.
  Future<void> _loadDetail() async {
    final load = ++_detailLoad;
    try {
      final d = await Repositories.assets.detail(widget.ticker);
      final venue = _venue ?? await _chooseVenue(d);
      if (mounted && load == _detailLoad) {
        setState(() {
          _detail = d;
          _venue = venue;
          _detailFailed = false;
          _missing = false;
        });
      }
    } catch (e) {
      debugPrint('AssetTradeScreen ${widget.ticker}: $e');
      if (mounted && load == _detailLoad) {
        setState(() {
          _detailFailed = true;
          _missing = isMissingMarket(e);
        });
      }
    }
    if (!mounted || load != _detailLoad || !AppActivity.foreground.value) {
      return;
    }
    _reread = Timer(
      Duration(seconds: 60 + _random.nextInt(11)),
      () => unawaited(_loadDetail()),
    );
  }

  /// [pickVenue] on this moment's quotes. Without them it still picks, from
  /// the candles.
  Future<String> _chooseVenue(AssetDetail d) async {
    try {
      final prices = await Repositories.prices.latest(assets: [widget.ticker]);
      prices.forEach(VenueQuotes.put);
    } catch (e) {
      debugPrint('AssetTradeScreen ${widget.ticker} prices: $e');
    }
    return pickVenue(
      d,
      VenueQuotes.ofAsset(widget.ticker),
      DateTime.now(),
      heldFor: (v) => VenueQuotes.heldFor(widget.ticker, v),
    );
  }

  /// The chosen venue's newest candle is more than 5 minutes behind.
  bool get _noRecentData {
    final d = _detail;
    final at = _venue == null ? null : d?.atVenue(_venue!);
    if (d == null || at?.lastCandleAt == null) return false;
    return !at!.hasRecentCandles(d.settledEdge);
  }

  AssetQuote get _quote =>
      TradeMock.quotes[widget.ticker] ?? TradeMock.quotes['BTC']!;

  /// The market this page is about. The demo falls back to BTC's quote; the
  /// Gateway's page never shows one asset under another's name.
  String get _ticker => _live ? widget.ticker : _quote.ticker;

  /// The ticket and its sessions know only the assets the demo quotes
  /// (VBE #887, D17's later slice): a listed asset it has no quote for
  /// has no ticket yet, so Long and Short are off and say why.
  bool get _untradable => _live && !Scenario.tradable(_ticker);

  void _notBuilt(String what) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('$what — not in the demo yet')));
  }

  void _favoriteChanged(String name, bool added) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            added ? 'Added $name to Favorites' : 'Removed $name from Favorites',
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: DisplayPrefs.chartMode,
      builder: (context, mode, _) => _sheet(mode),
    );
  }

  Widget _sheet(PlotMode mode) => ValueListenableBuilder(
    valueListenable: Scenario.positions,
    builder: (context, positions, _) => _sheetWith(mode, positions),
  );

  Widget _sheetWith(PlotMode mode, List<PortfolioPosition> positions) {
    // Figma 1070:6755: on Activity, holding one here, the bar is Manage
    // position in place of Long and Short; with none (1070:6904) it keeps
    // them, since opening one is what the tab asks for.
    final held = [
      for (final p in positions)
        if (p.detail.symbol == _ticker) p,
    ];
    return ChartSheet(
      header: (_) => _header(),
      chart: (_) => ListenableBuilder(
        listenable: Listenable.merge([
          CallsStore.all,
          Scenario.followed,
          OrdersState.open,
        ]),
        builder: (context, _) => CandleChart(
          ticker: _ticker,
          price: toPixels(MarketPrices.base(_ticker)),
          interval: _interval,
          mode: mode,
          // The callers' entries are demo prices, so never over real candles.
          pins: !_live && _panel == _callersPanelIndex
              ? _callerPins()
              : const [],
          // Your position here (entry, take profit, stop loss, liquidation)
          // and your orders waiting to fill.
          levels: chartLevelsOn(_ticker, positions),
          venue: _venue,
          settledEdge: _detail?.settledEdge,
          noRecentData: _noRecentData,
          unavailable: _detailFailed,
          missing: _missing,
        ),
      ),
      // Toggle art shows the selected type: candles, or line.
      chartTypeAsset: mode == PlotMode.candles
          ? VistaAssets.chartTypeCandles
          : VistaAssets.chartTypeToggle,
      // Same preference as Settings › Display › Charts.
      onChartType: () => DisplayPrefs.chartMode.value = mode == PlotMode.candles
          ? PlotMode.line
          : PlotMode.candles,
      intervals: TradeMock.intervals,
      defaultInterval: TradeMock.defaultInterval,
      // Live candles come in the Gateway's granularities only.
      intervalAvailable: Repositories.assetsLive
          ? (i) => CandleGranularity.ofInterval(i).contract
          : null,
      onIntervalChanged: (i) => setState(() => _interval = i),
      onPanelChanged: (i) => setState(() => _panel = i),
      onSide: _openTicket,
      // Figma 501:5949: Long and Short at 35% until the page has a price.
      sidesEnabled:
          !(_live && _venue == null && !_detailFailed && !_missing) &&
          !_untradable,
      // Said before the tap, not after it (it used to end in a "not in
      // the demo yet" snackbar).
      sidesReason: _untradable ? "$_ticker isn't tradable yet" : null,
      sideNote: _live ? 'demo' : null,
      onNotBuilt: _notBuilt,
      barAction: _panel == _activityPanelIndex && held.isNotEmpty
          ? VistaPillButton(
              label: 'Manage position',
              variant: VistaPillVariant.accent,
              onPressed: () =>
                  showPositionSheet(context, held.first, fromMarket: true),
            )
          : null,
      panels: [
        // What people come for first; the raw book last.
        ChartSheetPanel('Market', _marketPanel()),
        // Figma 1070:6755: your position here, then your past trades,
        // second after Market. Alerts are the bell's.
        ChartSheetPanel('Activity', ActivityPanel(ticker: _ticker)),
        ChartSheetPanel('Callers', _callersPanel()),
        ChartSheetPanel('Book', BookPanel(ticker: _ticker)),
      ],
    );
  }

  /// The ticket at the price this page shows. With no price to show, there is
  /// none to order at.
  void _openTicket(TradeSide side, {CallerPost? caller}) {
    final call = caller == null ? null : callerPlayIdea(caller, _ticker);
    if (!_live) {
      showKeypadOrderTicket(
        context,
        symbol: _ticker,
        side: side,
        call: call,
        sourceCallId: call == null ? null : '${call.callerHandle}/$_ticker',
      );
      return;
    }
    // The ticket and its sessions know only the assets the demo quotes
    // (VBE #887, D17's later slice): a listed asset it has no quote
    // for has no ticket yet.
    if (_untradable) return;
    final venue = _venue;
    final price = venue == null || _missing || PriceFeedHealth.unavailable
        ? null
        : VenueQuotes.priceOf(_ticker, venue);
    if (price == null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Price unavailable')));
      return;
    }
    showKeypadOrderTicket(
      context,
      symbol: _ticker,
      side: side,
      call: call,
      sourceCallId: call == null ? null : '${call.callerHandle}/$_ticker',
      price: price,
      venue: venue,
      maxLeverage: _detail?.summary.maxLeverage?.value
          .floor()
          .toBigInt()
          .toInt(),
      settledEdge: _detail?.settledEdge,
    );
  }

  Widget _header() {
    final q = _quote;
    return Padding(
      // Figma done 186:2462: the chart starts 16 under the change line.
      padding: const EdgeInsets.fromLTRB(
        VistaSpace.xs,
        2,
        VistaSpace.xs,
        VistaSpace.gutter,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              VistaIconButton(
                asset: VistaAssets.back,
                semanticLabel: 'Back',
                iconSize: VistaSize.icon,
                onPressed: () => Navigator.of(context).maybePop(),
              ),
              VistaIcon(
                // Figma done 186:2462 draws ETH here as its flat disc; the
                // logo is Explore's.
                (widget.ticker == 'ETH' ? VistaAssets.coinEthRow : null) ??
                    MarketsMock.assets
                        .where((m) => m.id == widget.ticker)
                        .firstOrNull
                        ?.rowIcon ??
                    // The coin Explore's row gives an asset with no art.
                    (_live
                        ? VistaAssets.coinPlaceholder
                        : VistaAssets.assetAvatar),
                size: 32,
              ),
              const SizedBox(width: VistaSpace.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(_ticker, style: VistaType.headline),
                        // Figma's leverage tag: 13 Semibold, 5 by 1, r6.
                        if (_leverage != null) ...[
                          const SizedBox(width: VistaSpace.md),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color: VistaColors.surfaceRaised,
                              borderRadius: BorderRadius.circular(
                                VistaRadius.sm,
                              ),
                            ),
                            child: Text(
                              _leverage!,
                              style: VistaType.body.copyWith(
                                color: VistaColors.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 1),
                    Text(
                      _live ? _detail?.summary.name ?? '' : q.name,
                      style: VistaType.bodyRegular.copyWith(
                        color: VistaColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              // Alert me: price alerts note in the demo's inbox; a live
              // inbox's alerts are the backend's (#312).
              // With the Gateway's assets the header shows one venue, and an
              // alert still follows the median, so it isn't offered here yet.
              if (!NotificationsSession.live && !_live)
                VistaIconButton(
                  asset: VistaAssets.bell,
                  semanticLabel: 'Alert me on $_ticker',
                  iconSize: 27,
                  color: VistaColors.textPrimary,
                  onPressed: () => showPriceAlertSheet(context, _ticker),
                ),
              ValueListenableBuilder(
                valueListenable: WatchlistState.assets,
                builder: (context, list, _) => VistaWatchButton(
                  watched: list.contains(_ticker),
                  onPressed: () => _favoriteChanged(
                    _ticker,
                    WatchlistState.toggleAsset(_ticker),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: VistaSpace.lg),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: VistaSpace.gutter),
            // Figma 232:159: the price on its own line, the 24h change
            // under it.
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Scales down on narrow phones instead of overflowing.
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: _live
                      ? _venuePrice()
                      : LiveUsd(
                          feedKey: MarketPrices.feedKey(q.ticker),
                          base: MarketPrices.base(q.ticker),
                          step: MarketPrices.step(q.ticker),
                          decimals: 2,
                          style: _priceStyle,
                        ),
                ),
                const SizedBox(height: VistaSpace.xl),
                if (_live)
                  ..._venueChange()
                else
                  // The move since the 24h open, following the live price.
                  ValueListenableBuilder(
                    valueListenable: MarketPrices.of(q.ticker),
                    builder: (context, price, _) {
                      final open = _open24h;
                      if (open == null) return const SizedBox.shrink();
                      final move = price - open;
                      final pct = divide(
                        move.abs() * Decimal.fromInt(100),
                        open,
                        scale: 2,
                      );
                      return VistaChangeLine(
                        up: move >= Decimal.zero,
                        amount: formatUsdDecimal(
                          move.abs(),
                          decimals: MarketPrices.decimalsOf(price),
                        ),
                        percent: '${pct?.toStringAsFixed(2) ?? '—'}%',
                      );
                    },
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Rebuilds [builder] on the chosen venue's quote and on every price poll,
  /// with the quote to show: null once polls have stopped getting answers.
  Widget _onVenueQuote(
    String venue,
    Widget Function(BuildContext context, AssetPrice? quote) builder,
  ) {
    final quote = VenueQuotes.of(widget.ticker, venue);
    return ListenableBuilder(
      listenable: Listenable.merge([quote, PriceFeedHealth.polls]),
      builder: (context, _) =>
          builder(context, PriceFeedHealth.unavailable ? null : quote.value),
    );
  }

  /// The chosen venue's price, or says why there is none. Figma's bar
  /// (143 × 34, radius 10) while the first read is on its way.
  Widget _venuePrice() {
    final muted = VistaType.bodyRegular.copyWith(color: VistaColors.textMuted);
    if (_missing) return Text('Market not listed', style: muted);
    final venue = _venue;
    if (venue == null) {
      return _detailFailed
          ? Text('Price unavailable', style: muted)
          : const VistaSkeleton(
              label: 'Loading price',
              child: VistaSkeletonBar(width: 143, height: 34, radius: 10),
            );
    }
    return _onVenueQuote(
      venue,
      (context, quote) => quote == null
          ? Text('Price unavailable', style: muted)
          : VistaRollingNumber(
              MarketPrices.formatQuote(quote.price.value),
              style: _priceStyle,
              tint: true,
            ),
    );
  }

  /// The chosen venue's 24h change as the Gateway sends it, a percent with
  /// no dollar amount, which venue this page is showing, and how old its
  /// quote is.
  List<Widget> _venueChange() {
    final venue = _venue;
    if (_missing) return const [];
    // Loading: Figma's change bar, 110 × 12, set 4 in.
    if (venue == null) {
      return _detailFailed
          ? const []
          : const [
              Padding(
                padding: EdgeInsets.only(left: VistaSpace.xs),
                child: VistaSkeletonBar(width: 110, height: 12),
              ),
            ];
    }
    final caption = VistaType.caption.copyWith(
      color: VistaColors.textSecondary,
    );
    return [
      _onVenueQuote(venue, (context, quote) {
        final pct = quote?.change24hPct;
        if (pct == null) return const SizedBox.shrink();
        return VistaChangeLine(
          up: pct.value >= Decimal.zero,
          percent: '${pct.text.replaceFirst('-', '')}%',
        );
      }),
      const SizedBox(height: VistaSpace.xxs),
      Text(Venues.label(venue), style: caption),
      _onVenueQuote(
        venue,
        (context, quote) => quote == null
            ? const SizedBox.shrink()
            : Text(
                quoteAgeText(
                  quote,
                  DateTime.now(),
                  VenueQuotes.heldFor(widget.ticker, venue),
                ),
                style: caption,
              ),
      ),
    ];
  }

  /// The leverage chip, in the demo only: the catalog has no source for it
  /// (VBE #311).
  String? get _leverage => _live ? null : _quote.leverage;

  /// The demo's price 24 hours ago, from its quoted change: mark ÷ (1 +
  /// change). The quote's change is mock data, a double: it enters at two
  /// places.
  Decimal? get _open24h => divide(
    MarketPrices.base(_ticker) * Decimal.fromInt(100),
    Decimal.fromInt(100) + quantize(_quote.changePct, scale: 2),
    scale: 8,
  );

  /// Figma done 186:2462: the price in 28 Heavy at −2%.
  static final TextStyle _priceStyle = VistaType.heroDense.copyWith(
    letterSpacing: 28 * -.02,
  );

  TextStyle get _small => VistaType.chip.copyWith(
    fontWeight: FontWeight.w500,
    color: VistaColors.textSecondary,
  );

  TextStyle get _rowLabel =>
      VistaType.rowMedium.copyWith(color: VistaColors.textMuted);

  /// The Market tab with the Gateway: the chosen venue's 24h range in
  /// Figma's widget. The catalog has no source for funding, the long / short
  /// split or open interest, so those widgets aren't shown.
  Widget _liveMarketPanel() {
    final muted = VistaType.bodyRegular.copyWith(color: VistaColors.textMuted);
    final d = _detail;
    final venue = _venue;
    if (_missing) return Text('Market not listed', style: muted);
    if (d == null || venue == null) {
      return _detailFailed
          ? Text('Market data unavailable', style: muted)
          : const TradeMarketSkeleton();
    }
    // A failed read can't vouch for the range it last gave.
    final range = _detailFailed ? null : d.atVenue(venue)?.range24h;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(Venues.label(venue), style: muted),
        const SizedBox(height: VistaSpace.lg),
        if (range == null)
          Text('24h range not available', style: _rowLabel)
        else
          _onVenueQuote(venue, (context, quote) {
            final price = quote?.price.value;
            final position = price == null
                ? null
                : rangePosition(price, range.low.value, range.high.value);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TradeMarketWidgets(
                  range: RangeFigures(
                    last: price == null
                        ? 'No price'
                        : MarketPrices.formatQuote(price, compact: true),
                    low: MarketPrices.formatQuote(
                      range.low.value,
                      compact: true,
                    ),
                    high: MarketPrices.formatQuote(
                      range.high.value,
                      compact: true,
                    ),
                    position: position,
                  ),
                ),
                if (price != null && position == null) ...[
                  const SizedBox(height: VistaSpace.sm),
                  Text('Outside the 24h range', style: _small),
                ],
                if (range.minuteCount < Duration.minutesPerDay) ...[
                  const SizedBox(height: VistaSpace.sm),
                  Text('From part of the last 24h', style: _small),
                ],
              ],
            );
          }),
        const SizedBox(height: VistaSpace.lg),
        Text(
          'Leverage, open interest, volume and funding not available',
          style: muted,
        ),
      ],
    );
  }

  /// The Market tab in the demo: Figma's four widgets (done 186:2462).
  Widget _marketPanel() {
    if (_live) return _liveMarketPanel();
    final q = _quote;
    final m = TradeMock.markets[q.ticker] ?? TradeMock.markets['BTC']!;
    final f = _figures;
    return TradeMarketWidgets(
      funding: FundingFigures(
        longsPay: m.longsPay,
        rate: '${m.fundingPct.abs()}%',
        paid: m.paidPeriods,
        periods: TradeMock.fundingPeriods,
      ),
      split: m.longShare,
      range: RangeFigures(
        last: MarketPrices.format(
          toPixels(MarketPrices.base(q.ticker)),
          compact: true,
        ),
        low: f.rangeLow,
        high: f.rangeHigh,
        position: f.rangePosition,
      ),
      openInterest: OpenInterestFigures(
        value: compactUsd(m.oiUsd),
        changePct: m.oiChangePct,
        history: m.oiHistory,
      ),
    );
  }

  /// The Market panel's figures in the demo: its design values.
  _MarketFigures get _figures {
    final q = _quote;
    final m = TradeMock.markets[q.ticker] ?? TradeMock.markets['BTC']!;
    // The demo's range is read off its drawn chart.
    final last = toPixels(MarketPrices.base(q.ticker));
    final (low, high) = TradeMock.range24h(
      q.ticker,
      last: last,
      changePct: q.changePct,
    );
    return _MarketFigures(
      openInterest: 'OI ${compactUsd(m.oiUsd)}',
      longShare: m.longShare,
      sideOi: (
        compactUsd(m.oiUsd * m.longShare),
        compactUsd(m.oiUsd * (1 - m.longShare)),
      ),
      longsPay: m.longsPay,
      fundingRate: '${m.fundingPct.abs()}% / 8h',
      fundingNext: TradeMock.fundingNext,
      volume: 'Vol ${compactUsd(m.volumeUsd)}',
      rangeLow: MarketPrices.format(low, compact: true),
      rangeHigh: MarketPrices.format(high, compact: true),
      rangePosition: high > low ? (last - low) / (high - low) : 0.5,
      fundingSummary:
          '${m.longsPay ? 'Longs' : 'Shorts'} paid ${m.paidPeriods} of '
          '${TradeMock.fundingPeriods}',
    );
  }

  /// The callers the Callers panel lists (Following or Everyone).
  List<CallerPost> _shownCallers() =>
      shownCallers(_ticker, followingOnly: _followingOnly);

  /// Each listed caller's face at their entry; tap for their play.
  List<ChartPin> _callerPins() => callerPins(
    ticker: _ticker,
    posts: _shownCallers(),
    onTap: (p) =>
        Navigator.of(context)
            .push(CallerPlayScreen.route(p, _ticker, fromMarket: true)),
  );

  Widget _callersPanel() => CallersPanel(
    ticker: _ticker,
    label: _ticker,
    followingOnly: _followingOnly,
    onFollowingOnly: (on) => setState(() => _followingOnly = on),
    note: _live ? 'Demo calls, not from the Gateway' : null,
    // Through this page's ticket: with no price to show, there is none to
    // order at.
    onJoin: (post) => _openTicket(post.side, caller: post),
  );
}

/// Where [price] sits in `[low, high]`, 0 to 1, to place the range dot. Null
/// when it is outside: the range ends at the settled edge, so a live price
/// can be. The comparison is exact; only the result is drawn.
double? rangePosition(Decimal price, Decimal low, Decimal high) {
  if (price < low || price > high) return null;
  if (high == low) return 0.5;
  return toPixels(divide(price - low, high - low, scale: 8)!);
}

/// What the demo's Market panel shows.
class _MarketFigures {
  const _MarketFigures({
    required this.openInterest,
    required this.longShare,
    required this.longsPay,
    required this.fundingRate,
    required this.fundingNext,
    required this.volume,
    required this.rangeLow,
    required this.rangeHigh,
    required this.rangePosition,
    required this.sideOi,
    required this.fundingSummary,
  });

  final String openInterest;
  final double longShare;
  final (String, String) sideOi;
  final bool longsPay;
  final String fundingRate;
  final String fundingNext;
  final String volume;
  final String rangeLow;
  final String rangeHigh;
  final double rangePosition;
  final String fundingSummary;
}

/// A dollar figure in about three digits: $412M, $1.2B, $950K.
String compactUsd(double v) {
  final a = v.abs();
  final (div, unit) = a >= 1e9
      ? (1e9, 'B')
      : a >= 1e6
      ? (1e6, 'M')
      : a >= 1e3
      ? (1e3, 'K')
      : (1.0, '');
  final n = a / div;
  final text = n >= 100 || unit.isEmpty
      ? n.toStringAsFixed(0)
      : n.toStringAsFixed(1).replaceAll(RegExp(r'\.0$'), '');
  return '${v < 0 ? '−' : ''}\$$text$unit';
}
