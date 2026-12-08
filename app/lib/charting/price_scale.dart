import 'dart:math' as math;
import 'dart:ui';

import 'package:decimal/decimal.dart';

import 'candle.dart';

/// Maps prices to heights inside a plot rectangle and back.
///
/// Anything drawn over a chart (grid, labels, the last-price line) goes
/// through the same scale as the candles, so it lands where they say it is.
class PriceScale {
  const PriceScale(this.min, this.max);

  /// Fits [candles] with a fraction of their range left empty above
  /// ([headroom]) and below ([footroom]).
  factory PriceScale.fit(
    Iterable<Candle> candles, {
    double headroom = 0.045,
    double footroom = 0.02,
  }) {
    var (lo, hi) = priceRange(candles);
    if (!lo.isFinite) return const PriceScale(0, 1);
    final size = math.max(lo.abs(), hi.abs());
    if (hi - lo < size * 1e-9 || hi == lo) {
      // A flat series still needs a range to draw into.
      final pad = size == 0 ? 1.0 : size * 0.001;
      lo -= pad;
      hi += pad;
    }
    final span = hi - lo;
    return PriceScale(lo - span * footroom, hi + span * headroom);
  }

  final double min;
  final double max;

  double yFor(double price, Rect plot) =>
      plot.bottom - (price - min) / (max - min) * plot.height;

  double priceAt(double y, Rect plot) =>
      min + (plot.bottom - y) / plot.height * (max - min);
}

/// Gridline prices: multiples of a 1, 2, 2.5 or 5 step (times a power of
/// ten) inside [min]..[max], using the finest step that yields no more than
/// [maxTicks] lines. Returns the prices and the step.
(List<double>, double) roundTicks(double min, double max, {int maxTicks = 7}) {
  if (!(max > min) || maxTicks < 1) return (const [], 0);
  // Counting in whole steps keeps float drift out of the labels.
  int first(double step) => (min / step - 1e-9).ceil();
  int last(double step) => (max / step + 1e-9).floor();

  final raw = (max - min) / maxTicks;
  var e = (math.log(raw) / math.ln10).floor();
  for (; ; e++) {
    for (final m in const [1.0, 2.0, 2.5, 5.0]) {
      final step = m * math.pow(10, e);
      final lo = first(step);
      final hi = last(step);
      if (hi - lo + 1 <= maxTicks) {
        return ([for (var i = lo; i <= hi; i++) i * step], step);
      }
    }
  }
}

/// Decimal places needed to write multiples of [step] exactly.
int decimalsFor(double step) {
  for (var d = 0; d < maxPricePlaces; d++) {
    final scaled = step * math.pow(10, d);
    final whole = scaled.roundToDouble();
    if (whole > 0 && (scaled - whole).abs() < whole * 1e-6) return d;
  }
  return maxPricePlaces;
}

/// The most places a price prints to: as far as a double can write.
const maxPricePlaces = 20;

/// Places for a price under a dollar: at least four, and enough for four
/// significant figures, so a small price never prints as zero, as far as
/// [maxPricePlaces].
int exactSubDollarPlaces(Decimal price) {
  final p = price.abs();
  if (p == Decimal.zero) return 4;
  var places = 4;
  var floor = Decimal.parse('0.1');
  while (p < floor && places < maxPricePlaces) {
    places++;
    floor = floor * Decimal.parse('0.1');
  }
  return places;
}

/// [value] with thousands separators and [decimals] places, no currency
/// sign: 67412.5 → "67,412.50".
String groupDigits(double value, int decimals) =>
    _grouped(value.abs().toStringAsFixed(decimals), negative: value < 0);

/// [groupDigits] for an exact price, rounded once as a Decimal.
String groupDecimal(Decimal value, int decimals) => _grouped(
  value.abs().round(scale: decimals).toStringAsFixed(decimals),
  negative: value < Decimal.zero,
);

String _grouped(String fixed, {required bool negative}) {
  final dot = fixed.indexOf('.');
  final whole = dot < 0 ? fixed : fixed.substring(0, dot);
  final buf = StringBuffer(negative ? '−' : '');
  for (var i = 0; i < whole.length; i++) {
    if (i > 0 && (whole.length - i) % 3 == 0) buf.write(',');
    buf.write(whole[i]);
  }
  if (dot >= 0) buf.write(fixed.substring(dot));
  return buf.toString();
}
