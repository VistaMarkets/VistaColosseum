import 'dart:async';

import 'package:decimal/decimal.dart';
import 'package:flutter/foundation.dart';

import '../../core/numeric/decimal_ops.dart';
import '../assets/live_assets.dart';
import 'live_feed.dart';
import 'market_prices.dart';
import 'prices_repository.dart';
import 'venues.dart';

/// Live mode's asset prices: polls the repository and writes each of the
/// demo's five assets' price into the same feed `MarketPrices.of` reads, so
/// the screens keyed to those five move to Gateway prices without changing.
/// Each Phase 1 venue's quote for every asset the catalog lists is also kept
/// (`VenueQuotes`), which Explore and the asset page read. Trader markets
/// stay simulated; they have no API yet (`docs/API_PLAN.md` §3.9).
///
/// Polling stands in for the `prices` channel of `/v1/ws` until the stream
/// client exists (plan §5, Phase 0 step 4).
class LivePrices {
  LivePrices(this._repository, {this.interval = const Duration(seconds: 5)});

  final PricesRepository _repository;
  final Duration interval;
  Timer? _timer;

  /// The last failed refresh, or null after a good one. Most screens keep
  /// showing the last price they had; `PriceFeedHealth` decides for those
  /// showing one venue.
  final lastError = ValueNotifier<Object?>(null);

  void start() {
    unawaited(refresh());
    _timer ??= Timer.periodic(interval, (_) => refresh());
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  /// One poll, of the demo's five assets and, once the catalog has been read,
  /// every asset it lists at a venue that prices it.
  /// Each Phase 1 venue's quote is kept ([VenueQuotes]), which Explore and
  /// the asset page read. The other screens still show one price per demo
  /// asset, so for those five this takes the median across venues, which one
  /// stale or outlying venue cannot drag. A demo asset the Gateway does not
  /// quote keeps its simulated price; any other asset has only its venue
  /// quotes, and none until it is quoted.
  Future<void> refresh() async {
    try {
      final listed = LiveAssets.venues.value?.keys ?? const <String>[];
      final prices = await _repository.latest(
        assets: [
          ...MarketPrices.assets,
          ...listed.where((a) => !MarketPrices.assets.contains(a)),
        ],
      );
      final byAsset = <String, List<Decimal>>{};
      final changes = <String, List<Decimal>>{};
      for (final p in prices) {
        // The asset page shows one venue's quote; the other screens still
        // read the median until their slice (VBE #887, D17).
        VenueQuotes.put(p);
        if (!MarketPrices.assets.contains(p.asset)) continue;
        byAsset.putIfAbsent(p.asset, () => []).add(p.price.value);
        if (p.change24hPct case final c?) {
          changes.putIfAbsent(p.asset, () => []).add(c.value);
        }
      }
      for (final MapEntry(key: asset, value: quotes) in byAsset.entries) {
        LiveFeed.set(MarketPrices.feedKey(asset), median(quotes));
      }
      // The demo five's 24h change, on the same cross-venue median, for
      // their Explore figures. Any other listed asset has none here and reads
      // its venue's quote.
      LiveAssets.setChanges({
        for (final MapEntry(key: asset, value: c) in changes.entries)
          asset: toPixels(median(c)),
      });
      lastError.value = null;
      PriceFeedHealth.succeeded();
    } catch (e) {
      lastError.value = e;
      PriceFeedHealth.failed(e);
      debugPrint('LivePrices: $e');
    }
  }
}

/// The middle value; the mean of the middle two for an even count, exact
/// (a half always has an end).
@visibleForTesting
Decimal median(List<Decimal> values) {
  final s = [...values]..sort();
  final mid = s.length ~/ 2;
  return s.length.isOdd
      ? s[mid]
      : ((s[mid - 1] + s[mid]) / Decimal.fromInt(2)).toDecimal();
}
