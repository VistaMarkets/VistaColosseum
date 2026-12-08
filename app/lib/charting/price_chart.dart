import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../design_system/design_system.dart';
import 'brand_chart.dart';
import 'candle.dart';
import 'chart_morph.dart';
import 'price_scale.dart';
import 'time_marks.dart';

enum PlotMode { candles, line }

/// Something pinned to the chart at a price and a time: a caller's face at
/// their entry, say. It sits on the candle open at [time]; one from before
/// the chart's window isn't drawn, unless it has [beforeWindow].
class ChartPin {
  const ChartPin({
    required this.price,
    required this.time,
    required this.child,
    this.size = 24,
    this.beforeWindow,
  });

  final double price;
  final DateTime time;

  /// [size] across, centred on the point.
  final Widget child;
  final double size;

  /// Drawn instead of [child] when [time] is before the first candle: at
  /// the plot's left edge, at [price], so a short timeframe still says
  /// where an older entry was without placing it at a time it wasn't.
  /// [size] across, like [child].
  final Widget? beforeWindow;
}

/// A price ruled across the chart: your position's entry, take profit,
/// stop loss and liquidation. A dashed line in [color] with [label] and the
/// price at the plot's left edge; one outside the prices on screen keeps
/// only its label, at the top or bottom edge with an arrow toward it, so a
/// far liquidation still says where it is without squashing the candles.
class ChartLevel {
  const ChartLevel({
    required this.price,
    required this.label,
    required this.color,
  });

  final double price;

  /// A word: "Entry", "TP", "SL", "Liq.".
  final String label;
  final Color color;
}

/// A price chart for a candle series: hollow candles (or a line), price
/// gridlines on round numbers, time labels on clock boundaries and, unless
/// [showLast] is off, a tag on the last price. The plot runs from the left
/// edge up to the price axis, which is only as wide as its widest label or
/// tag, so there is no dead space either side; the time strip keeps a fixed
/// height.
class PriceChart extends StatelessWidget {
  const PriceChart({
    super.key,
    required this.candles,
    required this.period,
    this.revision = 0,
    this.mode = PlotMode.candles,
    this.pins = const [],
    this.levels = const [],
    this.placeByTime = false,
    this.morphKey,
    this.showLast = true,
    this.morphFrom,
    this.probe,
    this.inspectable = false,
  });

  final List<Candle> candles;

  /// Ruled across the plot, under the last price's tag and the pins.
  final List<ChartLevel> levels;

  /// When this changes (a timeframe picked), the chart reshapes from the
  /// one on screen into the new one, as Portfolio's does: the line point by
  /// point, candles each stretching out of the one that stood where it
  /// stands (`chart_morph.dart`). Live ticks keep the key and redraw at
  /// once; so does a switch between line and candles.
  final Object? morphKey;

  /// Another chart's shape to grow out of, as a timeframe change grows out
  /// of the chart on screen: each time a new one is handed in (and when the
  /// chart first appears with one), it reshapes from it. Needs [morphKey].
  final ChartShape? morphFrom;

  /// Where the chart leaves the shape it draws, for a chart replacing it to
  /// grow out of.
  final ChartShapeProbe? probe;

  /// Pinned on top of the plot, in order (later ones over earlier ones).
  final List<ChartPin> pins;

  /// Time each candle covers; decides how the time axis is written.
  final Duration period;

  /// Changes whenever [candles] does, so the painter knows to redraw.
  final int revision;
  final PlotMode mode;

  /// Places each candle by its own time and [period], so a gap in the series
  /// shows as a gap (a line runs straight across it), and labels the buckets
  /// the Gateway aligns to UTC, naming a daily one for the UTC day it covers.
  /// Off, candles sit side by side, as the demo's always do.
  final bool placeByTime;

  /// Marks the last close as the current price: its tag, its line and, in
  /// line mode, the live dot. Off when the candles can't be brought up to
  /// date, so no stale close reads as the price.
  final bool showLast;

  /// Press and hold to read a candle: a crosshair on it, its price on the
  /// price axis, its time on the time axis and its open, high, low and
  /// close across the top, following the finger as it slides. The trade
  /// pages' charts turn it on; a card's small chart leaves it off, since
  /// holding a card opens the card.
  final bool inspectable;

  /// Headroom above the plot, as a fraction of its height (Figma 20 / 508).
  static const double _plotTop = 20 / 508;

  /// Gap between the plot and a tag; tag text inset; room kept at the
  /// screen edge so axis text never reads as clipped.
  static const double _tagGap = 2;
  static const double _tagPad = 5;
  static const double _edge = 6;

  /// Room at the end of a line for the live dot's halo.
  static const double _headRoom = 7;

  /// Which slot of a [period]-wide grid each of [candles] falls in, counted
  /// from the first.
  static List<int> slotsOf(List<Candle> candles, Duration period) => [
    for (final k in candles)
      (k.time.difference(candles.first.time).inSeconds / period.inSeconds)
          .round(),
  ];

  /// Horizontal centre of point [i] of [n]: candles sit in equal slots; a
  /// line runs from the plot's left edge to just short of its right one.
  static double xAt(int i, int n, Rect plot, PlotMode mode) {
    if (mode == PlotMode.line) {
      if (n < 2) return plot.right - _headRoom;
      return plot.left + i * (plot.width - _headRoom) / (n - 1);
    }
    final slot = plot.width / n;
    return plot.left + slot * (i + 0.5);
  }

  /// Strip under the plot for the time labels.
  static const double timeStrip = 37;

  /// The price labels' face: the ledger face on a line, the app's figures
  /// on candles. Shared with the feed card's replay, whose axis stands
  /// where this chart's does when one gives way to the other.
  static TextStyle axisStyle(PlotMode mode) => mode == PlotMode.line
      ? VistaType.monoAxis
      : VistaType.figures(VistaType.micro).copyWith(
          fontWeight: FontWeight.w500,
          color: VistaColors.textSecondary,
        );

  /// The axis's width for its widest text: the gap to the plot, the
  /// labels' inset either side, and the edge margin.
  static double gutterFor(double textWidth) =>
      _tagGap + _tagPad * 2 + textWidth + _edge;

  /// From the plot's right edge to where a price label's text starts.
  static const double labelInset = _tagGap + _tagPad;

  /// The current price's tag on the axis, [color] for the way it has gone,
  /// its middle at [y], starting [left] (the plot's right edge plus the
  /// gap).
  static Widget priceTag(
    double left,
    double y,
    String text,
    Color color, {
    bool mono = false,
  }) => _tag(left + _tagGap, y, text, color, VistaColors.ink, mono: mono);

  @override
  Widget build(BuildContext context) {
    final line = mode == PlotMode.line;
    // Candles keep the app's figures; the line chart labels its axes in the
    // ledger face (brand kit 08: "Labels in the ledger face").
    final axis = axisStyle(mode);
    return LayoutBuilder(
      builder: (context, c) {
        final w = c.maxWidth;
        final axisY = math.max(0.0, c.maxHeight - timeStrip);
        if (candles.isEmpty || axisY < 8) return const SizedBox.shrink();

        final scale = PriceScale.fit(candles);
        final (ticks, step) = roundTicks(scale.min, scale.max);
        final last = candles.last;
        final exact = last.exactClose;
        final tagDecimals = last.close >= 1000
            ? 0
            : last.close >= 1
            ? 2
            : exact != null
            ? exactSubDollarPlaces(exact)
            : 4;
        final lastTag = exact == null
            ? groupDigits(last.close, tagDecimals)
            : groupDecimal(exact, tagDecimals);
        final exactOpen = candles.first.exactOpen;
        final openTag = exactOpen == null
            ? groupDigits(candles.first.open, tagDecimals)
            : groupDecimal(exactOpen, tagDecimals);
        // Sub-dollar prices keep the tag's places on the axis too.
        final tickDecimals = last.close < 1
            ? math.max(decimalsFor(step), tagDecimals)
            : decimalsFor(step);
        final tickText = [for (final t in ticks) groupDigits(t, tickDecimals)];
        final tagStyle = line ? _monoTag : VistaType.micro;
        final scaler = MediaQuery.textScalerOf(context);
        double widthOf(String text, TextStyle style) => (TextPainter(
          text: TextSpan(text: text, style: style),
          textDirection: TextDirection.ltr,
          textScaler: scaler,
        )..layout()).width;
        // The axis is as wide as its widest text (labels share the tags'
        // text inset), plus the gap to the plot and the edge margin.
        final textW = [
          for (final t in tickText) widthOf(t, axis),
          widthOf(lastTag, tagStyle),
          widthOf(openTag, tagStyle),
        ].reduce(math.max);
        final gutter = gutterFor(textW);
        final plot = Rect.fromLTRB(0, axisY * _plotTop, w - gutter, axisY);
        final lastY = scale.yFor(last.close, plot);
        // Each candle's slot, by time; null when they sit side by side.
        final slots = placeByTime ? slotsOf(candles, period) : null;
        final count = slots == null ? candles.length : slots.last + 1;
        final slot = plot.width / count;
        final marks = timeMarks(
          [for (final k in candles) k.time],
          slot,
          period: placeByTime ? period : null,
          utcBoundaries: placeByTime,
        );
        double xAt(int i) => PriceChart.xAt(slots?[i] ?? i, count, plot, mode);
        // Drop every other price label when rows get tight, and any that
        // would sit under the last-price tag.
        final gap = ticks.length > 1
            ? scale.yFor(ticks[0], plot) - scale.yFor(ticks[1], plot)
            : double.infinity;
        final every = gap < 18 ? 2 : 1;
        // Line mode reads against where the window opened: green above,
        // red below, as on the other line charts in the app.
        final open = candles.first.open;
        final baseY = scale.yFor(open, plot);
        final up = line ? last.close >= open : last.rising;
        final showBaseTag = line && (!showLast || (baseY - lastY).abs() > 16);
        bool clearOfTags(double ty) =>
            (!showLast || (ty - lastY).abs() > 12) &&
            !(showBaseTag && (ty - baseY).abs() < 12);

        return ClipRect(
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: RepaintBoundary(
                  child: _ChartMorph(
                    morphKey: morphKey,
                    morphFrom: morphFrom,
                    probe: probe,
                    mode: mode,
                    plot: plot,
                    points: line
                        ? _withPins(
                            [
                              for (var i = 0; i < candles.length; i++)
                                Offset(
                                  xAt(i),
                                  scale.yFor(candles[i].close, plot),
                                ),
                            ],
                            plot,
                            scale,
                            xAt,
                          )
                        : const [],
                    bars: line
                        ? const []
                        : [
                            for (var i = 0; i < candles.length; i++)
                              (
                                x: xAt(i),
                                open: scale.yFor(candles[i].open, plot),
                                high: scale.yFor(candles[i].high, plot),
                                low: scale.yFor(candles[i].low, plot),
                                close: scale.yFor(candles[i].close, plot),
                              ),
                          ],
                    baseY: baseY,
                    span: candles.isEmpty
                        ? null
                        : candles.last.time.difference(candles.first.time) +
                              period,
                    builder: (points, bars, base, zoom, ghost, fade) =>
                        CustomPaint(
                          painter: _PlotPainter(
                            candles: candles,
                            revision: revision,
                            mode: mode,
                            scale: scale,
                            plot: plot,
                            ticks: ticks,
                            marks: marks,
                            // Mid-zoom a candle is as wide as its time on screen.
                            slot: slot * zoom,
                            xAt: xAt,
                            linePoints: points,
                            lineBase: base,
                            bars: bars,
                            ghostBars: ghost,
                            fade: fade,
                            showLast: showLast,
                          ),
                        ),
                  ),
                ),
              ),
              // Line mode paints its own last-price line in the side colour
              // (neither is drawn with [showLast] off).
              if (!line && showLast)
                Positioned(
                  left: plot.left,
                  top: lastY - 1,
                  width: plot.width + _tagGap,
                  height: 1,
                  child: SvgPicture.asset(
                    VistaAssets.tradeLastPrice,
                    fit: BoxFit.fill,
                  ),
                ),
              ..._levels(plot, scale, tagDecimals),
              for (var i = 0; i < ticks.length; i += every)
                if (clearOfTags(scale.yFor(ticks[i], plot)))
                  Positioned(
                    left: plot.right + _tagGap + _tagPad,
                    top: scale.yFor(ticks[i], plot) - 6,
                    child: Text(tickText[i], style: axis),
                  ),
              if (showBaseTag)
                _tag(
                  plot.right + _tagGap,
                  baseY,
                  openTag,
                  VistaColors.surfaceRaised,
                  VistaColors.textPrimary,
                  mono: line,
                ),
              if (showLast)
                _tag(
                  plot.right + _tagGap,
                  lastY,
                  lastTag,
                  up ? VistaColors.long : VistaColors.short,
                  VistaColors.ink,
                  mono: line,
                ),
              for (final pin in pins)
                if (!pin.time.isBefore(candles.first.time) ||
                    pin.beforeWindow != null)
                  _pin(pin, plot, scale, xAt),
              for (final i in marks)
                Positioned(
                  left: (xAt(i) - 24).clamp(0.0, w - 48),
                  width: 48,
                  top: axisY + 8,
                  child: Text(
                    timeLabel(
                      placeByTime && period >= const Duration(days: 1)
                          ? candles[i].time.toUtc()
                          : candles[i].time,
                      period,
                    ),
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    style: axis,
                  ),
                ),
              if (inspectable)
                Positioned.fill(
                  child: _Inspector(
                    candles: candles,
                    plot: plot,
                    xAt: xAt,
                    yFor: (v) => scale.yFor(v, plot),
                    decimals: tagDecimals,
                    line: line,
                    timeOf: (k) => readoutTime(
                      placeByTime && period >= const Duration(days: 1)
                          ? k.time.toUtc()
                          : k.time,
                      period,
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  /// Room a level's label takes, top to bottom, so two close levels (an
  /// entry and a tight stop) stack instead of printing over each other.
  static const double _levelRow = 16;

  /// [levels] as lines and labels: each at its price, or its label at the
  /// edge it lies beyond, labels pushed apart so none overlap.
  List<Widget> _levels(Rect plot, PriceScale scale, int decimals) {
    if (levels.isEmpty) return const [];
    final placed = [
      for (final l in levels) (level: l, y: scale.yFor(l.price, plot)),
    ]..sort((a, b) => a.y.compareTo(b.y));
    final top = plot.top + _levelRow / 2;
    final bottom = plot.bottom - _levelRow / 2;
    // Labels top to bottom, each at least a row under the one above, then
    // pulled back up if the last ran off the bottom.
    final labelY = <double>[];
    for (final p in placed) {
      final want = p.y.clamp(top, bottom);
      labelY.add(
        labelY.isEmpty ? want : math.max(want, labelY.last + _levelRow),
      );
    }
    for (var i = labelY.length - 1; i >= 0; i--) {
      final limit = i == labelY.length - 1 ? bottom : labelY[i + 1] - _levelRow;
      if (labelY[i] > limit) labelY[i] = limit;
    }
    return [
      for (final (i, p) in placed.indexed) ...[
        if (p.y >= plot.top && p.y <= plot.bottom)
          Positioned(
            left: plot.left,
            top: p.y - 0.5,
            width: plot.width,
            height: 1,
            child: CustomPaint(painter: _DashPainter(p.level.color)),
          ),
        Positioned(
          left: plot.left + VistaSpace.xs,
          top: labelY[i] - _levelRow / 2,
          height: _levelRow,
          child: Semantics(
            label: '${p.level.label} ${groupDigits(p.level.price, decimals)}',
            excludeSemantics: true,
            child: Container(
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: _tagPad),
              decoration: BoxDecoration(
                color: VistaColors.background,
                border: Border.all(color: p.level.color),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                [
                  p.level.label,
                  groupDigits(p.level.price, decimals),
                  if (p.y < plot.top) '↑',
                  if (p.y > plot.bottom) '↓',
                ].join(' '),
                maxLines: 1,
                style: VistaType.figures(VistaType.micro)
                    .copyWith(color: p.level.color, height: 1),
              ),
            ),
          ),
        ),
      ],
    ];
  }

  /// The point a pin marks: on candles, the candle it happened in at its
  /// price; on a line, the place along the line at its time, at its price.
  /// A line joins only the closes, so it bends through that point (see
  /// [_withPins]) and the face sits on it at the price it marks (owner,
  /// 2026-12-03).
  Offset _spotOf(
    ChartPin pin,
    Rect plot,
    PriceScale scale,
    double Function(int) xAt,
  ) {
    var i = candles.length - 1;
    while (i > 0 && candles[i].time.isAfter(pin.time)) {
      i--;
    }
    final y = scale.yFor(pin.price, plot);
    if (mode != PlotMode.line || i == 0) return Offset(xAt(i), y);
    // Point i is candle i's close, at its period's end; the line reaches
    // it from point i - 1, the close at its start.
    final f =
        (pin.time.difference(candles[i].time).inSeconds / period.inSeconds)
            .clamp(0.0, 1.0);
    return Offset(xAt(i - 1) + (xAt(i) - xAt(i - 1)) * f, y);
  }

  /// The line's points, the closes, bent through each pin on the chart so
  /// the face sits on the line at its own price.
  List<Offset> _withPins(
    List<Offset> closes,
    Rect plot,
    PriceScale scale,
    double Function(int) xAt,
  ) {
    final spots = [
      for (final pin in pins)
        if (!pin.time.isBefore(candles.first.time))
          _spotOf(pin, plot, scale, xAt),
    ];
    if (spots.isEmpty) return closes;
    // The live end stays last.
    final head = closes.last;
    return [
      ...[...closes.take(closes.length - 1), ...spots]
        ..sort((a, b) => a.dx.compareTo(b.dx)),
      head,
    ];
  }

  /// Where [pin] sits: the candle it happened in, at its price, kept
  /// inside the plot.
  Widget _pin(
    ChartPin pin,
    Rect plot,
    PriceScale scale,
    double Function(int) xAt,
  ) {
    final r = pin.size / 2;
    final early = pin.time.isBefore(candles.first.time);
    final spot = _spotOf(pin, plot, scale, xAt);
    final x = spot.dx.clamp(plot.left + r, plot.right - r);
    final y = spot.dy.clamp(plot.top + r, plot.bottom - r);
    return AnimatedPositioned(
      duration: VistaMotion.state,
      curve: VistaMotion.enter,
      left: x - r,
      top: y - r,
      width: pin.size,
      height: pin.size,
      child: early ? pin.beforeWindow! : pin.child,
    );
  }
}

/// The line chart's price tags: Geist Mono SemiBold 11 (brand kit 08's live
/// tag).
final TextStyle _monoTag = VistaType.monoValue.copyWith(
  fontSize: 11,
  fontWeight: FontWeight.w600,
);

/// A price tag at the axis: the last price in its side's colour, or where
/// the window opened. [mono] is the line chart's ledger face and 3 radius.
Widget _tag(
  double left,
  double y,
  String text,
  Color bg,
  Color fg, {
  bool mono = false,
}) => Positioned(
  left: left,
  top: y - 8,
  child: Container(
    padding: const EdgeInsets.symmetric(
      horizontal: PriceChart._tagPad,
      vertical: 2,
    ),
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(mono ? 3 : 4),
    ),
    child: Text(
      text,
      style: (mono ? _monoTag : VistaType.figures(VistaType.micro)).copyWith(
        color: fg,
      ),
    ),
  ),
);

/// The press-and-hold readout of [PriceChart.inspectable]. Holding still
/// for a long press picks the candle under the finger (a quick drag still
/// pans and a pinch still zooms, through the chart's viewport); sliding
/// then moves to each candle in turn with a selection click, and lifting
/// the finger puts the chart back.
class _Inspector extends StatefulWidget {
  const _Inspector({
    required this.candles,
    required this.plot,
    required this.xAt,
    required this.yFor,
    required this.decimals,
    required this.line,
    required this.timeOf,
  });

  final List<Candle> candles;
  final Rect plot;
  final double Function(int) xAt;
  final double Function(double) yFor;

  /// Places the prices are written to, as the last-price tag writes them.
  final int decimals;

  /// A line chart reads only the close; candles read all four prices.
  final bool line;
  final String Function(Candle) timeOf;

  @override
  State<_Inspector> createState() => _InspectorState();
}

class _InspectorState extends State<_Inspector> {
  /// The candle read; null while the chart isn't held.
  int? _i;

  /// The candle whose centre is nearest [x].
  int _nearest(double x) {
    var best = 0;
    var gap = double.infinity;
    for (var i = 0; i < widget.candles.length; i++) {
      final d = (widget.xAt(i) - x).abs();
      if (d < gap) {
        gap = d;
        best = i;
      }
    }
    return best;
  }

  void _pick(Offset at) {
    if (widget.candles.isEmpty) return;
    final i = _nearest(at.dx);
    if (i == _i) return;
    HapticFeedback.selectionClick();
    setState(() => _i = i);
  }

  void _drop() => setState(() => _i = null);

  @override
  void didUpdateWidget(_Inspector old) {
    super.didUpdateWidget(old);
    // Panned, zoomed or a new candle: the index may point somewhere else.
    if (_i != null && _i! >= widget.candles.length) _i = null;
  }

  String _price(double v) => groupDigits(v, widget.decimals);

  @override
  Widget build(BuildContext context) {
    final i = _i;
    final plot = widget.plot;
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onLongPressStart: (d) => _pick(d.localPosition),
      onLongPressMoveUpdate: (d) => _pick(d.localPosition),
      onLongPressEnd: (_) => _drop(),
      onLongPressCancel: () {
        if (_i != null) _drop();
      },
      child: LayoutBuilder(
        builder: (context, c) {
          if (i == null) return const SizedBox.expand();
          final k = widget.candles[i];
          final x = widget.xAt(i);
          final y = widget.yFor(k.close);
          final time = widget.timeOf(k);
          final close = _price(k.close);
          final rows = widget.line
              ? [('', close)]
              : [
                  ('O', _price(k.open)),
                  ('H', _price(k.high)),
                  ('L', _price(k.low)),
                  ('C', close),
                ];
          final figure = VistaType.figures(VistaType.micro);
          return Semantics(
            liveRegion: true,
            label: widget.line
                ? '$time, $close'
                : '$time, open ${rows[0].$2}, high ${rows[1].$2}, '
                      'low ${rows[2].$2}, close $close',
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                // The crosshair: down through the candle, across at its close.
                Positioned(
                  left: x - 0.5,
                  top: plot.top,
                  width: 1,
                  height: plot.height,
                  child: const ColoredBox(color: VistaColors.divider),
                ),
                Positioned(
                  left: plot.left,
                  top: y - 0.5,
                  width: plot.width,
                  height: 1,
                  child: const ColoredBox(color: VistaColors.divider),
                ),
                // Its price on the price axis, over the last-price tag.
                _tag(
                  plot.right + PriceChart._tagGap,
                  y,
                  close,
                  VistaColors.paper,
                  VistaColors.ink,
                  mono: widget.line,
                ),
                // Its time on the time axis, over the marks there.
                Positioned(
                  left: 0,
                  right: 0,
                  top: plot.bottom + 4,
                  child: Align(
                    alignment: Alignment(
                      c.maxWidth <= 0 ? 0 : (x / c.maxWidth) * 2 - 1,
                      0,
                    ),
                    child: _readoutChip(Text(time, style: figure)),
                  ),
                ),
                // Open, high, low and close along the top of the plot.
                if (!widget.line)
                  Positioned(
                    left: 0,
                    top: 0,
                    child: _readoutChip(
                      Text.rich(
                        TextSpan(
                          children: [
                            for (final (n, (label, value)) in rows.indexed) ...[
                              if (n > 0) const TextSpan(text: '   '),
                              TextSpan(
                                text: '$label ',
                                style: figure.copyWith(
                                  color: VistaColors.textSecondary,
                                ),
                              ),
                              TextSpan(
                                text: value,
                                style: figure.copyWith(
                                  color: label == 'C'
                                      ? (k.rising
                                            ? VistaColors.long
                                            : VistaColors.short)
                                      : VistaColors.textPrimary,
                                ),
                              ),
                            ],
                          ],
                        ),
                        maxLines: 1,
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// A readout's text on the raised surface, so it reads over candles and
/// axis labels alike.
Widget _readoutChip(Widget child) => Container(
  padding: const EdgeInsets.symmetric(
    horizontal: PriceChart._tagPad,
    vertical: 2,
  ),
  decoration: BoxDecoration(
    color: VistaColors.surfaceRaised,
    borderRadius: BorderRadius.circular(4),
  ),
  child: child,
);

/// A level's line: 1pt dashes, 4 on and 3 off, across the plot.
class _DashPainter extends CustomPainter {
  const _DashPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1;
    final y = size.height / 2;
    for (var x = 0.0; x < size.width; x += 7) {
      canvas.drawLine(
        Offset(x, y),
        Offset(math.min(x + 4, size.width), y),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_DashPainter old) => old.color != color;
}

class _PlotPainter extends CustomPainter {
  _PlotPainter({
    required this.candles,
    required this.revision,
    required this.mode,
    required this.scale,
    required this.plot,
    required this.ticks,
    required this.marks,
    required this.slot,
    required this.xAt,
    this.linePoints,
    this.lineBase,
    this.bars,
    this.ghostBars,
    this.fade = 1,
    this.showLast = true,
  });

  final List<Candle> candles;

  /// Line mode: the line and baseline to draw, mid-morph; null draws them
  /// from [candles].
  final List<Offset>? linePoints;
  final double? lineBase;

  /// Candle mode: the candles' heights to draw, mid-morph, one per candle;
  /// null draws them from [candles].
  final List<CandleBar>? bars;

  /// Mid-zoom, the old chart's candles, drawn fading under the new ones;
  /// [fade] is how far the new ones have taken over.
  final List<CandleBar>? ghostBars;
  final double fade;

  /// Draws the last-price line and live dot (line mode).
  final bool showLast;
  final int revision;
  final PlotMode mode;
  final PriceScale scale;
  final Rect plot;
  final List<double> ticks;
  final List<int> marks;
  final double slot;

  /// The chart's own placing, so bars and labels can't disagree.
  final double Function(int) xAt;

  @override
  void paint(Canvas canvas, Size size) {
    final x = xAt;
    double y(double p) => scale.yFor(p, plot);

    // Figma done 186:2462 "Candle chart": no gridlines; the price labels
    // and the time axis carry the scale.
    if (mode == PlotMode.candles) {
      final ghost = ghostBars;
      if (ghost != null && fade < 1) {
        // The old candles, as wide as their own spacing on screen.
        final gap = ghost.length < 2
            ? slot
            : (ghost.last.x - ghost.first.x) / (ghost.length - 1);
        _layer(
          canvas,
          1 - fade,
          () => paintCandleBars(canvas, ghost, gap, plot),
        );
        _layer(canvas, fade, () => _candles(canvas, slot, x, y));
      } else {
        _candles(canvas, slot, x, y);
      }
    } else {
      _line(canvas, x, y);
    }

    // The time axis: one rule in the leader colour, no ticks (Figma
    // "Axis", 402 × 1, #3b3833).
    canvas.drawRect(
      Rect.fromLTWH(plot.left, plot.bottom, plot.width, 1),
      Paint()..color = VistaColors.leader,
    );
  }

  /// Paints [draw] at [opacity].
  static void _layer(Canvas canvas, double opacity, void Function() draw) {
    if (opacity <= 0) return;
    canvas.saveLayer(
      null,
      Paint()..color = Color.fromRGBO(0, 0, 0, opacity.clamp(0.0, 1.0)),
    );
    draw();
    canvas.restore();
  }

  void _candles(
    Canvas canvas,
    double slot,
    double Function(int) x,
    double Function(double) y,
  ) {
    final bodyW = math.max(1.5, slot * 0.6);
    final up = Paint()..color = VistaColors.long;
    final down = Paint()..color = VistaColors.short;
    final hollow = Paint()..color = VistaColors.background;
    final outline = Paint()
      ..color = VistaColors.long
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final bars = this.bars;
    for (var i = 0; i < candles.length; i++) {
      final k = candles[i];
      // Mid-morph, the blended heights; the colour is already the new one.
      final b = bars != null && i < bars.length ? bars[i] : null;
      final cx = b?.x ?? x(i);
      // Mid-zoom, still off the left edge.
      if (cx + bodyW / 2 < plot.left) continue;
      final hi = b?.high ?? y(k.high), lo = b?.low ?? y(k.low);
      final yo = b?.open ?? y(k.open), yc = b?.close ?? y(k.close);
      canvas.drawRect(
        Rect.fromLTRB(cx - 0.5, hi, cx + 0.5, lo),
        k.rising ? up : down,
      );
      // Rising candles are hollow; bodies keep 1.5pt so dojis stay visible.
      final top = math.min(yo, yc);
      final body = RRect.fromRectAndRadius(
        Rect.fromLTWH(
          cx - bodyW / 2,
          top,
          bodyW,
          math.max(1.5, math.max(yo, yc) - top),
        ),
        const Radius.circular(1),
      );
      if (k.rising) {
        canvas.drawRRect(body, hollow);
        canvas.drawRRect(body.deflate(0.5), outline);
      } else {
        canvas.drawRRect(body, down);
      }
    }
  }

  /// The line chart, as the brand kit draws it (section 08,
  /// [BrandChartPainter]): a 2pt line coloured by direction (the close
  /// against where the window opened), the dot-matrix fill thinning to
  /// nothing under it, the dot grid behind, the open as the receipt's dotted
  /// leader and, unless [showLast] is off, the live end as a square tile
  /// with a soft halo. The price is repeated in its tag on the axis.
  void _line(Canvas canvas, double Function(int) x, double Function(double) y) {
    final points =
        linePoints ??
        [
          for (var i = 0; i < candles.length; i++)
            Offset(x(i), y(candles[i].close)),
        ];
    if (points.length < 2) return;
    final baseY = (lineBase ?? y(candles.first.open)).clamp(
      plot.top,
      plot.bottom,
    );
    final color = points.last.dy <= baseY
        ? VistaColors.long
        : VistaColors.short;
    final head = points.last;
    canvas
      ..save()
      ..clipRect(Rect.fromLTRB(0, 0, plot.right + _liveRoom, plot.bottom));
    BrandChartPainter(
      points: points,
      color: color,
      entryY: baseY,
      markers: [
        if (showLast)
          BrandMarker(
            head - Offset(BrandMarkerKind.live.size / 2, 0),
            BrandMarkerKind.live,
          ),
      ],
    ).paint(canvas, Size(plot.right + _liveRoom, plot.bottom));
    canvas.restore();
  }

  /// Room right of the plot for the live tile's halo.
  static const double _liveRoom = 10;

  @override
  bool shouldRepaint(_PlotPainter old) =>
      old.revision != revision ||
      !identical(old.candles, candles) ||
      old.mode != mode ||
      old.plot != plot ||
      old.scale.min != scale.min ||
      old.scale.max != scale.max ||
      !identical(old.linePoints, linePoints) ||
      !identical(old.bars, bars) ||
      !identical(old.ghostBars, ghostBars) ||
      old.fade != fade ||
      old.lineBase != lineBase ||
      old.showLast != showLast;
}

/// Reshapes the chart from what it last drew into what it draws now when
/// [morphKey] changes (`chart_morph.dart`): a line point by point, candles
/// each out of the one nearest it. Positions are taken as shares of the
/// plot, so a new price scale doesn't make it jump. Hands [builder] the
/// line, candles and baseline to draw, or nulls to draw them as they are.
class _ChartMorph extends StatefulWidget {
  const _ChartMorph({
    required this.morphKey,
    this.morphFrom,
    this.probe,
    required this.mode,
    required this.plot,
    required this.points,
    required this.bars,
    required this.baseY,
    this.span,
    required this.builder,
  });

  final Object? morphKey;
  final ChartShape? morphFrom;
  final ChartShapeProbe? probe;
  final PlotMode mode;
  final Rect plot;
  final List<Offset> points;
  final List<CandleBar> bars;
  final double baseY;

  /// How much time the plot covers, ending now: with the old chart's, it
  /// makes a timeframe change a zoom.
  final Duration? span;

  /// Draws the chart; [zoom] is how many times wider than its own a candle
  /// is drawn mid-zoom (1 when still), and [ghost] the old candles still on
  /// screen mid-zoom, drawn at 1 - [fade] under the new ones at [fade].
  final Widget Function(
    List<Offset>? points,
    List<CandleBar>? bars,
    double? base,
    double zoom,
    List<CandleBar>? ghost,
    double fade,
  )
  builder;

  @override
  State<_ChartMorph> createState() => _ChartMorphState();
}

class _ChartMorphState extends State<_ChartMorph>
    with SingleTickerProviderStateMixin {
  late final _t = AnimationController(vsync: this, duration: VistaMotion.morph)
    ..value = 1;

  /// The line, candles and baseline as last drawn, as shares of the plot.
  List<Offset>? _shown;
  List<CandleBar>? _shownBars;
  double? _shownBase;
  Duration? _shownSpan;

  /// Where a running morph starts.
  List<Offset>? _from;
  List<CandleBar>? _fromBars;
  double? _fromBase;
  Duration? _fromSpan;

  /// Whether the shape handed in at first appearance has been grown from.
  bool _grewFromFirst = false;

  bool get _still => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  /// Starts a reshape out of [from], another chart's shape.
  void _growFrom(ChartShape from) {
    if (_still || widget.morphKey == null) return;
    _from = from.points;
    _fromBars = from.bars;
    _fromBase = null;
    _fromSpan = from.span;
    _t.forward(from: 0);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_grewFromFirst) {
      _grewFromFirst = true;
      if (widget.morphFrom case final from?) _growFrom(from);
    }
  }

  @override
  void didUpdateWidget(_ChartMorph old) {
    super.didUpdateWidget(old);
    if (widget.morphFrom case final from?
        when !identical(from, old.morphFrom)) {
      _growFrom(from);
      return;
    }
    if (old.mode != widget.mode) {
      // Line to candles or back is a different chart, not a reshape.
      _t.value = 1;
      _shown = _shownBars = _shownBase = null;
      return;
    }
    if (widget.morphKey != null &&
        old.morphKey != null &&
        widget.morphKey != old.morphKey &&
        (_shown != null || _shownBars != null) &&
        !(MediaQuery.maybeDisableAnimationsOf(context) ?? false)) {
      _from = _shown;
      _fromBars = _shownBars;
      _fromBase = _shownBase;
      _fromSpan = _shownSpan;
      _t.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  double _shareX(double x) => (x - widget.plot.left) / widget.plot.width;
  double _shareY(double y) => (y - widget.plot.top) / widget.plot.height;
  double _placeX(double s) => widget.plot.left + s * widget.plot.width;
  double _placeY(double s) => widget.plot.top + s * widget.plot.height;

  @override
  Widget build(BuildContext context) {
    if (widget.morphKey == null ||
        (widget.points.isEmpty && widget.bars.isEmpty)) {
      return widget.builder(null, null, null, 1, null, 1);
    }
    return AnimatedBuilder(
      animation: _t,
      builder: (context, _) {
        final t = VistaMotion.enter.transform(_t.value);
        final morphing = _t.value < 1;
        var points = [
          for (final p in widget.points) Offset(_shareX(p.dx), _shareY(p.dy)),
        ];
        var bars = [
          for (final b in widget.bars)
            (
              x: _shareX(b.x),
              open: _shareY(b.open),
              high: _shareY(b.high),
              low: _shareY(b.low),
              close: _shareY(b.close),
            ),
        ];
        var base = _shareY(widget.baseY);
        // One camera from the old window to the new, when both are known.
        final zoom = morphing
            ? ChartZoom(_fromSpan, widget.span)
            : ChartZoom(null, null);
        final width = zoom.widthAt(t);
        if (morphing) {
          if (_from case final from?
              when from.isNotEmpty && points.isNotEmpty) {
            points = blendLine(
              zoom.leaving(from, t),
              zoom.arriving(points, t),
              t,
            );
          }
          if (_fromBars case final from? when from.isNotEmpty) {
            bars = blendBars(
              zoom.leavingBars(from, t),
              zoom.arrivingBars(bars, t),
              t,
            );
          }
          if (_fromBase case final from?) base = from + (base - from) * t;
        }
        // Mid-zoom the plot shows [width] of this chart's window.
        final span = widget.span;
        final shownSpan = span == null ? null : span * width;
        _shown = points.isEmpty ? null : points;
        _shownBars = bars.isEmpty ? null : bars;
        _shownBase = base;
        _shownSpan = shownSpan;
        widget.probe?.shape = bars.isNotEmpty
            ? ChartShape.ofBars(bars, span: shownSpan)
            : ChartShape.ofPoints(points, span: shownSpan);
        // Mid-zoom the old candles stay, through the same camera, fading
        // as the new ones come in: a zoom rather than a reshape.
        final ghost = morphing && zoom.zooms && widget.bars.isNotEmpty
            ? switch (_fromBars) {
                final from? when from.isNotEmpty => zoom.leavingBars(from, t),
                _ => null,
              }
            : null;
        return widget.builder(
          points.isEmpty
              ? null
              : [for (final p in points) Offset(_placeX(p.dx), _placeY(p.dy))],
          bars.isEmpty || !morphing
              ? null
              : [
                  for (final b in bars)
                    (
                      x: _placeX(b.x),
                      open: _placeY(b.open),
                      high: _placeY(b.high),
                      low: _placeY(b.low),
                      close: _placeY(b.close),
                    ),
                ],
          _placeY(base),
          1 / width,
          ghost == null
              ? null
              : [
                  for (final b in ghost)
                    (
                      x: _placeX(b.x),
                      open: _placeY(b.open),
                      high: _placeY(b.high),
                      low: _placeY(b.low),
                      close: _placeY(b.close),
                    ),
                ],
          // The new candles take over through the middle of the zoom.
          ghost == null ? 1 : zoom.fadeAt(t),
        );
      },
    );
  }
}

/// Candles given in pixels, [slot] apart, drawn as the trade chart draws
/// them (hollow rising, filled falling): the old chart's candles fading
/// out mid-zoom. Those left of [plot] are skipped.
void paintCandleBars(
  Canvas canvas,
  List<CandleBar> bars,
  double slot,
  Rect plot,
) {
  final bodyW = math.max(1.5, slot * 0.6);
  final up = Paint()..color = VistaColors.long;
  final down = Paint()..color = VistaColors.short;
  final hollow = Paint()..color = VistaColors.background;
  final outline = Paint()
    ..color = VistaColors.long
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1;
  for (final b in bars) {
    if (b.x + bodyW / 2 < plot.left) continue;
    final rising = b.close <= b.open;
    canvas.drawRect(
      Rect.fromLTRB(b.x - 0.5, b.high, b.x + 0.5, b.low),
      rising ? up : down,
    );
    final top = math.min(b.open, b.close);
    final body = RRect.fromRectAndRadius(
      Rect.fromLTWH(
        b.x - bodyW / 2,
        top,
        bodyW,
        math.max(1.5, math.max(b.open, b.close) - top),
      ),
      const Radius.circular(1),
    );
    if (rising) {
      canvas
        ..drawRRect(body, hollow)
        ..drawRRect(body.deflate(0.5), outline);
    } else {
      canvas.drawRRect(body, down);
    }
  }
}
