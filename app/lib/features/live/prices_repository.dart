import '../../api/wire_decimal.dart';
import 'market_prices.dart';

/// One asset's latest price at one venue (`PriceResponse` in VBE's
/// `docs/api/gateway-openapi.yaml`).
class AssetPrice {
  const AssetPrice({
    required this.asset,
    required this.exchange,
    required this.price,
    required this.change24hPct,
    required this.at,
    this.upstreamAgeMs,
    this.servedFromCache = false,
    this.cacheAgeMs,
  });

  factory AssetPrice.fromJson(Map<String, dynamic> j) => AssetPrice(
    asset: j['asset'] as String,
    exchange: j['exchange'] as String,
    price: WireDecimal.parse(j['price']),
    change24hPct: WireDecimal.parseOrNull(j['change24h']),
    at: DateTime.parse(j['timestamp'] as String),
    upstreamAgeMs: j['upstreamAgeMs'] as int?,
    servedFromCache: j['servedFromCache'] as bool? ?? false,
    cacheAgeMs: j['cacheAgeMs'] as int?,
  );

  final String asset;
  final String exchange;
  final WireDecimal price;

  /// A percent, not a dollar change: `5.60` is +5.60%. Null when the
  /// backend has no observation from 24 hours back.
  final WireDecimal? change24hPct;
  final DateTime at;

  /// How old the venue's quote was. Null means not measured, never fresh.
  final int? upstreamAgeMs;

  /// True when the Gateway answered from its cache because upstream failed.
  final bool servedFromCache;

  /// How long the Gateway has held a cached answer.
  final int? cacheAgeMs;
}

/// One point of an asset's price history (`PriceHistoryPoint`).
class PricePoint {
  const PricePoint({
    required this.at,
    required this.price,
    required this.exchange,
  });

  factory PricePoint.fromJson(Map<String, dynamic> j) => PricePoint(
    at: DateTime.parse(j['timestamp'] as String),
    price: WireDecimal.parse(j['price']),
    exchange: j['exchange'] as String,
  );

  final DateTime at;
  final WireDecimal price;
  final String exchange;
}

/// Asset prices, from the demo or from the Gateway. The first repository of
/// `docs/API_PLAN.md` §5: pages and stores read this interface, never a mock
/// file or the HTTP client directly.
abstract interface class PricesRepository {
  /// The latest price per asset and venue; [assets] filters by ticker.
  Future<List<AssetPrice>> latest({List<String>? assets});

  /// One asset's price points between [from] and [to].
  Future<List<PricePoint>> history({
    required String asset,
    required DateTime from,
    required DateTime to,
    int? limit,
  });
}

/// The demo's prices in the repository's shape: each asset's current
/// simulated price at a venue named `demo`. There is no simulated history;
/// the demo's charts draw their own series.
class MockPricesRepository implements PricesRepository {
  const MockPricesRepository();

  @override
  Future<List<AssetPrice>> latest({List<String>? assets}) async {
    final now = DateTime.now().toUtc();
    return [
      for (final a in assets ?? MarketPrices.assets)
        if (MarketPrices.assets.contains(a))
          AssetPrice(
            asset: a,
            exchange: 'demo',
            price: WireDecimal.parse(MarketPrices.now(a).toStringAsFixed(4)),
            change24hPct: null,
            at: now,
          ),
    ];
  }

  @override
  Future<List<PricePoint>> history({
    required String asset,
    required DateTime from,
    required DateTime to,
    int? limit,
  }) async => const [];
}
