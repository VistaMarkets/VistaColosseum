import 'package:decimal/decimal.dart';
import 'package:flutter/foundation.dart';

import 'candle.dart';

/// A price and the instant it was quoted, for [LiveCandles.settled]: as a
/// double to draw it and exact to print it.
typedef TimedPrice = ({double price, Decimal exact, DateTime at});

/// A candle series that follows a live price.
///
/// In the demo's series, every price update trades into the newest candle, so
/// the figure printed above a chart and the chart's last candle are the same
/// number. After [updatesPerCandle] updates the candle closes and a new one
/// opens at that price, one [period] later; the oldest drops off so the window
/// keeps its length. Time is compressed (a 15m candle closes after a few
/// updates) so the demo visibly moves. [LiveCandles.settled] is the Gateway's,
/// and does none of the closing and opening.
class LiveCandles extends ChangeNotifier {
  LiveCandles({
    required List<Candle> seed,
    required this.period,
    required ValueListenable<double> price,
    this.updatesPerCandle = 5,
  }) : assert(seed.isNotEmpty),
       _price = price,
       _quote = null,
       _window = seed.length,
       _candles = [...seed] {
    // Start the forming candle at the live price, not the seed's close.
    _candles.last = _candles.last.trade(price.value);
    price.addListener(_onPrice);
  }

  /// The Gateway's candles: nothing is invented. [quote] is the chosen
  /// venue's price. It trades only into a newest candle that is still open,
  /// and only if it was quoted inside that candle's bucket, so no candle
  /// opens here; new ones come from the page's re-read.
  LiveCandles.settled({
    required List<Candle> seed,
    required this.period,
    required ValueListenable<TimedPrice?> quote,
  }) : assert(seed.isNotEmpty),
       updatesPerCandle = 0,
       _price = null,
       _quote = quote,
       _window = seed.length,
       _candles = [...seed] {
    _tradeQuote();
    quote.addListener(_onQuote);
  }

  final Duration period;
  final int updatesPerCandle;
  final ValueListenable<double>? _price;
  final ValueListenable<TimedPrice?>? _quote;
  final int _window;
  final List<Candle> _candles;
  int _updates = 0;

  /// Bumped on every change, for painters to compare against.
  int revision = 0;

  List<Candle> get candles => List.unmodifiable(_candles);

  void _onPrice() {
    final p = _price!.value;
    _candles.last = _candles.last.trade(p);
    if (++_updates >= updatesPerCandle) {
      _updates = 0;
      _candles.add(Candle(_candles.last.time.add(period), p, p, p, p));
      if (_candles.length > _window) _candles.removeAt(0);
    }
    revision++;
    notifyListeners();
  }

  bool _tradeQuote() {
    final q = _quote!.value;
    final newest = _candles.last;
    if (q == null || newest.complete) return false;
    if (q.at.isBefore(newest.time)) return false;
    if (!q.at.isBefore(newest.time.add(period))) return false;
    _candles.last = newest.trade(q.price, exact: q.exact);
    return true;
  }

  void _onQuote() {
    if (!_tradeQuote()) return;
    revision++;
    notifyListeners();
  }

  @override
  void dispose() {
    _price?.removeListener(_onPrice);
    _quote?.removeListener(_onQuote);
    super.dispose();
  }
}
