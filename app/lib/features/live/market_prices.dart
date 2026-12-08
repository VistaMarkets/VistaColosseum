import 'package:decimal/decimal.dart';
import 'package:flutter/foundation.dart';

import '../../charting/price_scale.dart' as scale;
import '../../core/numeric/decimal_ops.dart';
import '../market/trader_market_mock.dart';
import 'live_feed.dart';
import '../people/trader_roster.dart';

/// One price per market, shared by every screen that shows it: Home cards,
/// trade pages, Explore rows and rail, positions, open orders and profile
/// holdings. Each market has a single simulated live feed, so any two
/// screens always agree. Assets are keyed by ticker, trader markets by
/// handle. Simulated, except asset prices in live mode (`LivePrices`).
/// Prices are money (#4): every one is a Decimal, and a screen turns it into
/// a double only to draw it.
abstract final class MarketPrices {
  static final Map<String, String> _base = {
    'BTC': '67412',
    'ETH': '2968.40',
    'SOL': '214.90',
    'ARB': '1.04',
    'AVAX': '38.20',
    // Every trader's market, from the one roster.
    for (final t in TraderRoster.all) t.handle: t.price,
  };

  /// The asset tickers; every other key is a trader market (a handle).
  /// Only these five have the shared price feed the Gateway's median writes
  /// (`LivePrices`); any other asset the catalog lists has only the Gateway's
  /// per-venue quotes (`VenueQuotes`).
  static const assets = ['BTC', 'ETH', 'SOL', 'ARB', 'AVAX'];

  /// The price each market opens the session at. The user's own trader
  /// market opens at its cap's unit price (`TraderMarketMock.own`).
  static Decimal base(String symbol) => symbol == TraderMarketMock.own
      ? TraderMarketMock.ownUnitPrice
      : d(_base[symbol] ?? '0');

  /// The feed key and tick size behind [of], for widgets that take a key
  /// (such as `LiveUsd`) so they read the same feed.
  static String feedKey(String symbol) => 'price:$symbol';
  static Decimal step(String symbol) => base(symbol) * d('0.0004');

  /// The market's live price, moving at the places it is shown.
  static ValueListenable<Decimal> of(String symbol) {
    final base = MarketPrices.base(symbol);
    return LiveFeed.watch(
      feedKey(symbol),
      base,
      step(symbol),
      scale: decimalsOf(base),
    );
  }

  /// The live price right now.
  static Decimal now(String symbol) => of(symbol).value;

  /// [of] as a double, for a chart that animates the price. Only drawn.
  static ValueListenable<double> pixelsOf(String symbol) => _Pixels(of(symbol));

  /// Decimal places for a price: cents, or four places under a dollar.
  /// [compact] drops the cents on four-figure prices, as lists show them.
  static int decimalsOf(Decimal price, {bool compact = false}) {
    if (price < Decimal.one) return 4;
    if (compact && price >= d('1000')) return 0;
    return 2;
  }

  /// [decimalsOf] for a figure that is only drawn, as a double.
  static int decimalsFor(double price, {bool compact = false}) {
    if (price < 1) return 4;
    if (compact && price >= 1000) return 0;
    return 2;
  }

  /// "$67,412", "$214.90" or "$0.4400" (compact), for lists and tags.
  static String format(double price, {bool compact = false}) =>
      formatUsd(price, decimals: decimalsFor(price, compact: compact));

  /// [format] for an exact price, rounded once as a Decimal.
  static String formatDecimal(Decimal price, {bool compact = false}) {
    final places = decimalsOf(price, compact: compact);
    return formatUsd(toPixels(price, scale: places), decimals: places);
  }

  /// A Gateway quote, any asset's: [formatDecimal], except that under a dollar
  /// it keeps four significant figures, so a small price never prints as zero
  /// (the most places it goes to is [scale.maxPricePlaces]). The app's shared
  /// formats keep four places until Home and the ticket take the
  /// catalog.
  static String formatQuote(Decimal price, {bool compact = false}) {
    final places = price < Decimal.one
        ? scale.exactSubDollarPlaces(price)
        : decimalsOf(price, compact: compact);
    // Rounded once as a Decimal and printed from it, with no double between.
    final rounded = price.round(scale: places);
    return '${rounded < Decimal.zero ? '−' : ''}'
        '\$${scale.groupDecimal(rounded.abs(), places)}';
  }

  /// [price] rounded to the places [format] prints it, for a figure that is
  /// compared or settled on as the screen shows it.
  static Decimal shown(Decimal price, {bool compact = false}) =>
      price.round(scale: decimalsOf(price, compact: compact));
}

/// A Decimal feed seen as a double, for drawing: listeners are the feed's.
class _Pixels implements ValueListenable<double> {
  _Pixels(this._feed);

  final ValueListenable<Decimal> _feed;

  @override
  double get value => toPixels(_feed.value);

  @override
  void addListener(VoidCallback listener) => _feed.addListener(listener);

  @override
  void removeListener(VoidCallback listener) => _feed.removeListener(listener);
}
