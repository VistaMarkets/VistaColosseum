import 'portfolio_session.dart';

import 'package:decimal/decimal.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';

import '../../charting/dot_matrix_chart.dart';
import '../../core/numeric/decimal_ops.dart';
import '../../design_system/design_system.dart';
import '../../scenario/scenario.dart';
import '../live/live_feed.dart';
import '../market/market_mock.dart';
import 'portfolio_mock.dart';
import 'series_chart.dart';

/// "My portfolio" number and chart, swipeable to the user's own market cap.
///
/// A horizontal drag on the numbers or the chart moves between the two pages;
/// letting go settles on whichever is nearer (or the one flung towards). The
/// numbers slide and crossfade and the chart crossfades from the portfolio
/// line in focus to the market line in focus, following the finger.
///
/// Figma: portfolio page 174:110; market page and mid-swipe from the
/// "Swipe numbers" storyboard (160:110 → 160:146 → 160:180).
///
/// The chart is drawn from the data: the balance over the chosen [span]
/// ending at the live balance, and the user's own cap
/// (`Scenario.ownCapCents`) over the same span. Each
/// page puts its own line in focus with the other muted behind it, and the
/// change under the number is measured over that span. Simulated history.
class PortfolioPager extends StatefulWidget {
  const PortfolioPager({
    super.key,
    this.hasMarket = true,
    this.ticker = 'MAYA',
    this.span = PortfolioMock.defaultSpan,
  });

  /// Index into [PortfolioMock.spans]: the window the chart and the change
  /// cover.
  final int span;

  /// Without a market there is no market-cap page: the pager stays on the
  /// portfolio and ignores swipes.
  final bool hasMarket;

  /// The user's market ticker shown on the market-cap page.
  final String ticker;

  @override
  State<PortfolioPager> createState() => _PortfolioPagerState();
}

/// Settles a swipe: critically damped, carrying the fling's speed.
const _settleSpring = SpringDescription(mass: 1, stiffness: 500, damping: 45);

/// How far a page travels sideways between in-focus and gone.
const double _slide = 24;

/// Chart box size in Figma.
const double _chartWidth = 370;
const double _chartHeight = 120;

/// Figma's Balance widget spaces its label, hero and chart 10 apart.
const double _gap = 10;

/// The label, 10, the 40 balance and its change line (16 + 10 + 42 + 4 +
/// 18); without the change line, 68.
const double _numbers = 90;
const double _emptyNumbers = 68;

/// What the balance moved by over each span (1h, 4h, 1D, 1W, 1M, All),
/// ending at today's figure, in int cents. 1D is the design's +$91. Mock.
const _balanceMovesCents = [-1500, 2600, 9100, 41200, 93700, 392000];

/// The user's cash in dollars (live mode: equity), for the chart and its
/// change line only; the headline shows the stored cents.
Decimal get _balance =>
    Decimal.fromInt(PortfolioSession.balanceCents).shift(-2);

/// The balance [span] ago.
Decimal _startOf(int span) =>
    _balance - Decimal.fromInt(_balanceMovesCents[span]).shift(-2);

/// The balance, live: the demo's drifts; real equity moves only when the
/// Gateway's does.
ValueListenable<Decimal> get _liveBalance => PortfolioSession.live
    ? PortfolioSession.equity
    : LiveFeed.watch('portfolio', _balance, d('9'));

/// The real 24h move, "+$91 (0.73%)", for the 1D span; the Gateway has no
/// other span, so the others show none rather than a made-up one.
String _liveChange(int span) {
  final s = PortfolioSession.summary.value;
  if (s == null || span != PortfolioMock.defaultSpan) return '';
  final usd = s.change24hUsd.value;
  final pct = s.change24hPct.value;
  return '${usd < Decimal.zero ? '▼' : '▲'} '
      '${formatUsdDecimal(usd.abs(), decimals: 2)} '
      '(${pct.abs().toStringAsFixed(2)}%)';
}

/// "▲ $91.00 (0.73%)" for a move from [start] to [end] (Figma done
/// 103:1984).
String _change(Decimal start, Decimal end) {
  final move = end - start;
  final moved =
      '${move < Decimal.zero ? '▼' : '▲'} '
      '${formatUsdDecimal(move.abs(), decimals: 2)}';
  // No percentage of a start at or below zero.
  if (start <= Decimal.zero) return moved;
  final pct = divide(move.abs() * Decimal.fromInt(100), start, scale: 2);
  return '$moved (${pct!.toStringAsFixed(2)}%)';
}

/// Opacity of the outgoing page at progress 0 → 0.5 → 1 (Figma mid-swipe
/// shows 35% outgoing and 65% incoming).
double _outgoing(double p) =>
    p < 0.5 ? 1 - (p / 0.5) * 0.65 : 0.35 * (1 - (p - 0.5) / 0.5);
double _incoming(double p) => _outgoing(1 - p);

class _PortfolioPagerState extends State<PortfolioPager>
    with SingleTickerProviderStateMixin {
  /// 0 = portfolio in focus, 1 = market in focus.
  late final AnimationController _page = AnimationController(vsync: this);

  /// Rebuild on a swipe, or when the cash or the user's cap changes.
  late final _rebuild = Listenable.merge([
    _page,
    Scenario.cashCents,
    PortfolioSession.summary,
    Scenario.ownCap,
  ]);

  /// Whether there is a cap page: the one gate for the page, the cap
  /// line, the swipes and their semantics.
  bool get _hasCap => widget.hasMarket && Scenario.ownCapCents != null;

  @override
  void didUpdateWidget(PortfolioPager oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Reset can unlist the market; there is then no cap page to stay on.
    if (!_hasCap) _page.value = 0;
  }

  @override
  void dispose() {
    _page.dispose();
    super.dispose();
  }

  void _onDrag(DragUpdateDetails d) {
    final width = context.size?.width ?? _chartWidth;
    _page.value = (_page.value - d.primaryDelta! / width).clamp(0.0, 1.0);
  }

  void _onDragEnd(DragEndDetails d) {
    final v = d.primaryVelocity ?? 0;
    final target = v < -300
        ? 1.0
        : v > 300
        ? 0.0
        : _page.value.roundToDouble();
    if (MediaQuery.disableAnimationsOf(context)) {
      _settle(target);
      return;
    }
    if ((target - _page.value).abs() > 0.5) HapticFeedback.selectionClick();
    final width = context.size?.width ?? _chartWidth;
    // The spring keeps the finger's speed, so a fast flick stays fast.
    _page
        .animateWith(
          SpringSimulation(_settleSpring, _page.value, target, -v / width),
        )
        // Land exactly on the page; a spring stops a hair short.
        .then((_) {
          if (mounted) _page.value = target;
        });
  }

  void _settle(double target) {
    final instant = MediaQuery.disableAnimationsOf(context);
    _page.animateTo(
      target,
      duration: instant ? Duration.zero : VistaMotion.settle,
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    // The gestures and semantics follow parent rebuilds; the builder below
    // re-reads the gate on ownCap. A bare pager whose cap changes while
    // mounted is unsupported (spec 12, Readers).
    final hasCap = _hasCap;
    return Semantics(
      label: hasCap ? 'Swipe to switch between portfolio and market cap' : null,
      onIncrease: hasCap ? () => _settle(1) : null,
      onDecrease: hasCap ? () => _settle(0) : null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragUpdate: hasCap ? _onDrag : null,
        onHorizontalDragEnd: hasCap ? _onDragEnd : null,
        child: AnimatedBuilder(
          animation: _rebuild,
          builder: (context, _) {
            final p = _page.value;
            final cap = _hasCap ? Scenario.ownCapCents : null;
            final capSeries = _hasCap ? ownCapSeries(widget.span) : null;
            final capMove = _hasCap ? Scenario.ownCapMoveCents(widget.span) : 0;
            // Nothing in the account (Figma done 636:5423): the balance
            // alone, no change line, and the chart's leader with no line.
            final empty = cap == null && PortfolioSession.balanceCents == 0;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: VistaSpace.gutter,
                  ),
                  child: SizedBox(
                    height: empty ? _emptyNumbers : _numbers,
                    child: ClipRect(
                      child: Stack(
                        children: [
                          _slid(
                            dx: -_slide * p,
                            opacity: _outgoing(p),
                            child: ValueListenableBuilder(
                              valueListenable: _liveBalance,
                              builder: (context, live, _) {
                                final start = _startOf(widget.span);
                                final real = PortfolioSession.live;
                                if (empty) {
                                  return _NumberPage(
                                    caption: 'MY PORTFOLIO',
                                    value: formatCents(0),
                                    change: '',
                                    up: true,
                                    window: '',
                                  );
                                }
                                return _NumberPage(
                                  caption: 'MY PORTFOLIO',
                                  value: formatCents(
                                    PortfolioSession.balanceCents,
                                  ),
                                  change: real
                                      ? _liveChange(widget.span)
                                      : _change(start, live),
                                  up: real
                                      ? !_liveChange(widget.span)
                                            .startsWith('▼')
                                      : live >= start,
                                  window: spanWindows[widget.span],
                                );
                              },
                            ),
                          ),
                          if (cap != null)
                            _slid(
                              dx: _slide * (1 - p),
                              opacity: _incoming(p),
                              child: _NumberPage(
                                caption: '\$${widget.ticker} MARKET CAP',
                                value: formatCap(cap),
                                change: formatCapChange(cap - capMove, cap),
                                up: capMove >= 0,
                                window: spanWindows[widget.span],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                // Figma: 10 from the change line to the chart.
                const SizedBox(height: _gap),
                _Chart(
                  progress: p,
                  cap: capSeries,
                  span: widget.span,
                  empty: empty,
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _slid({
    required double dx,
    required double opacity,
    required Widget child,
  }) {
    return Positioned(
      left: 0,
      right: 0,
      top: 0,
      child: IgnorePointer(
        child: Opacity(
          opacity: opacity.clamp(0.0, 1.0),
          child: Transform.translate(offset: Offset(dx, 0), child: child),
        ),
      ),
    );
  }
}

class _NumberPage extends StatelessWidget {
  const _NumberPage({
    required this.caption,
    required this.value,
    required this.change,
    required this.up,
    required this.window,
  });

  /// The label alone: the span is already in the chart's picker and the
  /// change line's window, so the label line carries no "24H" of its own.
  final String caption;
  final String value;
  final String change;
  final bool up;

  /// The span the change covers, e.g. "Past 24 hours".
  final String window;

  // Figma done 103:1984 "Widget / Balance": the label in caps over the
  // balance in 40 Heavy, the change in 15 Semibold beside its window.
  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          caption,
          style: VistaType.capsLabel,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: _gap),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: VistaRollingNumber(
            value,
            style: VistaType.heroCalm.copyWith(letterSpacing: 40 * -.01),
          ),
        ),
        if (change.isNotEmpty || window.isNotEmpty) ...[
          const SizedBox(height: VistaSpace.xs),
          Wrap(
            spacing: VistaSpace.sm,
            children: [
              if (change.isNotEmpty)
                Text(
                  change,
                  style: VistaType.figures(
                    VistaType.bodyDense,
                  ).copyWith(color: up ? VistaColors.long : VistaColors.short),
                ),
              Text(
                window.toLowerCase(),
                style: VistaType.bodyDense.copyWith(
                  fontWeight: FontWeight.w500,
                  color: VistaColors.textSecondary,
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

/// Both chart states on one 370×170 box, crossfaded by [progress]: the
/// balance in focus with the market cap muted behind it, then the reverse.
class _Chart extends StatelessWidget {
  const _Chart({
    required this.progress,
    required this.cap,
    required this.span,
    this.empty = false,
  });

  /// An empty account: the leader alone.
  final bool empty;

  final double progress;

  /// The user's cap over [span] (`ownCapSeries`); null without a cap, so
  /// there is no second line to show behind the portfolio.
  final List<double>? cap;
  final int span;

  @override
  Widget build(BuildContext context) {
    final cap = this.cap;
    final history = bridgeSeries(
      'portfolio/$span',
      toPixels(_startOf(span)),
      toPixels(_balance),
    );
    return SizedBox(
      height: _chartHeight,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: VistaSpace.gutter),
        child: EasedValue(
          listenable: _BalancePixels(_liveBalance),
          builder: (context, live) {
            // No balance history from the Gateway yet: live mode draws no
            // balance line rather than a simulated one.
            final balance = PortfolioSession.live ? null : endAt(history, live);
            // Linear crossfade keeps the chart's weight mid-swipe; the
            // numbers use the steeper Figma fade since they overlap.
            final market = progress;
            final portfolio = 1 - progress;
            // Figma's dot-matrix balance (done 103:1984), measured from
            // where the span opened.
            if (empty) {
              return const VistaDotMatrixChart(
                values: [],
                open: 0,
                height: _chartHeight,
                style: DotMatrixStyle.portfolio,
              );
            }
            return Stack(
              fit: StackFit.expand,
              clipBehavior: Clip.none,
              children: [
                if (portfolio > 0 && balance != null)
                  Opacity(
                    opacity: portfolio,
                    child: VistaDotMatrixChart(
                      values: balance,
                      open: balance.first,
                      height: _chartHeight,
                      style: DotMatrixStyle.portfolio,
                      // A new span reshapes the line rather than jumping.
                      morphKey: span,
                    ),
                  ),
                if (market > 0 && cap != null)
                  Opacity(
                    opacity: market,
                    child: VistaDotMatrixChart(
                      values: cap,
                      open: cap.first,
                      height: _chartHeight,
                      style: DotMatrixStyle.portfolio,
                      // A new span reshapes the line rather than jumping.
                      morphKey: span,
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// The live balance as a double, for the chart that eases toward it. Only
/// drawn.
class _BalancePixels implements ValueListenable<double> {
  _BalancePixels(this._balance);

  final ValueListenable<Decimal> _balance;

  @override
  double get value => toPixels(_balance.value);

  @override
  void addListener(VoidCallback listener) => _balance.addListener(listener);

  @override
  void removeListener(VoidCallback listener) =>
      _balance.removeListener(listener);
}
