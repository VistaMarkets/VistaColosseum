import 'dart:math' as math;

import 'candle.dart';

/// A made-up but repeatable price path for one market: a single function of
/// time that every chart interval samples, so 1m, 15m and 1D agree on where
/// the price was at any moment, and a point pinned at a price and time (a
/// caller's entry) sits on the chart whatever the interval.
///
/// The log price is a sum of sine waves with seeded phases and periods from
/// minutes to months, sized like a random walk (moves grow with the square
/// root of time) and scaled so a 15-minute move is about
/// [volatilityPer15m]. It ends exactly on [last] at [now], and passes
/// exactly through each of [anchors]. Simulated; not market data.
class PricePath {
  PricePath({
    required String key,
    required this.last,
    required this.now,
    List<(DateTime, double)> anchors = const [],
    double volatilityPer15m = 0.0012,
  }) {
    final rng = math.Random(
      key.codeUnits.fold<int>(17, (h, c) => (h * 31 + c) & 0x7fffffff),
    );
    // Periods from 3 minutes to ~120 days, evenly spaced on a log scale.
    const n = 36;
    const shortest = 3.0;
    const longest = 120 * 1440.0;
    for (var k = 0; k < n; k++) {
      final p = shortest * math.pow(longest / shortest, k / (n - 1));
      _periods.add(p);
      _amps.add(math.sqrt(p));
      _phases.add(rng.nextDouble() * 2 * math.pi);
    }
    // Scale to the wanted 15-minute move: the spread of 15-minute changes
    // over a long stretch of the unscaled path.
    var sum = 0.0;
    const samples = 400;
    for (var i = 0; i < samples; i++) {
      final s = i * 97.0;
      final dlt = _raw(s + 15) - _raw(s);
      sum += dlt * dlt;
    }
    _scale = volatilityPer15m / math.sqrt(sum / samples);
    _zero = _raw(0) * _scale;

    // Each anchor's gap from the bare path, joined by straight lines back to
    // nothing at now and, past the oldest, fading out over as long again.
    final points = <(double, double)>[(0, 0)];
    final sorted = [
      for (final (t, price) in anchors)
        if (now.difference(t).inSeconds >= 60 && price > 0) (t, price),
    ]..sort((a, b) => b.$1.compareTo(a.$1));
    for (final (t, price) in sorted) {
      final s = _minutesBefore(t);
      if (s <= points.last.$1) continue;
      points.add((s, math.log(price / last) - _bare(s)));
    }
    if (points.length > 1) {
      final oldest = points.last.$1;
      points.add((oldest + math.max(60.0, oldest), 0));
    }
    _corrections = points;
    _anchors = sorted;
  }

  /// The price at [now].
  final double last;
  final DateTime now;

  final _periods = <double>[];
  final _amps = <double>[];
  final _phases = <double>[];
  late final double _scale;
  late final double _zero;
  late final List<(double, double)> _corrections;

  /// Every anchor, newest first. Two at one moment can't both be on the
  /// path: it passes through the first, and candles take in both.
  late final List<(DateTime, double)> _anchors;

  double _minutesBefore(DateTime t) => now.difference(t).inSeconds / 60;

  /// The unscaled wave sum, [s] minutes before now.
  double _raw(double s) {
    var v = 0.0;
    for (var k = 0; k < _periods.length; k++) {
      v += _amps[k] * math.sin(2 * math.pi * s / _periods[k] + _phases[k]);
    }
    return v;
  }

  /// The log return from [last], before anchoring: zero at now.
  double _bare(double s) => _raw(s) * _scale - _zero;

  /// The anchors' correction [s] minutes before now.
  double _correction(double s) {
    final c = _corrections;
    for (var i = 1; i < c.length; i++) {
      final (s0, v0) = c[i - 1];
      final (s1, v1) = c[i];
      if (s <= s1) return v0 + (v1 - v0) * (s - s0) / (s1 - s0);
    }
    return 0;
  }

  /// The price at [t] (never after now).
  double at(DateTime t) {
    final s = math.max(0.0, _minutesBefore(t));
    return last * math.exp(_bare(s) + _correction(s));
  }

  /// [count] candles of [period], the newest opening at [end]. Each opens on
  /// the previous close; the newest closes at now, on [last]. Highs and lows
  /// take in every anchor inside the candle, so a pinned point is always
  /// within its candle.
  List<Candle> candles({
    required Duration period,
    required DateTime end,
    int count = 40,
  }) {
    const steps = 16;
    return [
      for (var i = 0; i < count; i++)
        () {
          final open = end.subtract(period * (count - 1 - i));
          var close = open.add(period);
          if (close.isAfter(now)) close = now;
          if (close.isBefore(open)) close = open;
          final o = at(open);
          final c = i == count - 1 ? last : at(close);
          var hi = math.max(o, c);
          var lo = math.min(o, c);
          final span = close.difference(open);
          for (var k = 1; k < steps; k++) {
            final p = at(open.add(span * (k / steps)));
            hi = math.max(hi, p);
            lo = math.min(lo, p);
          }
          for (final (t, p) in _anchors) {
            // The newest candle also holds an anchor at now.
            final inside =
                !t.isBefore(open) &&
                (t.isBefore(close) || i == count - 1 && !t.isAfter(close));
            if (inside) {
              hi = math.max(hi, p);
              lo = math.min(lo, p);
            }
          }
          return Candle(open, o, hi, lo, c);
        }(),
    ];
  }
}
