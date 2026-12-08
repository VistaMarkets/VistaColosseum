import 'package:decimal/decimal.dart';
import 'package:flutter/foundation.dart';

import '../../api/gateway_client.dart';
import '../assets/assets_repository.dart';
import 'prices_repository.dart';

/// The Phase 1 venues, in the order a screen prefers them.
abstract final class Venues {
  static const order = ['JUPITER', 'GMTRADE', 'PACIFICA', 'PHOENIX'];

  /// A quote older than this is stale, by the device clock.
  static const freshFor = Duration(seconds: 30);

  /// Where the price comes from, in words. "Perps" is never on a spot or
  /// oracle price. Wire tokens don't change.
  static String label(String venue) => switch (venue) {
    'JUPITER' => 'Jupiter spot',
    'GMTRADE' => 'GMTrade (Pyth oracle)',
    'PACIFICA' => 'Pacifica Perps',
    'PHOENIX' => 'Phoenix Perps',
    _ => venue,
  };
}

/// The newest quote per asset and Phase 1 venue. `LivePrices` writes it on
/// every poll; a screen listens to the one venue it chose.
abstract final class VenueQuotes {
  static final _quotes = <String, ValueNotifier<AssetPrice?>>{};

  /// When each quote's timestamp last moved, on [monotonic].
  static final _advancedAt = <String, Duration>{};

  static final _running = Stopwatch()..start();
  static Duration _elapsed() => _running.elapsed;

  /// A clock the device can't set back. Tests replace it.
  @visibleForTesting
  static Duration Function() monotonic = _elapsed;

  static ValueNotifier<AssetPrice?> _at(String asset, String venue) =>
      _quotes.putIfAbsent('$asset|$venue', () => ValueNotifier(null));

  /// [asset]'s quote at [venue], an uppercase token; null until there is one.
  static ValueListenable<AssetPrice?> of(String asset, String venue) =>
      _at(asset, venue);

  /// Records [price], unless it is older than the quote already held: a slow
  /// poll must not move a price backwards. Any venue outside Phase 1
  /// (Hyperliquid) is dropped.
  static void put(AssetPrice price) {
    final venue = price.exchange.toUpperCase();
    if (!Venues.order.contains(venue)) return;
    final quote = _at(price.asset, venue);
    final held = quote.value;
    if (held == null || price.at.isAfter(held.at)) {
      _advancedAt['${price.asset}|$venue'] = monotonic();
    }
    if (held == null || !price.at.isBefore(held.at)) quote.value = price;
  }

  /// How long [asset]'s quote at [venue] has gone without a newer timestamp.
  static Duration heldFor(String asset, String venue) {
    final at = _advancedAt['$asset|$venue'];
    return at == null ? Duration.zero : monotonic() - at;
  }

  /// [venue]'s quote for [asset] as a price, for a screen that needs one at
  /// all times. Keeps the last price once there has been one. Null until then.
  static ValueListenable<Decimal>? priceOf(String asset, String venue) {
    final quote = of(asset, venue);
    return quote.value == null ? null : _QuotePrice(quote);
  }

  /// [asset]'s current quotes by venue.
  static Map<String, AssetPrice> ofAsset(String asset) => {
    for (final venue in Venues.order) venue: ?of(asset, venue).value,
  };

  @visibleForTesting
  static void reset() {
    _quotes.clear();
    _advancedAt.clear();
    monotonic = _elapsed;
    PriceFeedHealth.reset();
  }
}

class _QuotePrice implements ValueListenable<Decimal> {
  _QuotePrice(this._quote) : _last = _quote.value!.price.value;

  final ValueListenable<AssetPrice?> _quote;
  Decimal _last;

  @override
  Decimal get value => _last = _quote.value?.price.value ?? _last;

  @override
  void addListener(VoidCallback listener) => _quote.addListener(listener);

  @override
  void removeListener(VoidCallback listener) => _quote.removeListener(listener);
}

/// Whether the Gateway's prices can be shown at all. A screen stops showing
/// its last price only after two polls in a row got no usable answer (spec
/// §9 item 10). Any other failure, such as a `401` or `429`, keeps the last
/// price, and its age marks it stale. Once unavailable, only a good answer
/// brings a price back: an outage can mix in other errors, and an old price
/// must not flash up between them.
abstract final class PriceFeedHealth {
  /// Bumps on every poll, good or bad: a price's age moves on with no new
  /// quote, and nothing else ticks. It stops with the polls, off screen.
  static final polls = ValueNotifier<int>(0);

  static int _down = 0;

  static bool get unavailable => _down >= 2;

  static void succeeded() {
    _down = 0;
    polls.value++;
  }

  static void failed(Object error) {
    if (_isDown(error)) {
      _down++;
    } else if (!unavailable) {
      _down = 0;
    }
    polls.value++;
  }

  static bool _isDown(Object error) =>
      error is GatewayException &&
      (const {502, 503, 504}.contains(error.status) ||
          (error.status == 0 &&
              const {'timeout', 'network'}.contains(error.error)));

  @visibleForTesting
  static void reset() {
    _down = 0;
    polls.value = 0;
  }
}

/// Whether [error] says the market itself is missing. Only these named tokens
/// do (spec §6.8); any other `404` is unavailable.
bool isMissingMarket(Object error) =>
    error is GatewayException &&
    switch ((error.status, error.error)) {
      (404, 'asset_not_listed') ||
      (400, 'invalid_asset') ||
      (404, 'not_priced_at_venue') => true,
      _ => false,
    };

/// A quote is stale when the Gateway served it from its cache, when its
/// timestamp is older than [Venues.freshFor] by the device clock, or when
/// the timestamp hasn't moved for that long ([heldFor], on a clock the device
/// can't set back). A negative age, from a device clock running behind, is
/// unmeasured: the device clock has no say then.
bool isStaleQuote(AssetPrice quote, DateTime now, Duration heldFor) =>
    quote.servedFromCache ||
    now.difference(quote.at) > Venues.freshFor ||
    heldFor > Venues.freshFor;

/// What a screen says about a quote's age. The stale marker wins over the
/// venue's own age, and no answer here ever claims a price is fresh.
String quoteAgeText(AssetPrice quote, DateTime now, Duration heldFor) {
  String seconds(int ms) => ms < 1000 ? 'under 1s' : '${ms ~/ 1000}s';
  if (quote.servedFromCache) {
    final held = quote.cacheAgeMs;
    return held == null
        ? 'Stale, from cache'
        : 'Stale, from cache ${seconds(held)} old';
  }
  if (isStaleQuote(quote, now, heldFor)) {
    // A device clock running behind understates the age; heldFor can't.
    final age = now.difference(quote.at);
    final known = age > heldFor ? age : heldFor;
    return 'Stale, ${known.inSeconds}s old';
  }
  final upstream = quote.upstreamAgeMs;
  return upstream == null ? 'Age not measured' : 'Age ${seconds(upstream)}';
}

/// The venue a list row shows, chosen when the list opens (the same spec's D16,
/// which checks candles only on the asset page). In [Venues.order], of
/// [priceVenues]: the first with a fresh quote; else the first that quotes,
/// however old; else the first listed, labelled, with no price.
String pickRowVenue(
  List<String> priceVenues,
  Map<String, AssetPrice> quotes,
  DateTime now, {
  Duration Function(String venue)? heldFor,
}) {
  final venues = [
    for (final v in Venues.order)
      if (priceVenues.contains(v)) v,
  ];
  bool fresh(String v) {
    final q = quotes[v];
    return q != null &&
        !isStaleQuote(q, now, heldFor?.call(v) ?? Duration.zero);
  }

  return venues.where(fresh).firstOrNull ??
      venues.where(quotes.containsKey).firstOrNull ??
      priceVenues.first;
}

/// The venue an asset page shows, chosen when it opens from [quotes] by venue
/// (VBE's #887 spec, D16). In [Venues.order]: the first with a fresh
/// quote and recent candles; else the first fresh; else the first that quotes,
/// however old. With no quote, in the detail's own order: the first with
/// candles; else the first listed.
String pickVenue(
  AssetDetail detail,
  Map<String, AssetPrice> quotes,
  DateTime now, {
  Duration Function(String venue)? heldFor,
}) {
  final venues = [
    for (final v in Venues.order)
      if (detail.atVenue(v) != null) v,
  ];
  bool fresh(String v) {
    final q = quotes[v];
    return q != null &&
        !isStaleQuote(q, now, heldFor?.call(v) ?? Duration.zero);
  }

  return venues
          .where(
            (v) =>
                fresh(v) &&
                detail.atVenue(v)!.hasRecentCandles(detail.settledEdge),
          )
          .firstOrNull ??
      venues.where(fresh).firstOrNull ??
      venues.where(quotes.containsKey).firstOrNull ??
      detail.byVenue.where((v) => v.lastCandleAt != null).firstOrNull?.venue ??
      detail.summary.priceVenues.first;
}
