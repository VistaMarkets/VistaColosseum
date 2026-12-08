import 'package:decimal/decimal.dart';
import 'package:flutter/foundation.dart';

import '../live/market_prices.dart';
import '../market/trader_market_screen.dart';
import '../people/trader_roster.dart';
import '../portfolio/portfolio_mock.dart';
import '../settings/settings_state.dart';
import '../trade/asset_trade_screen.dart';
import 'notifications_screen.dart';

/// One price alert: [symbol] reaching [price] from [rises] side, once or
/// [everyTime].
@immutable
class PriceAlert {
  const PriceAlert({
    required this.id,
    required this.symbol,
    required this.price,
    required this.rises,
    required this.everyTime,
  });

  final String id;
  final String symbol;

  /// The level as typed, exactly (#4).
  final Decimal price;

  /// True when it waits for the price to rise to [price] (it was set
  /// above the market), false when it waits for a fall.
  final bool rises;

  /// Every time re-arms once the price is back on the other side; once
  /// is removed when it fires.
  final bool everyTime;

  /// "SOL rises to $220.00".
  String get title =>
      '$symbol ${rises ? 'rises' : 'falls'} to '
      '${MarketPrices.formatDecimal(price)}';

  /// "SOL rose to $220.00", once it has.
  String get firedTitle =>
      '$symbol ${rises ? 'rose' : 'fell'} to ${MarketPrices.formatDecimal(price)}';
}

/// The user's price alerts, set from an asset's bell and listed (with
/// delete) in Settings. Watches each alert's market: reaching the price
/// leaves a Positions note that opens the asset. Silenced by the Positions
/// switch.
///
/// Held on the device and checked against the app's prices, demo only:
/// a real account's alerts are subscriptions on the backend
/// (vbe#312), which pushes them while the app is closed.
abstract final class PriceAlerts {
  static final all = ValueNotifier<List<PriceAlert>>(const []);

  /// Every-time alerts that fired and wait to be back across their price.
  static final _spent = <String>{};

  static final _listening = <String, VoidCallback>{};
  static int _next = 0;

  /// Why [price] can't be an alert on [symbol] now, or null. Now is the
  /// price as the screen shows it, which is what an
  /// alert is set against and fires on.
  static String? problem(String symbol, Decimal? price) {
    if (price == null || price <= Decimal.zero) {
      return 'Enter a price';
    }
    if (price == MarketPrices.shown(MarketPrices.now(symbol))) {
      return 'Pick a price above or below now';
    }
    return null;
  }

  /// Sets an alert at [price], rising or falling to it from where the
  /// market is now.
  static PriceAlert add(
    String symbol,
    Decimal price, {
    bool everyTime = false,
  }) {
    final alert = PriceAlert(
      id: 'alert-${_next++}',
      symbol: symbol,
      price: price,
      rises: price > MarketPrices.shown(MarketPrices.now(symbol)),
      everyTime: everyTime,
    );
    all.value = List.unmodifiable([...all.value, alert]);
    return alert;
  }

  static void remove(PriceAlert alert) {
    _spent.remove(alert.id);
    all.value = List.unmodifiable([
      for (final a in all.value)
        if (a.id != alert.id) a,
    ]);
  }

  static void start() {
    all.addListener(_follow);
    _follow();
  }

  /// One price listener per market with an alert.
  static void _follow() {
    final symbols = {for (final a in all.value) a.symbol};
    for (final s in [..._listening.keys]) {
      if (!symbols.contains(s)) {
        MarketPrices.of(s).removeListener(_listening.remove(s)!);
      }
    }
    for (final s in symbols) {
      if (_listening.containsKey(s)) continue;
      void listener() => check(s);
      _listening[s] = listener;
      MarketPrices.of(s).addListener(listener);
    }
  }

  /// Checks [symbol]'s alerts at [mark] (its live price unless given), as
  /// the screen shows it.
  static void check(String symbol, {Decimal? mark}) {
    final price = MarketPrices.shown(mark ?? MarketPrices.now(symbol));
    for (final a in [...all.value]) {
      if (a.symbol != symbol) continue;
      final reached = a.rises ? price >= a.price : price <= a.price;
      if (!reached) {
        _spent.remove(a.id); // back across: an every-time alert re-arms
        continue;
      }
      if (_spent.contains(a.id)) continue;
      if (a.everyTime) {
        _spent.add(a.id);
      } else {
        remove(a);
      }
      _note(a, price);
    }
  }

  static void _note(PriceAlert a, Decimal price) {
    if (!(SettingsState.notify.value['positions'] ?? true)) return;
    Notifications.add(
      Note(
        kind: NoteKind.positions,
        lead: a.firedTitle,
        rest: '   your price alert',
        detail: 'now ${MarketPrices.formatDecimal(price)}',
        age: 'now',
        open: () =>
            a.symbol == PortfolioMock.handle ||
                TraderRoster.of(a.symbol) != null
            ? TraderMarketScreen.route(a.symbol)
            : AssetTradeScreen.route(a.symbol),
      ),
    );
  }

  @visibleForTesting
  static void reset() {
    all.removeListener(_follow);
    for (final MapEntry(key: s, value: l) in _listening.entries) {
      MarketPrices.of(s).removeListener(l);
    }
    _listening.clear();
    _spent.clear();
    all.value = const [];
    _next = 0;
  }
}
