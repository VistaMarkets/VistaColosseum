import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../design_system/design_system.dart';
import 'candle.dart';
import 'price_chart.dart';

/// Pinch and drag for a trade page's chart: two fingers zoom in and out
/// around the point between them (around the newest candle while it is in
/// view), one finger slides back through the
/// history and forward again. [builder] draws the candles in view, and the
/// price scale fits them, so a zoomed-in stretch fills the plot's height
/// the way it does on any trading chart.
///
/// The page loads [history] candles and opens on the newest [opening], so
/// there is history to slide back into and room to pinch out from the
/// first touch. While the newest candle is in view the chart keeps
/// following the live price; slid back, the view stays on the candles it
/// shows as new ones arrive. Reset, shown only while zoomed or slid, brings
/// back the opening view, as does a new [resetKey] (another timeframe or
/// market).
class ChartViewport extends StatefulWidget {
  const ChartViewport({
    super.key,
    required this.candles,
    required this.builder,
    this.resetKey,
  });

  final List<Candle> candles;

  /// A change opens the chart on its opening view again.
  final Object? resetKey;

  /// Draws [shown], the candles in view. [atEnd] says the newest candle is
  /// one of them, so the last close is still the price.
  final Widget Function(BuildContext context, List<Candle> shown, bool atEnd)
  builder;

  /// The fewest candles a pinch can zoom in to: enough to still read as a
  /// chart, few enough that each candle is wide enough to see its wicks.
  static const int minCandles = 12;

  /// Candles in view when the chart opens: what the charts drew before they
  /// could be pinched, so a page looks the same until it is touched.
  static const int opening = 40;

  /// Candles a page loads: five screens of [opening] to slide back through,
  /// and the widest a pinch out goes.
  static const int history = 200;

  /// The [pins] that fall inside [shown], so a caller's face is never drawn
  /// at the edge of a stretch their call isn't in. Pins from before it keep
  /// the chart's own early-pin treatment.
  static List<ChartPin> pinsIn(
    List<ChartPin> pins,
    List<Candle> shown,
    Duration period,
  ) {
    if (shown.isEmpty) return const [];
    final end = shown.last.time.add(period);
    return [
      for (final p in pins)
        if (p.time.isBefore(end)) p,
    ];
  }

  @override
  State<ChartViewport> createState() => _ChartViewportState();
}

class _ChartViewportState extends State<ChartViewport> {
  /// Candles in view; null is the opening view.
  double? _span;

  /// Candles hidden past the right edge; 0 keeps the newest in view.
  double _back = 0;

  /// Slid back, the time of the last candle in view, so the view stays put
  /// as the series rolls on.
  DateTime? _anchor;

  // The gesture's start: the view, and where the fingers were.
  double _startSpan = 0;
  double _startBack = 0;
  double _startX = 0;

  int get _n => widget.candles.length;

  /// The fewest candles in view for a series of [n].
  static double _fewest(double n) =>
      math.min(ChartViewport.minCandles.toDouble(), n);

  /// Candles in the opening view: [ChartViewport.opening], or all of a
  /// shorter series.
  double get _home => math.min(ChartViewport.opening, _n).toDouble();

  bool get _zoomed => _span != null || _back >= 0.5;

  @override
  void didUpdateWidget(ChartViewport old) {
    super.didUpdateWidget(old);
    if (old.resetKey != widget.resetKey) {
      _reset();
    } else if (_anchor != null) {
      // New candles arrived while slid back: find the one that ended the
      // view and keep it there.
      final i = widget.candles.lastIndexWhere((k) => !k.time.isAfter(_anchor!));
      _back = i < 0 ? 0 : (_n - 1 - i).toDouble();
    }
    _clamp();
  }

  void _reset() {
    _span = null;
    _back = 0;
    _anchor = null;
  }

  void _clamp() {
    final n = _n;
    if (n == 0) return _reset();
    var span = _span;
    if (span != null) {
      span = span.clamp(_fewest(n.toDouble()), n.toDouble());
      _span = (span - _home).abs() < 0.5 ? null : span;
    }
    _back = _back.clamp(0, n - (_span ?? _home));
  }

  void _onStart(ScaleStartDetails d) {
    _startSpan = _span ?? _home;
    _startBack = _back;
    _startX = d.localFocalPoint.dx;
  }

  void _onUpdate(ScaleUpdateDetails d, double width) {
    if (_n == 0 || width <= 0) return;
    final n = _n.toDouble();
    final span = (_startSpan / d.horizontalScale).clamp(_fewest(n), n);
    // The candle under the fingers stays under them while the zoom
    // changes, and follows them as they slide. On the newest candle, the
    // zoom holds the right edge instead, so the live price stays in view.
    final right = _startBack < 0.5
        ? 0.0
        : 1 - (_startX / width).clamp(0.0, 1.0);
    final slid = (d.localFocalPoint.dx - _startX) / width * span;
    setState(() {
      _span = span;
      _back = _startBack + right * (_startSpan - span) + slid;
      _clamp();
      _anchor = null;
    });
  }

  void _onEnd(ScaleEndDetails d) {
    final end = _n - _back.round();
    setState(() {
      _back = _back.roundToDouble();
      _anchor = _back > 0 && end > 0 ? widget.candles[end - 1].time : null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final n = _n;
    final end = n - _back.round();
    final count = (_span ?? _home).round();
    final start = (end - count).clamp(0, end);
    final shown = n == 0 ? widget.candles : widget.candles.sublist(start, end);
    return LayoutBuilder(
      builder: (context, c) => GestureDetector(
        behavior: HitTestBehavior.translucent,
        onScaleStart: _onStart,
        onScaleUpdate: (d) => _onUpdate(d, c.maxWidth),
        onScaleEnd: _onEnd,
        child: Stack(
          children: [
            Positioned.fill(child: widget.builder(context, shown, end == n)),
            if (_zoomed)
              // Centred at the foot of the plot, clear of the level labels
              // down its left edge.
              Positioned(
                left: 0,
                right: 0,
                bottom: PriceChart.timeStrip,
                // A row, so the pill is only as wide as its label.
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    VistaPaperPill(
                      label: 'Reset',
                      raised: true,
                      onPressed: () => setState(_reset),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
