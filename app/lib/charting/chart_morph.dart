/// How a chart reshapes when its timeframe changes: from what it drew into
/// what it draws next, over [VistaMotion.morph], rather than jumping. Lines
/// and candles share these blends, so every chart in the app reshapes the
/// same way (Portfolio's balance, the trade page's line and candles, a
/// trader market's line).
///
/// Both are blended across the chart's width: the new chart's x positions
/// stay where they are, and each point's height travels from the old
/// chart's height at that x. A chart of any length blends into one of any
/// other length. Positions are best passed as shares of the plot, so a new
/// price scale doesn't make the start jump.
///
/// When both charts know how much time they cover and both end now, the
/// change is a zoom instead ([ChartZoom]): one camera moves from the old
/// window to the new one, so a longer timeframe pulls back with the old
/// chart shrinking into its stretch at the right edge and the earlier
/// history sliding in from the left, and a shorter one pushes in the same
/// way reversed (owner, 2026-12-03).
library;

import 'dart:math' as math;

import 'package:flutter/animation.dart';

/// [from]'s height at each of [to]'s x positions, blended [t] of the way to
/// [to]'s own. Both run left to right.
List<Offset> blendLine(List<Offset> from, List<Offset> to, double t) {
  if (from.isEmpty) return to;
  double yAt(double x) {
    if (x <= from.first.dx) return from.first.dy;
    for (var i = 1; i < from.length; i++) {
      final b = from[i];
      if (x <= b.dx) {
        final a = from[i - 1];
        final f = b.dx == a.dx ? 0.0 : (x - a.dx) / (b.dx - a.dx);
        return a.dy + (b.dy - a.dy) * f;
      }
    }
    return from.last.dy;
  }

  return [for (final p in to) Offset(p.dx, yAt(p.dx) + (p.dy - yAt(p.dx)) * t)];
}

/// One candle as a chart draws it: its centre's x, and the heights of its
/// open, high, low and close.
typedef CandleBar = ({
  double x,
  double open,
  double high,
  double low,
  double close,
});

/// Each of [to]'s candles grown out of the [from] candle nearest its x,
/// [t] of the way: the candles on screen stretch and settle into the new
/// ones. Both run left to right.
List<CandleBar> blendBars(List<CandleBar> from, List<CandleBar> to, double t) {
  if (from.isEmpty) return to;
  double mix(double a, double b) => a + (b - a) * t;
  var j = 0;
  return [
    for (final b in to)
      () {
        while (j + 1 < from.length &&
            (from[j + 1].x - b.x).abs() <= (from[j].x - b.x).abs()) {
          j++;
        }
        final a = from[j];
        return (
          x: b.x,
          open: mix(a.open, b.open),
          high: mix(a.high, b.high),
          low: mix(a.low, b.low),
          close: mix(a.close, b.close),
        );
      }(),
  ];
}

/// What a chart has on screen, as shares of its plot (0 to 1 across and
/// down): its line and its candles. Handed from one chart to another so the
/// arriving one grows out of the leaving one, as a timeframe change does
/// within one chart: the Home card's replay and its history charts trade
/// these when the timeframe ladder crosses between them.
class ChartShape {
  const ChartShape({required this.points, required this.bars, this.span});

  /// A candle chart's shape; its line runs through the closes.
  factory ChartShape.ofBars(List<CandleBar> bars, {Duration? span}) =>
      ChartShape(
        points: [for (final b in bars) Offset(b.x, b.close)],
        bars: bars,
        span: span,
      );

  /// A line's shape; its candles run point to point, wickless.
  factory ChartShape.ofPoints(List<Offset> points, {Duration? span}) =>
      ChartShape(
        span: span,
        points: points,
        bars: [
          for (var i = 1; i < points.length; i++)
            (
              x: (points[i - 1].dx + points[i].dx) / 2,
              open: points[i - 1].dy,
              high: points[i - 1].dy < points[i].dy
                  ? points[i - 1].dy
                  : points[i].dy,
              low: points[i - 1].dy > points[i].dy
                  ? points[i - 1].dy
                  : points[i].dy,
              close: points[i].dy,
            ),
        ],
      );

  final List<Offset> points;
  final List<CandleBar> bars;

  /// How much time the plot's width covers, ending now; null when unknown,
  /// and the change is then a reshape rather than a zoom.
  final Duration? span;
}

/// The camera of a zoom from a chart covering one span of time to one
/// covering another, both ending at the plot's right edge.
class ChartZoom {
  /// From a window [from] long to one [to] long; a plain reshape when
  /// either is unknown.
  factory ChartZoom(Duration? from, Duration? to) {
    if (from == null || to == null || from <= Duration.zero) {
      return const ChartZoom._(1);
    }
    if (to <= Duration.zero) return const ChartZoom._(1);
    return ChartZoom._(
      (from.inMilliseconds / to.inMilliseconds).clamp(1 / _maxRatio, _maxRatio),
    );
  }

  /// The furthest one zoom travels. A call of hours to a year is a
  /// thousandfold; the camera covers the last 16 times of it, which the
  /// crossfade carries, rather than spend the zoom on one candle.
  static const double _maxRatio = 16;

  const ChartZoom._(this.ratio);

  /// The old window's length as a share of the new one's: under 1 pulls
  /// back, over 1 pushes in.
  final double ratio;

  bool get zooms => ratio != 1;

  /// How far the new candles have taken over from the old ones [t] of the
  /// way: whichever set the camera magnifies, drawn at its time's width,
  /// stays faint, so neither lands as blocks over the other. Pulling back
  /// the new ones wait until the camera is under way; pushing in the old
  /// ones give way early.
  double fadeAt(double t) =>
      (ratio < 1 ? _late : _early).transform(t.clamp(0.0, 1.0));

  static const Curve _late = Interval(0.3, 0.9, curve: Curves.easeInOut);
  static const Curve _early = Interval(0, 0.45, curve: Curves.easeInOut);

  /// How much of the new window is on screen [t] of the way: the old
  /// window's share at the start, all of it at the end. Geometric, so the
  /// zoom keeps one pace however far it goes.
  double widthAt(double t) => math.pow(ratio, 1 - t).toDouble();

  /// The new chart's [points], seen through the camera [t] of the way.
  List<Offset> arriving(List<Offset> points, double t) =>
      _scale(points, 1 / widthAt(t));

  /// The old chart's [points], seen through the camera [t] of the way.
  List<Offset> leaving(List<Offset> points, double t) =>
      _scale(points, ratio / widthAt(t));

  List<CandleBar> arrivingBars(List<CandleBar> bars, double t) =>
      _scaleBars(bars, 1 / widthAt(t));

  List<CandleBar> leavingBars(List<CandleBar> bars, double t) =>
      _scaleBars(bars, ratio / widthAt(t));

  static double _x(double x, double k) => 1 - (1 - x) * k;

  static List<Offset> _scale(List<Offset> points, double k) =>
      k == 1 ? points : [for (final p in points) Offset(_x(p.dx, k), p.dy)];

  static List<CandleBar> _scaleBars(List<CandleBar> bars, double k) => k == 1
      ? bars
      : [
          for (final b in bars)
            (
              x: _x(b.x, k),
              open: b.open,
              high: b.high,
              low: b.low,
              close: b.close,
            ),
        ];
}

/// Where a chart leaves its [ChartShape] each time it draws, for whoever
/// switches away from it to read at that moment. Not a listenable: nothing
/// rebuilds when it changes.
class ChartShapeProbe {
  ChartShape? shape;
}
