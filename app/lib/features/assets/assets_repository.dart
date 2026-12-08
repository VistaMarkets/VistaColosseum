import 'package:flutter/foundation.dart';

import '../../api/wire_decimal.dart';
import '../../charting/charting.dart';
import '../../core/numeric/decimal_ops.dart';
import '../calls/calls_store.dart';
import '../live/market_prices.dart';
import '../trade/trade_mock.dart';

/// Candle lengths the Gateway serves, in the contract's spelling
/// (`GET /v1/assets/{assetId}/candles?granularity=`).
enum CandleGranularity {
  m1('1m', Duration(minutes: 1)),
  m3('3m', Duration(minutes: 3), contract: false),
  m5('5m', Duration(minutes: 5)),
  m15('15m', Duration(minutes: 15)),
  m30('30m', Duration(minutes: 30), contract: false),
  h1('1h', Duration(hours: 1)),
  h2('2h', Duration(hours: 2), contract: false),
  h4('4h', Duration(hours: 4)),
  h8('8h', Duration(hours: 8), contract: false),
  h12('12h', Duration(hours: 12), contract: false),
  d1('1d', Duration(days: 1)),
  d3('3d', Duration(days: 3), contract: false),
  // The Gateway answers `1w` with 400 invalid_granularity (spec D2 defers it).
  w1('1w', Duration(days: 7), contract: false),
  mo1('1mo', Duration(days: 30), contract: false);

  const CandleGranularity(this.wire, this.period, {this.contract = true});

  final String wire;
  final Duration period;

  /// The Gateway serves it (`/v1/assets/{id}/candles`); the rest are
  /// drawn from the demo's price history only, so a live chart doesn't
  /// offer them.
  final bool contract;

  /// The granularity behind one of the chart's interval chips
  /// ([TradeMock.intervals]).
  static CandleGranularity ofInterval(int index) =>
      values.firstWhere((g) => g.period == TradeMock.periods[index]);
}

/// One listed asset (`CatalogAsset` in VBE's `docs/api/gateway-openapi.yaml`).
class AssetSummary {
  const AssetSummary({
    required this.assetId,
    required this.symbol,
    required this.name,
    required this.priceVenues,
    this.maxLeverage,
    this.isFollowedByMe = false,
    this.iconUrl,
  });

  factory AssetSummary.fromJson(Map<String, dynamic> j) => AssetSummary(
    assetId: j['assetId'] as String,
    symbol: j['symbol'] as String,
    name: j['name'] as String,
    iconUrl: j['iconUrl'] as String?,
    maxLeverage: WireDecimal.parseOrNull(j['maxLeverage']),
    priceVenues: [for (final v in j['priceVenues'] as List) v as String],
    isFollowedByMe: j['isFollowedByMe'] as bool? ?? false,
  );

  final String assetId;
  final String symbol;
  final String name;
  final String? iconUrl;

  /// Null: the catalog has no source for it (VBE #311).
  final WireDecimal? maxLeverage;

  /// The venues that price this asset, as uppercase tokens (`JUPITER`, ...).
  /// Echoed back as received, never composed.
  final List<String> priceVenues;

  /// False from the catalog; following is VBE #882's.
  final bool isFollowedByMe;
}

/// A page of [AssetSummary]s; [nextCursor] is null on the last page.
class AssetsPage {
  const AssetsPage(this.items, this.nextCursor);

  final List<AssetSummary> items;
  final String? nextCursor;
}

/// One venue's last 24 hours of stored candles (`range24h` on the wire).
class AssetRange24h {
  const AssetRange24h({
    required this.low,
    required this.high,
    required this.from,
    required this.to,
    required this.minuteCount,
  });

  factory AssetRange24h.fromJson(Map<String, dynamic> j) => AssetRange24h(
    low: WireDecimal.parse(j['low']),
    high: WireDecimal.parse(j['high']),
    from: DateTime.parse(j['from'] as String),
    to: DateTime.parse(j['to'] as String),
    minuteCount: j['minuteCount'] as int,
  );

  final WireDecimal low;
  final WireDecimal high;
  final DateTime from;
  final DateTime to;

  /// How many of the day's 1440 minutes had a candle.
  final int minuteCount;
}

/// What one venue's stored candles say about an asset (`AssetVenueDetail`).
class AssetVenueDetail {
  const AssetVenueDetail({
    required this.venue,
    this.range24h,
    this.firstCandleAt,
    this.lastCandleAt,
  });

  factory AssetVenueDetail.fromJson(Map<String, dynamic> j) {
    final range = j['range24h'] as Map<String, dynamic>?;
    return AssetVenueDetail(
      venue: j['venue'] as String,
      range24h: range == null ? null : AssetRange24h.fromJson(range),
      firstCandleAt: _instantOrNull(j['firstCandleAt']),
      lastCandleAt: _instantOrNull(j['lastCandleAt']),
    );
  }

  static DateTime? _instantOrNull(Object? v) =>
      v == null ? null : DateTime.parse(v as String);

  final String venue;
  final AssetRange24h? range24h;
  final DateTime? firstCandleAt;
  final DateTime? lastCandleAt;

  /// Whether the newest candle is within 5 minutes of [settledEdge].
  bool hasRecentCandles(DateTime settledEdge) {
    final last = lastCandleAt;
    return last != null &&
        settledEdge.difference(last) <= const Duration(minutes: 5);
  }
}

/// What the asset page needs beyond the live price (`CatalogAssetDetail`).
/// The price and its 24h change stay on `GET /v1/prices`.
class AssetDetail {
  const AssetDetail({
    required this.summary,
    required this.settledEdge,
    required this.byVenue,
  });

  factory AssetDetail.fromJson(Map<String, dynamic> j) => AssetDetail(
    summary: AssetSummary.fromJson(j),
    settledEdge: DateTime.parse(j['settledEdge'] as String),
    byVenue: [
      for (final v in j['byVenue'] as List)
        AssetVenueDetail.fromJson(v as Map<String, dynamic>),
    ],
  );

  final AssetSummary summary;

  /// The end of every window in this response. Candle reads end here, so
  /// the app never needs its own clock for them.
  final DateTime settledEdge;

  /// One entry per venue in [AssetSummary.priceVenues], in the same order.
  final List<AssetVenueDetail> byVenue;

  AssetVenueDetail? atVenue(String venue) =>
      byVenue.where((v) => v.venue == venue).firstOrNull;
}

/// One price level of the aggregated book (`BookLevel`).
class BookLevel {
  const BookLevel(this.price, this.size, this.byVenue);

  factory BookLevel.fromJson(Map<String, dynamic> j) =>
      BookLevel(WireDecimal.parse(j['price']), WireDecimal.parse(j['size']), {
        for (final v in j['byVenue'] as List)
          (v as Map<String, dynamic>)['venue'] as String: WireDecimal.parse(
            v['size'],
          ),
      });

  final WireDecimal price;
  final WireDecimal size;
  final Map<String, WireDecimal> byVenue;
}

/// The top of the aggregated book (`OrderbookSnapshot`).
class Orderbook {
  const Orderbook({
    required this.tick,
    required this.bids,
    required this.asks,
    required this.spreadAbs,
    required this.spreadBps,
    required this.asOf,
    required this.stale,
  });

  factory Orderbook.fromJson(Map<String, dynamic> j) {
    final spread = j['spread'] as Map<String, dynamic>;
    List<BookLevel> levels(String k) => [
      for (final l in j[k] as List)
        BookLevel.fromJson(l as Map<String, dynamic>),
    ];
    return Orderbook(
      tick: WireDecimal.parse(j['tick']),
      bids: levels('bids'),
      asks: levels('asks'),
      spreadAbs: WireDecimal.parse(spread['abs']),
      spreadBps: WireDecimal.parse(spread['bps']),
      asOf: DateTime.parse(j['asOf'] as String),
      stale: j['stale'] as bool,
    );
  }

  final WireDecimal tick;
  final List<BookLevel> bids;
  final List<BookLevel> asks;
  final WireDecimal spreadAbs;
  final WireDecimal spreadBps;
  final DateTime asOf;
  final bool stale;
}

/// Assets, their charts and the asset-follow relation. The list, detail,
/// candles and sparklines are VBE #887's routes; the book and
/// follows are still staged. `Repositories` picks the HTTP version only when
/// `API_STAGED` names `assets`.
abstract interface class AssetsRepository {
  /// `GET /v1/assets`: the listed assets, paged.
  Future<AssetsPage> list({String? cursor, int? limit});

  /// `GET /v1/assets/{assetId}`.
  Future<AssetDetail> detail(String assetId);

  /// `GET /v1/assets/sparklines`: one [venue]'s 60 evenly spaced closes over
  /// 24 hours per asset, oldest first, keyed by asset id. A point is null when
  /// its bucket has none; a whole list is null when the asset isn't listed or
  /// [venue] doesn't price it.
  Future<Map<String, List<WireDecimal?>?>> sparklines(
    List<String> assetIds, {
    required String venue,
  });

  /// The newest [count] candles, oldest first: `GET
  /// /v1/assets/{assetId}/candles` over the range that covers them. The
  /// Gateway's needs the [venue] to read and the [settledEdge] to end on, the
  /// latter from the last detail; the demo has one history and ignores both.
  Future<List<Candle>> latestCandles(
    String assetId,
    CandleGranularity granularity, {
    int count = 40,
    String? venue,
    DateTime? settledEdge,
  });

  /// `GET /v1/assets/{assetId}/orderbook`, [depth] levels a side.
  Future<Orderbook> orderbook(String assetId, {int depth = 5});

  /// `PUT` / `DELETE /v1/assets/{assetId}/follow`. Idempotent.
  Future<void> follow(String assetId);
  Future<void> unfollow(String assetId);

  /// `PUT /v1/accounts/me/markets`: makes [assetIds] the followed markets,
  /// replacing the set (onboarding's "Build your feed"). At least three,
  /// else `400 MARKETS_TOO_FEW`; an unknown id is `400 ASSET_UNKNOWN`.
  /// Returns the followed set, in follow order.
  Future<List<AssetSummary>> replaceFollowed(List<String> assetIds);
}

/// The demo's assets in the repository's shape. Candles and follows are
/// what the screens read through the repository today; they answer
/// synchronously ([SynchronousFuture]), so a chart has its candles on its
/// first frame exactly as before.
///
/// [detail], [sparklines] and [orderbook] have no demo here: the header,
/// Explore sparks and Book panel use their own mocks. They throw rather than
/// invent figures.
class MockAssetsRepository implements AssetsRepository {
  const MockAssetsRepository();

  @override
  Future<AssetsPage> list({String? cursor, int? limit}) {
    return SynchronousFuture(
      AssetsPage([
        for (final quote in TradeMock.quotes.values)
          AssetSummary(
            assetId: quote.ticker,
            symbol: quote.ticker,
            name: quote.name,
            maxLeverage: WireDecimal.parse(quote.leverage.replaceAll('x', '')),
            priceVenues: const ['DEMO'],
          ),
      ], null),
    );
  }

  @override
  Future<List<Candle>> latestCandles(
    String assetId,
    CandleGranularity granularity, {
    int count = 40,
    String? venue,
    DateTime? settledEdge,
  }) {
    final period = granularity.period;
    // One generated history per asset, which every interval samples, ending
    // on the asset's demo price and passing through its callers' entries.
    final path = TradeMock.pathOf(
      assetId,
      last: toPixels(MarketPrices.base(assetId)),
      anchors: CallsStore.entriesOn(assetId),
    );
    return SynchronousFuture(
      path.candles(
        period: period,
        // Align the newest candle to the interval, e.g. midnight for 1D.
        end: alignToPeriod(TradeMock.chartEnd, period),
        count: count,
      ),
    );
  }

  @override
  Future<void> follow(String assetId) => SynchronousFuture(null);

  @override
  Future<void> unfollow(String assetId) => SynchronousFuture(null);

  /// The demo's markets in [assetIds]' order, now followed.
  @override
  Future<List<AssetSummary>> replaceFollowed(List<String> assetIds) async {
    final all = (await list()).items;
    return [
      for (final id in assetIds)
        for (final a in all)
          if (a.assetId == id)
            AssetSummary(
              assetId: a.assetId,
              symbol: a.symbol,
              name: a.name,
              maxLeverage: a.maxLeverage,
              priceVenues: a.priceVenues,
              isFollowedByMe: true,
            ),
    ];
  }

  @override
  Future<AssetDetail> detail(String assetId) => throw UnsupportedError(
    'Asset detail is not mocked; the page uses TradeMock',
  );

  @override
  Future<Map<String, List<WireDecimal?>?>> sparklines(
    List<String> assetIds, {
    required String venue,
  }) =>
      throw UnsupportedError('Sparklines are not mocked; Explore uses SVG art');

  @override
  Future<Orderbook> orderbook(String assetId, {int depth = 5}) =>
      throw UnsupportedError(
        'The book is not mocked here; the Book panel has its own',
      );
}
