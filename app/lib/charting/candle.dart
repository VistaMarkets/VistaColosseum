import 'dart:math' as math;

import 'package:decimal/decimal.dart';
import 'package:flutter/foundation.dart';

/// One trading period in absolute prices, stamped with the time it opened.
@immutable
class Candle {
  const Candle(
    this.time,
    this.open,
    this.high,
    this.low,
    this.close, {
    this.minuteCount,
    this.complete = true,
    this.exactOpen,
    this.exactClose,
  });

  final DateTime time;
  final double open;
  final double high;
  final double low;
  final double close;

  /// How many stored 1-minute candles went into this one, from the Gateway.
  /// Null on the demo's generated history.
  final int? minuteCount;

  /// False while the Gateway's bucket is still open.
  final bool complete;

  /// [open] and [close] as the Gateway sent them, for the figures printed on
  /// the chart. Null on the demo's generated history, which only has doubles.
  final Decimal? exactOpen;
  final Decimal? exactClose;

  bool get rising => close >= open;

  /// This candle after a trade at [price]: the close moves and the range
  /// widens if the price breaks out of it.
  Candle trade(double price, {Decimal? exact}) => Candle(
    time,
    open,
    math.max(high, price),
    math.min(low, price),
    price,
    minuteCount: minuteCount,
    complete: complete,
    exactOpen: exactOpen,
    exactClose: exact,
  );
}

/// Lowest low and highest high across [candles].
(double, double) priceRange(Iterable<Candle> candles) {
  var lo = double.infinity;
  var hi = double.negativeInfinity;
  for (final c in candles) {
    lo = math.min(lo, c.low);
    hi = math.max(hi, c.high);
  }
  return (lo, hi);
}
