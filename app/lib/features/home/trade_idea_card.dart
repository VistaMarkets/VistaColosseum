import 'dart:async';

import 'package:decimal/decimal.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../moderation/moderation_menu.dart';
import '../../api/repositories.dart';
import '../../charting/charting.dart';
import '../assets/assets_repository.dart';
import '../../scenario/scenario.dart';
import '../calls/call_records.dart';
import '../calls/calls_store.dart';
import '../settings/settings_state.dart';
import '../trade/caller_thread.dart' show CallerFace;
import '../trade/trade_mock.dart';
import '../../core/numeric/decimal_ops.dart';
import '../../design_system/design_system.dart';
import '../live/live_feed.dart';
import '../live/market_prices.dart';
import '../share/share_actions.dart';
import 'mock_trade_idea.dart';
import 'replay_timeline.dart';
import 'signal_replay_chart.dart';

/// Full-height feed card, as Figma's "Call card · rebuild" draws it (home
/// page 424:11509): the caller strip, the call's own words, the market with
/// its move since the call, the chart edge to edge, then Details and the
/// call's side. Fills whatever height it is given.
///
/// Rebuilt 2026-11-19 (redesign R2). The owner chose Figma's card over the
/// old one, so two things left it: the social rail (like, "n in", share) and
/// the live-fills bubbles over the chart. Neither is in the frame. The Follow
/// chip and the caller's market cap left the caller row for the same reason.
///
/// While the chart replays, the "% since call" follows the chart's tip, then
/// lands on the live move.
class TradeIdeaCard extends StatefulWidget {
  const TradeIdeaCard({
    super.key,
    required this.idea,
    this.active = true,
    this.onDetails,
    this.onTrade,
    this.onCaller,
  });

  final TradeIdea idea;

  /// Whether this card is the one settled on screen; drives the chart replay.
  final bool active;
  final VoidCallback? onDetails;
  final VoidCallback? onTrade;

  /// Opens the caller's profile (the caller strip).
  final VoidCallback? onCaller;

  @override
  State<TradeIdeaCard> createState() => _TradeIdeaCardState();
}

class _TradeIdeaCardState extends State<TradeIdeaCard> {
  final _frame = ValueNotifier(const ReplayFrame());

  TradeIdea get idea => widget.idea;

  /// Where the chart stands on its timeframe ladder ([_rungs]): 0 is the
  /// call's replay, then each of [MacroChart.spans]. A tap goes from the
  /// replay out to the month and back; a thumb sliding across steps one
  /// rung at a time (owner, 2026-12-02). Nothing else on the card moves.
  int _rung = 0;

  bool get _macro => _rung > 0;

  /// The history chart's span: the rung on screen, or the last one shown
  /// while the history fades back out to the replay.
  int _span = MacroChart.opening;

  /// Once shown, the history chart stays built, so going back and forth
  /// doesn't reload it.
  bool _macroBuilt = false;

  /// Each chart's shape as last drawn, and the shape each grows out of
  /// when the ladder crosses between them: the replay and the history
  /// reshape into each other as one timeframe does into the next.
  final _replayProbe = ChartShapeProbe();
  final _macroProbe = ChartShapeProbe();
  ChartShape? _replayFrom;
  ChartShape? _macroFrom;

  /// How far the thumb has slid since the last step.
  double _slid = 0;

  /// Whether the ladder is up: only while a thumb slides across the chart
  /// and for [_ladderLinger] after it lifts, so the chart has its corner
  /// back the rest of the time (owner, 2026-12-03).
  bool _ladder = false;
  Timer? _ladderHide;

  /// How long the ladder stays after the thumb lifts: long enough to read
  /// which rung it landed on.
  static const _ladderLinger = Duration(milliseconds: 1200);

  void _slideStart(DragStartDetails _) {
    _slid = 0;
    _ladderHide?.cancel();
    if (!_ladder) setState(() => _ladder = true);
  }

  void _slideEnd([Object? _]) {
    _ladderHide?.cancel();
    _ladderHide = Timer(_ladderLinger, () {
      if (mounted) setState(() => _ladder = false);
    });
  }

  /// The rung a tap opens: the month.
  static const _opening = MacroChart.opening + 1;

  /// The ladder over the chart: the replay, then every history span.
  static final _rungs = [
    (label: 'CALL', said: 'since the call'),
    for (final s in MacroChart.spans) (label: s.label, said: s.said),
  ];

  void _goTo(int rung) {
    final next = rung.clamp(0, _rungs.length - 1);
    if (next == _rung) return;
    HapticFeedback.selectionClick();
    setState(() {
      // Crossing between the replay and the history: the arriving chart
      // grows out of the one on screen.
      if (_rung == 0) _macroFrom = _replayProbe.shape;
      if (next == 0) _replayFrom = _macroProbe.shape;
      _rung = next;
      if (next > 0) {
        _span = next - 1;
        _macroBuilt = true;
      }
    });
  }

  void _toggle() => _goTo(_macro ? 0 : _opening);

  /// A slide left steps out to a longer timeframe, a slide right back in,
  /// down to the replay.
  void _slide(DragUpdateDetails d) {
    _slid += d.primaryDelta ?? 0;
    while (_slid.abs() >= MacroChart.stepDistance) {
      final left = _slid < 0;
      _slid += left ? MacroChart.stepDistance : -MacroChart.stepDistance;
      _goTo(_rung + (left ? 1 : -1));
    }
  }

  @override
  void didUpdateWidget(TradeIdeaCard old) {
    super.didUpdateWidget(old);
    // Swiped away: the card is back on its replay when it returns.
    if (old.active && !widget.active) {
      _rung = 0;
      _ladderHide?.cancel();
      _ladder = false;
    }
  }

  @override
  void dispose() {
    _ladderHide?.cancel();
    _frame.dispose();
    super.dispose();
  }

  /// "Now" for the replay's time strip: the demo's clock, which its
  /// history charts and caller pins keep, or the real one when live.
  DateTime get _now =>
      Repositories.assetsLive ? DateTime.now() : TradeMock.chartEnd;

  @override
  Widget build(BuildContext context) {
    final onTrade = widget.onTrade;
    final replay = RepaintBoundary(
      // The replay repaints every frame; keep that to the chart.
      child: SignalReplayChart(
        active: widget.active,
        frame: _frame,
        // The same live price as the market row, so both show one
        // number. A caller who has sold holds at their exit instead.
        livePrice: idea.exitPrice == null
            ? MarketPrices.pixelsOf(idea.ticker)
            : null,
        script: idea.script,
        // The caller's avatar where they bought (green) and, once
        // they've sold, where they sold (red).
        caller: idea.callerHandle,
        axis: true,
        morphFrom: _replayFrom,
        probe: _replayProbe,
        // From the call to now, on the clock the history charts keep, so
        // the replay's times agree with theirs.
        start: _now.subtract(
          Duration(minutes: CallsStore.minutesAgo(idea.age)),
        ),
        end: _now,
        closedLabel: switch (idea.exitPrice) {
          final exit? =>
            'Closed ${formatUsdDecimal(exit, decimals: MarketPrices.decimalsOf(idea.callPrice))}',
          null => null,
        },
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CallerStrip(
          idea: idea,
          onCaller: widget.onCaller,
          // Known only once they've sold.
          status: idea.exitPrice == null ? null : 'Closed',
        ),
        const SizedBox(height: VistaSpace.xl),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: VistaSpace.gutter),
          child: Text(
            idea.question,
            // Figma: 17 Medium, Paper. A sentence in the caller's words, so
            // not the bold headline it used to be.
            style: VistaType.headline.copyWith(fontWeight: FontWeight.w500),
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(height: VistaSpace.lg),
        _MarketRow(idea: idea, frame: _frame),
        const SizedBox(height: VistaSpace.md),
        Expanded(
          child: MacroChart.offered(idea)
              ? Semantics(
                  button: true,
                  label: _macro
                      ? 'Back to the call'
                      : 'Show the market\'s history',
                  value: _rungs[_rung].said,
                  increasedValue: _rung < _rungs.length - 1
                      ? _rungs[_rung + 1].said
                      : null,
                  decreasedValue: _rung > 0 ? _rungs[_rung - 1].said : null,
                  onIncrease: _rung < _rungs.length - 1
                      ? () => _goTo(_rung + 1)
                      : null,
                  onDecrease: _rung > 0 ? () => _goTo(_rung - 1) : null,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _toggle,
                    onHorizontalDragStart: _slideStart,
                    onHorizontalDragUpdate: _slide,
                    onHorizontalDragEnd: _slideEnd,
                    onHorizontalDragCancel: _slideEnd,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        _Shown(on: !_macro, child: replay),
                        if (_macroBuilt)
                          _Shown(
                            on: _macro,
                            child: ExcludeSemantics(
                              child: MacroChart(
                                idea: idea,
                                span: _span,
                                morphFrom: _macroFrom,
                                probe: _macroProbe,
                              ),
                            ),
                          ),
                        // Over the chart's top-left corner, only while
                        // a thumb slides: the rung it is on, lit.
                        Positioned(
                          left: VistaSpace.gutter,
                          top: 0,
                          child: IgnorePointer(
                            child: AnimatedOpacity(
                              opacity: _ladder ? 1 : 0,
                              duration: VistaMotion.state,
                              curve: _ladder
                                  ? VistaMotion.enter
                                  : VistaMotion.exit,
                              child: _Rungs(
                                labels: [for (final r in _rungs) r.label],
                                lit: _rung,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : replay,
        ),
        const SizedBox(height: VistaSpace.xl),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: VistaSpace.gutter),
          child: Row(
            children: [
              Expanded(
                child: VistaPillButton(
                  label: 'Details',
                  onPressed: widget.onDetails,
                ),
              ),
              const SizedBox(width: VistaSpace.xl),
              Expanded(
                child: VistaPillButton(
                  label: idea.side.label,
                  variant: idea.side == TradeSide.long
                      ? VistaPillVariant.long
                      : VistaPillVariant.short,
                  onPressed: onTrade,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: VistaSpace.xs),
      ],
    );
  }
}

/// Who made the call, on a surface strip inset from the screen's edge
/// (Figma: 386 × 50, 8 from each side, radius 16): their initial, handle and
/// how long ago, the entry price and their record under it, then the side as a ledger tag and
/// the overflow menu. The whole strip opens the caller.
///
/// Figma's sub-line reads "Entry $2,801.10 / Holding" on the feed and
/// "/ Closed" on a settled call. [status] is that second half, given only
/// when it is known: the feed doesn't know whether the caller still holds,
/// and the plan's rule is a hidden field, never a guessed one.
class CallerStrip extends StatelessWidget {
  const CallerStrip({
    super.key,
    required this.idea,
    this.onCaller,
    this.status,
    this.showMore = true,
  });

  final TradeIdea idea;
  final VoidCallback? onCaller;
  final String? status;

  /// The ••• menu (Share, Report, Block). Off for your own draft, which
  /// has nothing to share or report yet.
  final bool showMore;

  /// Figma's strip: 50 tall, 8 in from the screen, corners of 16.
  static const _height = 50.0;
  static const _inset = VistaSpace.md;
  static const _radius = 16.0;
  static const _avatar = 34.0;

  @override
  Widget build(BuildContext context) {
    final places = MarketPrices.decimalsOf(idea.callPrice);
    // Rebuilds as calls settle, so the line never lags the record.
    return ValueListenableBuilder(
      valueListenable: Scenario.callReceipts,
      builder: (context, _, _) =>
          _strip(context, places, callerRecordLine(idea.callerHandle)),
    );
  }

  Widget _strip(BuildContext context, int places, String record) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: _inset),
      child: Container(
        constraints: const BoxConstraints(minHeight: _height),
        padding: const EdgeInsets.symmetric(
          horizontal: VistaSpace.lg,
          vertical: VistaSpace.sm,
        ),
        decoration: BoxDecoration(
          color: VistaColors.surface,
          borderRadius: BorderRadius.circular(_radius),
        ),
        child: Row(
          children: [
            Expanded(
              child: Semantics(
                button: onCaller != null,
                label: '${idea.callerHandle}, $record, called ${idea.age} ago',
                excludeSemantics: true,
                child: VistaPressable(
                  onTap: onCaller,
                  child: Row(
                    children: [
                      _Initial(idea.callerHandle, size: _avatar),
                      const SizedBox(width: VistaSpace.lg),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    idea.callerHandle,
                                    style: VistaType.bodyDense,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                const SizedBox(width: VistaSpace.sm),
                                Text(idea.age, style: VistaType.secondary),
                              ],
                            ),
                            const SizedBox(height: VistaSpace.xxs),
                            Text(
                              'Entry ${formatUsdDecimal(idea.callPrice, decimals: places)}'
                              '${status == null ? '' : ' / $status'}',
                              style: VistaType.figures(VistaType.secondary),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            // Not in Figma: the caller's record, so the
                            // reason to trust the call sits beside the
                            // button that acts on it, not a tap away.
                            Text(
                              record,
                              style: VistaType.figures(VistaType.secondary),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: VistaSpace.md),
            // Figma: Geist Mono Medium 10.5, tracked 6%, in the side's
            // colour, no outline.
            Text(
              idea.side.label.toUpperCase(),
              style: VistaType.monoLabel.copyWith(
                fontWeight: FontWeight.w500,
                color: idea.side.color,
              ),
            ),
            // Share sits first in this menu now the side rail is gone.
            if (showMore)
              ModerationMoreButton(
                handle: idea.callerHandle,
                what: 'call',
                onShare: () => shareCall(context, idea),
              ),
          ],
        ),
      ),
    );
  }
}

/// The caller's initial in a raised circle (Figma: 34, "K" 15 Bold). The
/// feed has no caller photos yet, and a letter says more than a blank disc.
class _Initial extends StatelessWidget {
  const _Initial(this.handle, {required this.size});

  final String handle;
  final double size;

  @override
  Widget build(BuildContext context) {
    final letter = handle.isEmpty ? '?' : handle.characters.first.toUpperCase();
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        color: VistaColors.surfaceRaised,
        shape: BoxShape.circle,
      ),
      child: Text(
        letter,
        style: VistaType.bodyDense.copyWith(fontWeight: FontWeight.w700),
      ),
    );
  }
}

/// The market's one live price, shared by the market row, the chart and
/// every other screen showing this market.
ValueListenable<Decimal> _livePrice(TradeIdea idea) =>
    MarketPrices.of(idea.ticker);

/// The market and what it has done since the call (Figma "Market", 402 ×
/// 48): coin, ticker and "Entry … / Now …" on the left; the move since the
/// call as the screen's one hero number on the right, over "since call".
///
/// During the replay the move follows the chart's tip from the call price
/// and the caption reads "replaying"; then the live move takes over, stamps
/// in (a size up with a glow, settling), and keeps following the live price.
class _MarketRow extends StatelessWidget {
  const _MarketRow({required this.idea, required this.frame});

  final TradeIdea idea;
  final ValueNotifier<ReplayFrame> frame;

  @override
  Widget build(BuildContext context) {
    final places = MarketPrices.decimalsOf(idea.price);
    final entry = formatUsdDecimal(idea.callPrice, decimals: places);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: VistaSpace.gutter),
      child: Row(
        children: [
          VistaIcon(idea.coinAsset, size: VistaSize.avatar),
          const SizedBox(width: VistaSpace.lg),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(idea.ticker, style: VistaType.headline),
                const SizedBox(height: VistaSpace.xxs),
                ValueListenableBuilder(
                  valueListenable: _livePrice(idea),
                  // Both prices matter, so the line shrinks to fit rather
                  // than cutting the second off: fixed-width digits make it
                  // a few points wider than Figma's at 402. Once the caller
                  // has sold, "Now" becomes their "Exit".
                  builder: (context, live, _) => FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      switch (idea.exitPrice) {
                        final exit? =>
                          'Entry $entry / Exit '
                              '${formatUsdDecimal(exit, decimals: places)}',
                        null =>
                          'Entry $entry / Now '
                              '${formatUsdDecimal(live, decimals: places)}',
                      },
                      style: VistaType.figures(VistaType.secondary),
                      maxLines: 1,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: VistaSpace.md),
          ValueListenableBuilder(
            valueListenable: frame,
            builder: (context, f, _) => _Move(idea: idea, frame: f),
          ),
        ],
      ),
    );
  }
}

/// "+5.97%" over "since call": the move your way, Figma's 28 Heavy (Bold
/// here, as Open Runde has no Heavy), in the direction colour.
class _Move extends StatelessWidget {
  const _Move({required this.idea, required this.frame});

  final TradeIdea idea;
  final ReplayFrame frame;

  static String _pct(Decimal pct) => signedPctOf(pct, dp: 2);

  /// Figma's caption: 11.5 Medium, secondary.
  static final _caption = VistaType.secondarySmall;

  Widget _column(String figure, Color colour, String caption, {Shadow? glow}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          figure,
          style: VistaType.heroDense.copyWith(
            color: colour,
            shadows: glow == null ? null : [glow],
          ),
        ),
        Text(caption, style: _caption),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (frame.replaying) {
      // The replay's tip: the call price plus the share of the move played
      // so far, which is the one animated double and enters at four places.
      final call = idea.callPrice;
      final end = idea.exitPrice ?? idea.price;
      final price =
          call + (end - call) * quantize(frame.priceFraction, scale: 4);
      final pct = idea.movePct(price);
      return _column(
        _pct(pct),
        pct >= Decimal.zero ? VistaColors.long : VistaColors.short,
        'replaying ${idea.age}',
      );
    }

    // The stamp: the final figure lands a size up with a glow, then settles.
    final f = frame.finale;
    final stamping = f > 0 && f < 1;
    final settle = Curves.easeOutBack.transform(f);
    // A caller who has sold: the move is entry to exit, and it stays put.
    if (idea.exitPrice case final exit?) {
      final pct = idea.movePct(exit);
      final colour = pct >= Decimal.zero ? VistaColors.long : VistaColors.short;
      return Transform.scale(
        scale: stamping ? 1.3 - 0.3 * settle : 1,
        alignment: Alignment.centerRight,
        child: _column(
          _pct(pct),
          colour,
          'entry to exit',
          glow: stamping
              ? Shadow(color: colour.withValues(alpha: 1 - f), blurRadius: 12)
              : null,
        ),
      );
    }
    return Transform.scale(
      scale: stamping ? 1.3 - 0.3 * settle : 1,
      alignment: Alignment.centerRight,
      child: ValueListenableBuilder(
        valueListenable: _livePrice(idea),
        builder: (context, live, _) {
          final pct = idea.movePct(live);
          final colour = pct >= Decimal.zero
              ? VistaColors.long
              : VistaColors.short;
          return _column(
            _pct(pct),
            colour,
            'since call',
            glow: stamping
                ? Shadow(color: colour.withValues(alpha: 1 - f), blurRadius: 12)
                : null,
          );
        },
      ),
    );
  }
}

/// The call in the bigger picture: [idea]'s market over the last [days]
/// days, a daily candle each, with the caller's face pinned where they
/// entered. The same history the market's trade page draws (its 1D
/// chart, through [Repositories.assets]), so the two agree.
class MacroChart extends StatefulWidget {
  const MacroChart({
    super.key,
    required this.idea,
    this.span = opening,
    this.morphFrom,
    this.probe,
  });

  final TradeIdea idea;

  /// The replay's shape to grow out of, as one timeframe grows out of the
  /// last ([PriceChart.morphFrom]).
  final ChartShape? morphFrom;

  /// Where the chart leaves the shape it draws, for the replay to grow
  /// out of on the way back.
  final ChartShapeProbe? probe;

  /// Index into [spans].
  final int span;

  /// The timeframes a thumb slides through, shortest first: each one's
  /// candle is sized so the span reads at a phone's width (24 to 52
  /// candles), and every one samples the same price history as the trade
  /// page's chart, so the caller's entry sits on all of them.
  static const spans = [
    (
      label: '1D',
      said: 'past day',
      granularity: CandleGranularity.h1,
      count: 24,
    ),
    (
      label: '1W',
      said: 'past week',
      granularity: CandleGranularity.h4,
      count: 42,
    ),
    (
      label: '1M',
      said: 'past month',
      granularity: CandleGranularity.d1,
      count: 30,
    ),
    (
      label: '3M',
      said: 'past 3 months',
      granularity: CandleGranularity.d3,
      count: 30,
    ),
    (
      label: '1Y',
      said: 'past year',
      granularity: CandleGranularity.w1,
      count: 52,
    ),
  ];

  /// A tap opens on the month: long enough to show the trend the call sits
  /// in, short enough that each day's candle still reads.
  static const opening = 2;

  /// How far a thumb slides for one step along [spans]: about a fingertip,
  /// so a deliberate slide moves one and a long one runs the ladder.
  static const stepDistance = 40.0;

  /// Only where the history is there to draw: the demo's price path. A live
  /// chart needs the call's venue, which a feed card doesn't carry yet, and
  /// a market with no price has no history.
  static bool offered(TradeIdea idea) =>
      !Repositories.assetsLive && MarketPrices.base(idea.ticker) > Decimal.zero;

  @override
  State<MacroChart> createState() => _MacroChartState();
}

class _MacroChartState extends State<MacroChart> {
  /// Each span's candles, fetched once.
  final _candles = <int, Future<List<Candle>>>{};

  Future<List<Candle>> _of(int span) => _candles.putIfAbsent(span, () {
    final s = MacroChart.spans[span];
    return Repositories.assets.latestCandles(
      widget.idea.ticker,
      s.granularity,
      count: s.count,
    );
  });

  /// The caller's face at a price and time on the history, ringed as the
  /// replay rings it: green where they bought, red where they sold. On a
  /// timeframe that starts after it, the face waits at the left edge at
  /// its price, dimmed, with a chevron saying it is further back.
  ChartPin _mark(double price, DateTime time, Color ring) {
    final face = CallerFace(
      handle: widget.idea.callerHandle,
      side: widget.idea.side,
      size: _face,
      ring: true,
      ringColor: ring,
    );
    return ChartPin(
      price: price,
      time: time,
      size: _face,
      child: face,
      beforeWindow: Row(
        children: [
          Text(
            '‹',
            style: VistaType.labelStrong.copyWith(
              height: 1,
              color: VistaColors.textMuted,
            ),
            textScaler: TextScaler.noScaling,
          ),
          Expanded(
            child: Opacity(opacity: 0.6, child: FittedBox(child: face)),
          ),
        ],
      ),
    );
  }

  /// A pinned face, across: a step under the market pages' 28, for the
  /// card's smaller chart.
  static const double _face = 24;

  @override
  Widget build(BuildContext context) {
    final idea = widget.idea;
    final span = MacroChart.spans[widget.span];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: FutureBuilder(
            future: _of(widget.span),
            builder: (context, snap) => switch (snap) {
              AsyncSnapshot(:final data?) when data.isNotEmpty =>
                // Candles or a line, as Settings › Display has it: the same
                // as the replay beside it, so the two reshape like for like.
                ValueListenableBuilder(
                  valueListenable: DisplayPrefs.chartMode,
                  builder: (context, mode, _) => PriceChart(
                    mode: mode,
                    candles: data,
                    period: span.granularity.period,
                    // A new span reshapes out of the one on screen.
                    morphKey: widget.span,
                    morphFrom: widget.morphFrom,
                    probe: widget.probe,
                    pins: [
                      _mark(
                        toPixels(idea.callPrice),
                        CallsStore.entryTime(idea.age),
                        VistaColors.long,
                      ),
                      if ((idea.exitPrice, idea.exitTime) case (
                        final price?,
                        final time?,
                      ))
                        _mark(toPixels(price), time, VistaColors.short),
                    ],
                  ),
                ),
              AsyncSnapshot(hasError: true) ||
              AsyncSnapshot(data: _?) => Center(
                child: Text(
                  'The longer history isn\'t available',
                  style: VistaType.secondary,
                ),
              ),
              _ => const SizedBox.shrink(),
            },
          ),
        ),
      ],
    );
  }
}

/// The chart's timeframe ladder: every rung, the one on screen lit, so the
/// ladder a slide moves along is in view while the thumb moves. It floats
/// over the chart's top-left corner, where reading starts and away from the
/// "% since call" figure, which a lit rung under it would seem to caption
/// (owner, 2026-12-03).
class _Rungs extends StatelessWidget {
  const _Rungs({required this.labels, required this.lit});

  final List<String> labels;
  final int lit;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: DecoratedBox(
      // Floats over the candles, so it carries its own backing.
      decoration: BoxDecoration(
        color: VistaColors.surfaceOverlay,
        borderRadius: BorderRadius.circular(VistaRadius.pill),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: VistaSpace.md,
          vertical: VistaSpace.xs,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (i, label) in labels.indexed) ...[
              if (i > 0) const SizedBox(width: VistaSpace.md),
              AnimatedDefaultTextStyle(
                duration: VistaMotion.state,
                style: VistaType.monoLabel.copyWith(
                  color: i == lit
                      ? VistaColors.textPrimary
                      : VistaColors.textMuted.withValues(alpha: 0.5),
                ),
                child: Text(label),
              ),
            ],
          ],
        ),
      ),
    ),
  );
}

/// One of the card's two charts, the replay or the history: the other is
/// kept built but hidden, so each keeps its place. The switch itself is
/// the arriving chart reshaping out of the leaving one ([ChartShape]), as a
/// timeframe change is; there is no fade between them.
class _Shown extends StatelessWidget {
  const _Shown({required this.on, required this.child});

  final bool on;
  final Widget child;

  @override
  Widget build(BuildContext context) => Visibility(
    visible: on,
    maintainState: true,
    maintainAnimation: true,
    maintainSize: true,
    child: child,
  );
}
