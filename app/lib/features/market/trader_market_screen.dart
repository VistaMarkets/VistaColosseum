import 'dart:ui' show lerpDouble;

import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';

import '../../charting/charting.dart';
import '../../core/numeric/decimal_ops.dart';
import '../../design_system/design_system.dart';
import '../../scenario/scenario.dart';
import '../calls/calls_store.dart';
import '../live/market_prices.dart';
import '../notifications/notifications_session.dart';
import '../people/trader_avatar.dart';
import '../portfolio/portfolio_mock.dart';
import '../portfolio/orders_state.dart';
import '../portfolio/position_levels.dart';
import '../portfolio/position_sheet.dart';
import '../portfolio/series_chart.dart';
import '../portfolio/trade_history.dart';
import '../profile/holdings_table.dart';
import '../profile/play_sheet.dart';
import '../profile/profile_mock.dart';
import '../profile/profile_screen.dart';
import '../profile/trader_profile.dart';
import '../settings/settings_state.dart';
import '../trade/activity_panel.dart';
import '../trade/asset_trade_screen.dart' show compactUsd;
import '../trade/caller_play_screen.dart';
import '../trade/caller_thread.dart';
import '../trade/callers_panel.dart';
import '../trade/order_ticket.dart';
import '../trade/price_alert_sheet.dart';
import '../trade/trade_mock.dart';
import '../watchlist/watchlist_state.dart';
import 'chart_sheet.dart';
import 'receipt_screens.dart';
import 'trader_market_mock.dart';

/// A trader market. The chart resizes over the panels from Figma row 04
/// (241:2638, 473:5438, 473:5583, 473:5718).
class TraderMarketScreen extends StatefulWidget {
  const TraderMarketScreen({super.key, required this.handle});

  /// Slides in as a plain page: the trader's picture doesn't fly in from
  /// the list that opened it.
  static Route<void> route(String handle) =>
      MaterialPageRoute(builder: (_) => TraderMarketScreen(handle: handle));

  final String handle;

  @override
  State<TraderMarketScreen> createState() => _TraderMarketScreenState();
}

class _TraderMarketScreenState extends State<TraderMarketScreen> {
  void _notBuilt(String what) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('$what — not in the demo yet')));
  }

  int _interval = TraderMarketMock.defaultInterval;

  /// The panel under the chart; Callers pins its callers' faces on it.
  int _panel = 0;
  static const _activityPanelIndex = 1;
  static const _callsPanelIndex = 2;

  /// Callers lists the people you follow, or everyone (as on an asset's
  /// page); the chart pins the same callers.
  bool _followingOnly = true;

  /// "1 open call", from the trader's call receipts.
  String get _openCalls {
    final n = Scenario.record(widget.handle).open;
    return '$n open call${n == 1 ? '' : 's'}';
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: DisplayPrefs.chartMode,
      builder: (context, mode, _) => _sheet(mode),
    );
  }

  bool get _fresh =>
      widget.handle == TraderMarketMock.own && !TraderMarketMock.ownHasHistory;

  Widget _sheet(PlotMode mode) => ValueListenableBuilder(
    valueListenable: Scenario.positions,
    builder: (context, positions, _) => _sheetWith(mode, positions),
  );

  Widget _sheetWith(PlotMode mode, List<PortfolioPosition> positions) {
    final period = TradeMock.periods[_interval];
    // As on an asset's page (Figma 1070:6755): on Activity, holding this
    // market, the bar is Manage position in place of Long and Short.
    final held = [
      for (final p in positions)
        if (p.detail.symbol == widget.handle) p,
    ];
    return ChartSheet(
      header: _header,
      // One price history for the market, which every interval and both
      // chart types draw, passing through its callers' entries so their
      // pins sit on it. The user's freshly listed market has no history
      // (VC-MKT-001): a flat line at its cap.
      chart: (t) => _fresh
          ? SeriesChart(
              focus: List.filled(48, TraderMarketMock.ownCapCents / 100),
              // A screen's chart, so the brand kit's line (08), not a
              // list sparkline.
              brand: true,
            )
          : ListenableBuilder(
              listenable: Listenable.merge([CallsStore.all, OrdersState.open]),
              builder: (context, _) {
                final pins = _panel == _callsPanelIndex
                    ? callerPins(
                        ticker: widget.handle,
                        posts: shownCallers(
                          widget.handle,
                          followingOnly: _followingOnly,
                        ),
                        onTap: _openPlay,
                      )
                    : const <ChartPin>[];
                // Pinch to zoom, drag to slide through the history, as on
                // an asset's chart.
                return ChartViewport(
                  resetKey: _interval,
                  candles:
                      TradeMock.pathOf(
                        widget.handle,
                        last: toPixels(MarketPrices.base(widget.handle)),
                        anchors: CallsStore.entriesOn(widget.handle),
                      ).candles(
                        period: period,
                        end: alignToPeriod(TradeMock.chartEnd, period),
                        count: ChartViewport.history,
                      ),
                  builder: (context, shown, atEnd) => PriceChart(
                    inspectable: true,
                    period: period,
                    mode: mode,
                    // A new timeframe reshapes the line, as on Portfolio.
                    morphKey: _interval,
                    candles: shown,
                    showLast: atEnd,
                    pins: atEnd
                        ? pins
                        : ChartViewport.pinsIn(pins, shown, period),
                    // Your position here (entry, take profit, stop loss,
                    // liquidation) and your orders waiting to fill, as on an
                    // asset's chart.
                    levels: chartLevelsOn(widget.handle, positions),
                  ),
                );
              },
            ),
      chartTypeAsset: mode == PlotMode.candles
          ? VistaAssets.chartTypeCandles
          : VistaAssets.chartTypeToggle,
      // Same preference as Settings › Display › Charts.
      onChartType: () => DisplayPrefs.chartMode.value = mode == PlotMode.candles
          ? PlotMode.line
          : PlotMode.candles,
      intervals: TraderMarketMock.intervals,
      defaultInterval: TraderMarketMock.defaultInterval,
      onIntervalChanged: (i) => setState(() => _interval = i),
      onPanelChanged: (i) => setState(() => _panel = i),
      onSide: (side) =>
          showKeypadOrderTicket(context, symbol: widget.handle, side: side),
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
        ChartSheetPanel('Market', _marketPanel()),
        // Your position here and your past trades, as on an asset's page;
        // the trader's own record sits under their positions (the owner's
        // call, 2026-12-05).
        ChartSheetPanel('Activity', ActivityPanel(ticker: widget.handle)),
        ChartSheetPanel('Callers', _callsPanel()),
        ChartSheetPanel('Position', _positionPanel()),
      ],
    );
  }

  void _openPlay(CallerPost p) =>
      Navigator.of(context)
          .push(CallerPlayScreen.route(p, widget.handle, fromMarket: true));

  /// The calls made on this market, as on an asset's page.
  Widget _callsPanel() => CallersPanel(
    ticker: widget.handle,
    // The market by its ticker (LUNQ): the panel is calls on the market,
    // where the header's open calls are the trader's own.
    label: TraderProfile.of(widget.handle).market?.symbol ?? widget.handle,
    followingOnly: _followingOnly,
    onFollowingOnly: (on) => setState(() => _followingOnly = on),
    traderMarket: true,
  );

  Widget _header(double t) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        VistaSpace.xs,
        2,
        VistaSpace.xs,
        lerpDouble(10, 12, t)!,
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
              TraderAvatar(handle: widget.handle, size: 32),
              const SizedBox(width: VistaSpace.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        // The name opens the trader's profile.
                        Flexible(
                          child: Semantics(
                            button: true,
                            label: '${widget.handle} profile',
                            excludeSemantics: true,
                            child: VistaPressable(
                              onTap: () =>
                                  Navigator.of(context)
                                      .push(ProfileScreen.route(widget.handle)),
                              child: Text(
                                widget.handle,
                                style: VistaType.headline,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: VistaSpace.sm),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: VistaColors.surfaceRaised,
                            borderRadius: BorderRadius.circular(VistaRadius.sm),
                          ),
                          child: Text(
                            _openCalls,
                            style: VistaType.label.copyWith(
                              color: VistaColors.textMuted,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 1),
                    Text(
                      TraderProfile.of(widget.handle).market?.symbol ??
                          'Trader market',
                      style: VistaType.caption.copyWith(
                        color: VistaColors.textSecondary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              if (!NotificationsSession.live)
                VistaIconButton(
                  asset: VistaAssets.bell,
                  semanticLabel: 'Alert me on ${widget.handle}',
                  iconSize: 26,
                  color: VistaColors.textPrimary,
                  onPressed: () => showPriceAlertSheet(context, widget.handle),
                ),
              ValueListenableBuilder(
                valueListenable: WatchlistState.traders,
                builder: (context, list, _) => VistaWatchButton(
                  watched: list.contains(widget.handle),
                  onPressed: () {
                    final added = WatchlistState.toggleTrader(widget.handle);
                    ScaffoldMessenger.of(context)
                      ..hideCurrentSnackBar()
                      ..showSnackBar(
                        SnackBar(
                          content: Text(
                            added
                                ? 'Added ${widget.handle} to Favorites'
                                : 'Removed ${widget.handle} from Favorites',
                          ),
                        ),
                      );
                  },
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: VistaSpace.gutter),
            child: ValueListenableBuilder(
              valueListenable: MarketPrices.of(widget.handle),
              builder: (context, price, _) {
                final changeText = TraderMarketMock.change24hOf(widget.handle);
                final percent = d(
                  changeText.replaceAll('%', '').replaceAll('−', '-'),
                );
                final hundred = Decimal.fromInt(100);
                final prior = divide(
                  price * hundred,
                  hundred + percent,
                  scale: 8,
                );
                final change = prior == null ? Decimal.zero : price - prior;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: VistaRollingNumber(
                            MarketPrices.formatDecimal(price),
                            style: VistaType.figures(VistaType.titleCalm),
                            tint: true,
                          ),
                        ),
                        const SizedBox(width: VistaSpace.md),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text('Market cap', style: VistaType.secondary),
                            Text(
                              TraderMarketMock.capFor(price),
                              style: VistaType.bodyDense,
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: VistaSpace.sm),
                    VistaChangeLine(
                      up: percent >= Decimal.zero,
                      amount: MarketPrices.formatDecimal(change.abs()),
                      percent: '${percent.abs().toStringAsFixed(2)}%',
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  /// What the trader holds, each with its share of their portfolio. The
  /// Position chip names the panel, so it has no title.
  /// The trader's positions, then their record under them.
  Widget _positionPanel() {
    final trader = TraderProfile.of(widget.handle);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HoldingsTable(
          holdings: trader.holdings,
          cashShare: trader.cashShare,
          onRowTap: (h) =>
              Navigator.of(context)
                  .push(CallReceiptScreen.forHolding(widget.handle, h)),
        ),
        const SizedBox(height: VistaSpace.section),
        Text('RECORD', style: VistaType.capsLabel),
        const SizedBox(height: VistaSpace.xxl),
        _recordPanel(),
      ],
    );
  }

  /// The trader's trading record (Figma 473:5438): win rate and average
  /// leverage over their closed trades, then the last three in a card.
  ///
  /// Figma also draws Max drawdown and Avg hold. Neither has data behind it
  /// (a play carries no equity curve and no hold time), so both are left out
  /// rather than invented.
  Widget _recordPanel() => ListenableBuilder(
    listenable: TradeHistory.closed,
    builder: (context, _) {
      final trades = TraderProfile.of(widget.handle).plays;
      if (trades.isEmpty) {
        return Text('No closed trades yet', style: VistaType.secondary);
      }
      final wins = trades.where((trade) => trade.inProfit).length;
      final leverage = trades.fold(0, (sum, trade) => sum + trade.leverage);
      final recent = trades.take(3).toList();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          VistaWidgetPair(
            left: VistaWidgetCard(
              label: 'Win rate',
              dense: true,
              // A rate once there are enough trades to mean anything
              // (minSettledForRate). Before that the figure is the count
              // itself, never a word where a number belongs, and the line
              // under it says when the rate starts.
              child: trades.length >= minSettledForRate
                  ? VistaWidgetFigure(
                      value: '${(100 * wins / trades.length).round()}%',
                      detail: '$wins of ${trades.length} trades',
                      dense: true,
                    )
                  : VistaWidgetFigure(
                      value: '$wins of ${trades.length}',
                      detail: 'Rate after $minSettledForRate trades',
                      dense: true,
                    ),
            ),
            right: VistaWidgetCard(
              label: 'Avg leverage',
              dense: true,
              child: VistaWidgetFigure(
                value: '${(leverage / trades.length).toStringAsFixed(1)}x',
                dense: true,
              ),
            ),
          ),
          const SizedBox(height: VistaSpace.md + VistaSpace.lg),
          // On the page, not in a card.
          Text('RECENT TRADES', style: VistaType.capsLabel),
          const SizedBox(height: VistaSpace.xxl),
          for (final (i, trade) in recent.indexed) ...[
            if (i > 0)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: VistaSpace.md),
                child: ColoredBox(
                  color: VistaColors.leader,
                  child: SizedBox(height: 1),
                ),
              ),
            _tradeRow(trade),
          ],
        ],
      );
    },
  );

  /// A closed trade under Recent trades: the ticker, its side and leverage
  /// in the side's colour, when it settled under that, and its P/L. Opens
  /// the play's sheet.
  Widget _tradeRow(ProfilePlay trade) {
    // The side in caps, the multiplier as the app writes it everywhere
    // else ("LONG 3x", not "LONG 3X").
    final side = '${trade.side.label.toUpperCase()} ${trade.leverage}x';
    final when = trade.when.toUpperCase();
    return Semantics(
      button: true,
      label: '${trade.ticker}, $side, $when, ${trade.pnl}',
      excludeSemantics: true,
      child: VistaPressable(
        scale: 0.98,
        onTap: () => showPlaySheet(context, trade),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    trade.ticker,
                    style: VistaType.bodyDense.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: VistaSpace.xxs),
                  Text(
                    side,
                    style: VistaType.monoTag.copyWith(color: trade.side.color),
                  ),
                  const SizedBox(height: VistaSpace.xxs),
                  Text(
                    when,
                    style: VistaType.monoLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: VistaSpace.lg),
            Text(
              trade.pnl,
              style: VistaType.figures(VistaType.bodyDense).copyWith(
                fontWeight: FontWeight.w700,
                color: trade.inProfit ? VistaColors.long : VistaColors.short,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _marketPanel() {
    final vault = TraderMarketMock.vaultOf(widget.handle);
    final daily = (vault.decay * 100).toStringAsFixed(2);
    Widget metric(String title, String value, {String? unit, String? detail}) =>
        VistaWidgetCard(
          label: title,
          child: VistaWidgetFigure(value: value, unit: unit, detail: detail),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        VistaWidgetPair(
          left: metric(
            'Daily fee to hold',
            '$daily%',
            unit: '/ day',
            detail: 'Longs and shorts both pay',
          ),
          right: metric('Open interest', compactUsd(vault.openInterest)),
        ),
        const SizedBox(height: VistaSpace.xl),
        VistaWidgetPair(
          left: metric(
            'Market backing',
            compactUsd(vault.backing),
            detail: 'Held in the market vault',
          ),
          right: metric(
            TraderMarketMock.tradesToday.$1,
            TraderMarketMock.tradesToday.$2,
          ),
        ),
      ],
    );
  }
}
