import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../api/repositories.dart';
import '../../charting/charting.dart';
import '../../core/numeric/decimal_ops.dart';
import '../../design_system/design_system.dart';
import '../assets/assets_repository.dart';
import '../live/market_prices.dart';
import '../live/prices_repository.dart';
import '../live/venues.dart';
import 'trade_mock.dart';

/// An asset's live price chart (Figma "TradeChart"). Its history comes from
/// [Repositories.assets]: in the demo, BTC on 15m is the design's candles
/// and everything else generated history ending at the quoted price, and the
/// newest candle follows the header's price feed. With the Gateway: [venue]'s
/// stored candles, re-read when the page's [settledEdge] moves, and only a
/// candle still open follows that venue's quote.
class CandleChart extends StatefulWidget {
  const CandleChart({
    super.key,
    required this.ticker,
    required this.price,
    required this.interval,
    this.mode = PlotMode.candles,
    this.pins = const [],
    this.levels = const [],
    this.venue,
    this.settledEdge,
    this.noRecentData = false,
    this.unavailable = false,
    this.missing = false,
  });

  final String ticker;

  /// Pinned on the chart (the callers' faces while Callers is open).
  final List<ChartPin> pins;

  /// Your position's prices, ruled across the chart.
  final List<ChartLevel> levels;

  /// Quoted price, the base for the live feed.
  final double price;

  /// Index into [TradeMock.intervals] (any of its 14 timeframes).
  final int interval;
  final PlotMode mode;

  /// With the Gateway: the page's chosen venue and the settled edge of its
  /// last detail. Nothing is read until both are there.
  final String? venue;
  final DateTime? settledEdge;

  /// With the Gateway: the venue's newest candle is well behind the edge.
  final bool noRecentData;

  /// With the Gateway: the page's own read failed, so the chart can't be
  /// brought up to date.
  final bool unavailable;

  /// The page's detail read said this market isn't there.
  final bool missing;

  @override
  State<CandleChart> createState() => _CandleChartState();
}

class _CandleChartState extends State<CandleChart> {
  /// Null while loading, with no history, and when none could be loaded.
  LiveCandles? _live;

  /// The last read failed. Candles already drawn stay, unless it said the
  /// market is missing.
  bool _failed = false;

  /// The last read said this market isn't there.
  bool _missing = false;

  /// The Gateway answered with no candles for the range.
  bool _empty = false;

  /// The timeframe [_live] holds. A new timeframe keeps the old line up
  /// until its candles arrive, so the line can reshape into them.
  int? _liveInterval;

  /// Counts loads so a slow answer for an old ticker or interval is dropped.
  int _load = 0;
  bool _inInit = true;

  @override
  void initState() {
    super.initState();
    _fetch();
    _inInit = false;
  }

  bool get _gateway => Repositories.assetsLive;

  void _fetch() {
    final load = ++_load;
    final granularity = CandleGranularity.ofInterval(widget.interval);
    if (_gateway && (widget.venue == null || widget.settledEdge == null)) {
      return;
    }
    // The demo answers synchronously, so its chart is drawn on the first
    // frame; the Gateway's arrives a moment later.
    Repositories.assets
        .latestCandles(
          widget.ticker,
          granularity,
          // More than the chart opens on, to slide back through.
          count: ChartViewport.history,
          venue: widget.venue,
          settledEdge: widget.settledEdge,
        )
        .then(
          (seed) => _show(load, seed, granularity.period),
          onError: (Object e) {
            debugPrint('CandleChart ${widget.ticker}: $e');
            _fail(load, missing: isMissingMarket(e));
          },
        );
  }

  void _apply(VoidCallback change) => _inInit ? change() : setState(change);

  void _show(int load, List<Candle> seed, Duration period) {
    if (!mounted || load != _load) return;
    final interval = widget.interval;
    _apply(() {
      _live?.dispose();
      _liveInterval = interval;
      _failed = false;
      _missing = false;
      _empty = seed.isEmpty;
      _live = seed.isEmpty ? null : _series(seed, period);
    });
  }

  void _fail(int load, {required bool missing}) {
    if (!mounted || load != _load) return;
    _apply(() {
      _failed = true;
      _missing = missing;
      // Kept for a reshape only: another timeframe's candles never stand in
      // for this one's. A missing market's are dropped, so a relisted one
      // starts from its next read, not from them.
      if (missing || _liveInterval != widget.interval) {
        _live?.dispose();
        _live = null;
        _liveInterval = null;
      }
    });
  }

  LiveCandles _series(List<Candle> seed, Duration period) => _gateway
      ? LiveCandles.settled(
          seed: seed,
          period: period,
          quote: _TimedQuote(VenueQuotes.of(widget.ticker, widget.venue!)),
        )
      : LiveCandles(
          seed: seed,
          period: period,
          // The market's one live price, shared with every other screen.
          price: MarketPrices.pixelsOf(widget.ticker),
        );

  @override
  void didUpdateWidget(CandleChart old) {
    super.didUpdateWidget(old);
    if (old.ticker != widget.ticker || old.venue != widget.venue) {
      _live?.dispose();
      _live = null;
      _failed = false;
      _missing = false;
      _empty = false;
      _fetch();
    } else if (!old.missing && widget.missing) {
      // Unlisted: its candles go, and so does a read still out.
      _live?.dispose();
      _live = null;
      _liveInterval = null;
      if (old.settledEdge != widget.settledEdge ||
          old.interval != widget.interval) {
        _fetch();
      } else {
        _load++;
      }
    } else if (old.missing && !widget.missing) {
      // Listed again: nothing read while it was missing is drawn; it starts
      // from a read made now, whatever the edge.
      _live?.dispose();
      _live = null;
      _liveInterval = null;
      _failed = false;
      _missing = false;
      _empty = false;
      _fetch();
    } else if (old.settledEdge != widget.settledEdge) {
      // The page's minute re-read: what is drawn stays until this answers.
      _fetch();
    } else if (old.interval != widget.interval) {
      _fetch();
    }
  }

  @override
  void dispose() {
    _live?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final style = VistaType.meta.copyWith(color: VistaColors.textMuted);
    final missing = _missing || widget.missing;
    final failed = _failed || widget.unavailable;
    // An unlisted market draws none of its old candles: it has no price.
    final live = missing ? null : _live;
    if (live == null) {
      // Loading draws nothing; anything else says so rather than drawing
      // made-up history.
      final message = missing
          ? 'Market not listed'
          : failed
          ? 'Chart unavailable'
          : _empty
          ? (widget.noRecentData ? 'No recent data' : 'No history yet')
          : null;
      // Loading: Figma's "Skeleton / Chart block" (done 501:5949), inset
      // 16 at the sides and 5 top and bottom.
      return message == null
          ? const VistaSkeleton(
              label: 'Loading chart',
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  VistaSpace.gutter,
                  5,
                  VistaSpace.gutter,
                  5,
                ),
                child: SizedBox.expand(child: VistaSkeletonChart()),
              ),
            )
          : Center(child: Text(message, style: style));
    }
    final chart = ListenableBuilder(
      listenable: Listenable.merge([live, PriceFeedHealth.polls]),
      // Pinch to zoom, drag to slide through the history; a new market or
      // timeframe opens on the newest candles again.
      builder: (context, _) => ChartViewport(
        candles: live.candles,
        resetKey: (widget.ticker, widget.venue, _liveInterval),
        builder: (context, shown, atEnd) => PriceChart(
          inspectable: true,
          candles: shown,
          revision: live.revision,
          period: live.period,
          mode: widget.mode,
          pins: atEnd
              ? widget.pins
              : ChartViewport.pinsIn(widget.pins, shown, live.period),
          levels: widget.levels,
          placeByTime: _gateway,
          // A new timeframe reshapes the line, as on Portfolio.
          morphKey: _liveInterval,
          // Candles that can't be brought up to date stay, with no last
          // close marked as the price. The same goes while prices are
          // unavailable, and while the newest candle is slid out of view.
          showLast:
              atEnd && !(_gateway && (failed || PriceFeedHealth.unavailable)),
        ),
      ),
    );
    if (!_gateway) return chart;
    final notice = failed
        ? 'Chart unavailable'
        : widget.noRecentData
        ? 'No recent data'
        : null;
    // A settled bucket with fewer minutes than it covers. The open bucket is
    // short by nature, so it doesn't count.
    final partial = live.candles.any(
      (k) =>
          k.complete &&
          k.minuteCount != null &&
          k.minuteCount! < live.period.inMinutes,
    );
    // Above the plot, so it never covers a candle.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            VistaSpace.gutter,
            VistaSpace.sm,
            VistaSpace.gutter,
            VistaSpace.xs,
          ),
          child: Wrap(
            spacing: VistaSpace.md,
            children: [
              Text(Venues.label(widget.venue!), style: style),
              if (notice != null) Text(notice, style: style),
              if (partial) Text('Some candles are partial', style: style),
            ],
          ),
        ),
        Expanded(child: chart),
      ],
    );
  }
}

/// A venue's quote as a chart reads it: drawn, and printed on the price tag.
class _TimedQuote implements ValueListenable<TimedPrice?> {
  _TimedQuote(this._quote);

  final ValueListenable<AssetPrice?> _quote;

  @override
  TimedPrice? get value {
    final q = _quote.value;
    return q == null
        ? null
        : (price: toPixels(q.price.value), exact: q.price.value, at: q.at);
  }

  @override
  void addListener(VoidCallback listener) => _quote.addListener(listener);

  @override
  void removeListener(VoidCallback listener) => _quote.removeListener(listener);
}
