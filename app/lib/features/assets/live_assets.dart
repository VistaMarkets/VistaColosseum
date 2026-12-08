import 'dart:async';
import 'dart:math' as math;

import 'package:decimal/decimal.dart';
import 'package:flutter/foundation.dart';

import '../../api/gateway_client.dart';
import '../../api/repositories.dart';
import '../../api/wire_decimal.dart';
import '../../core/numeric/decimal_ops.dart';
import '../live/venues.dart';
import '../markets/markets_mock.dart';
import 'assets_repository.dart';

/// The Gateway's figures for one of the app's assets, laid over the demo's
/// where live rows don't take over ([overlay]). Each is null until a source
/// has sent it; a null figure keeps the demo's value.
@immutable
class LiveAssetFigures {
  const LiveAssetFigures({
    this.changePct,
    this.line,
    this.lineFrom = 0,
    this.lineTo = 1,
  });

  /// 24h change in percent, from `GET /v1/prices` (live today).
  final double? changePct;

  /// Closes over 24h, oldest first, from `GET /v1/assets/sparklines`, placed
  /// by [LiveAssets.placeLine]: from the first bucket with a close to the
  /// last, a gap between them bridged straight. Empty when the Gateway has
  /// no line.
  final List<double>? line;

  /// The part of the 24h [line] covers, from 0 to 1 (now).
  final double lineFrom;
  final double lineTo;

  /// [o]'s figures over these; a line keeps its own span.
  LiveAssetFigures merge(LiveAssetFigures o) => o.line == null
      ? LiveAssetFigures(
          changePct: o.changePct ?? changePct,
          line: line,
          lineFrom: lineFrom,
          lineTo: lineTo,
        )
      : LiveAssetFigures(
          changePct: o.changePct ?? changePct,
          line: o.line,
          lineFrom: o.lineFrom,
          lineTo: o.lineTo,
        );
}

/// Live mode's Explore rows: one for each asset the catalog lists at a venue
/// that prices it ([rows]), with the Gateway's figures laid over the demo's
/// ([overlay]), and the venue each row shows ([venues]). An asset the app has
/// no design for gets a plain row with the catalog's name ([MarketItem.listed]).
/// Home, the order ticket and the other sessions are still keyed to the demo's
/// five assets.
abstract final class LiveAssets {
  static final figures = ValueNotifier<Map<String, LiveAssetFigures>>(const {});

  /// The venue each listed asset's row shows; an asset not in it isn't listed.
  /// Null until the catalog has been read once. Chosen when Explore opens, or
  /// the app comes back to it, and kept while it is open (VBE's #887
  /// spec, D16).
  static final venues = ValueNotifier<Map<String, String>?>(null);

  /// The catalog's name for each asset in [venues], by id; set with it.
  static Map<String, String> _names = const {};

  /// The last catalog read failed. A list already read stays.
  static final catalogFailed = ValueNotifier<bool>(false);

  /// The catalog request could not reach the Gateway. Explore uses this to
  /// distinguish the offline frame from other catalog failures.
  static final catalogOffline = ValueNotifier<bool>(false);

  /// The next read chooses venues afresh: the app has just come back.
  static bool _pickAgain = true;

  static Timer? _timer;

  /// Counts [start]s and [pause]s, so a read in flight can't re-arm the timer.
  static int _run = 0;
  static final _random = math.Random();

  /// How many seconds late the next re-read is. Tests replace it.
  @visibleForTesting
  static int Function() lateBy = _lateBy;
  static int _lateBy() => _random.nextInt(11);

  static void _put(String asset, LiveAssetFigures f) {
    final now = figures.value[asset];
    figures.value = {...figures.value, asset: now == null ? f : now.merge(f)};
  }

  /// Records 24h changes from a prices poll.
  static void setChanges(Map<String, double> changes) {
    for (final MapEntry(key: asset, value: pct) in changes.entries) {
      if (figures.value[asset]?.changePct != pct) {
        _put(asset, LiveAssetFigures(changePct: pct));
      }
    }
  }

  /// With the Gateway's assets: reads the catalog and the 24h sparklines now
  /// and again every [every], 0 to 10 seconds late so clients don't arrive
  /// together. Until the catalog has been read, it tries again every
  /// [retry]. A failed read keeps what was there.
  static void start({
    Duration every = const Duration(minutes: 1),
    Duration retry = const Duration(seconds: 5),
  }) {
    if (!Repositories.assetsLive) return;
    _timer?.cancel();
    _pickAgain = true;
    unawaited(_read(++_run, every, retry));
  }

  static Future<void> _read(int run, Duration every, Duration retry) async {
    try {
      await refresh(run: run);
    } catch (e) {
      debugPrint('LiveAssets: $e');
    }
    if (run != _run) return;
    _timer = Timer(
      venues.value == null ? retry : every + Duration(seconds: lateBy()),
      () => unawaited(_read(run, every, retry)),
    );
  }

  /// A read started by [run] has been overtaken by a [pause] or [start].
  static bool _overtaken(int? run) => run != null && run != _run;

  /// One read: the catalog, the venues if they need choosing, and each venue's
  /// sparklines. One from a [run] stops as soon as that run is over.
  static Future<void> refresh({int? run}) async {
    final repo = Repositories.assets;
    final listed = await _catalog(repo, run);
    if (_overtaken(run)) return;
    if (listed != null) await _chooseVenues(listed, run);
    final chosen = venues.value;
    if (chosen == null) return;
    for (final venue in chosen.values.toSet()) {
      if (_overtaken(run)) return;
      await _readLines(repo, venue, [
        for (final MapEntry(key: asset, value: at) in chosen.entries)
          if (at == venue) asset,
      ]);
    }
  }

  /// The catalog's assets that a venue prices, in its order, or null if the
  /// read failed.
  static Future<Map<String, AssetSummary>?> _catalog(
    AssetsRepository repo,
    int? run,
  ) async {
    try {
      final found = <String, AssetSummary>{};
      final seen = <String>{};
      String? cursor;
      do {
        final page = await repo.list(cursor: cursor, limit: 50);
        if (_overtaken(run)) return null;
        for (final a in page.items) {
          if (a.priceVenues.isNotEmpty) found[a.assetId] = a;
        }
        cursor = page.nextCursor;
        if (cursor != null && !seen.add(cursor)) {
          throw StateError('The catalog repeated its cursor');
        }
      } while (cursor != null);
      catalogOffline.value = false;
      catalogFailed.value = false;
      return found;
    } catch (e) {
      if (_overtaken(run)) return null;
      debugPrint('LiveAssets catalog: $e');
      catalogOffline.value =
          e is GatewayException && e.status == 0 && e.error == 'network';
      catalogFailed.value = true;
      return null;
    }
  }

  /// Each listed asset's venue. One already chosen stays, unless Explore has
  /// just opened, the asset's venues no longer include it, or it has never
  /// quoted: nothing has come back to it, and another venue may have a price.
  static Future<void> _chooseVenues(
    Map<String, AssetSummary> listed,
    int? run,
  ) async {
    final priceVenues = {
      for (final MapEntry(key: asset, value: a) in listed.entries)
        asset: a.priceVenues,
    };
    final previous = venues.value ?? const <String, String>{};
    final held = _pickAgain ? const <String, String>{} : previous;
    bool keeps(String asset) {
      final venue = held[asset];
      return venue != null &&
          priceVenues[asset]!.contains(venue) &&
          VenueQuotes.of(asset, venue).value != null;
    }

    if (!priceVenues.keys.every(keeps)) {
      // This moment's quotes. Without them it still picks, labelled.
      try {
        final prices = await Repositories.prices.latest(
          assets: priceVenues.keys.toList(),
        );
        prices.forEach(VenueQuotes.put);
      } catch (e) {
        debugPrint('LiveAssets prices: $e');
      }
      if (_overtaken(run)) return;
    }
    final now = DateTime.now();
    final next = {
      for (final MapEntry(key: asset, value: at) in priceVenues.entries)
        asset: keeps(asset)
            ? held[asset]!
            : pickRowVenue(
                at,
                VenueQuotes.ofAsset(asset),
                now,
                heldFor: (v) => VenueQuotes.heldFor(asset, v),
              ),
    };
    // One venue's line never shows under another's label.
    for (final MapEntry(key: asset, value: venue) in next.entries) {
      // That includes an asset listed again after a gap, at another venue.
      if (previous[asset] != venue && figures.value[asset]?.line != null) {
        _put(asset, const LiveAssetFigures(line: []));
      }
    }
    _names = {
      for (final MapEntry(key: asset, value: a) in listed.entries)
        asset: a.name,
    };
    venues.value = next;
    _pickAgain = false;
  }

  static Future<void> _readLines(
    AssetsRepository repo,
    String venue,
    List<String> assets,
  ) async {
    try {
      final lines = await repo.sparklines(assets, venue: venue);
      for (final MapEntry(key: asset, value: points) in lines.entries) {
        // A slow answer for a venue no longer chosen is dropped.
        if (venues.value?[asset] != venue) continue;
        final placed = placeLine(points);
        _put(
          asset,
          placed == null
              ? const LiveAssetFigures(line: [])
              : LiveAssetFigures(
                  line: placed.line,
                  lineFrom: placed.from,
                  lineTo: placed.to,
                ),
        );
      }
    } catch (e) {
      debugPrint('LiveAssets sparklines $venue: $e');
    }
  }

  /// The Gateway's 24h buckets, oldest first, placed on the day: the closes
  /// from the first bucket that has one to the last, and where those two sit
  /// in the 24h as fractions ([LiveAssetFigures.lineFrom] and `lineTo`). An
  /// empty bucket between them is bridged straight, as the asset page's line
  /// runs across a gap; before the first or after the last, nothing is
  /// drawn. So an hour of data covers an hour of the row, not all of it.
  /// Null with fewer than two closes: no line.
  static ({List<double> line, double from, double to})? placeLine(
    List<WireDecimal?>? buckets,
  ) {
    if (buckets == null) return null;
    final first = buckets.indexWhere((b) => b != null);
    final last = buckets.lastIndexWhere((b) => b != null);
    if (first < 0 || last == first) return null;
    final known = <int, double>{
      for (var i = first; i <= last; i++)
        if (buckets[i] case final b?) i: toPixels(b.value),
    };
    final line = <double>[];
    var before = first;
    for (var i = first; i <= last; i++) {
      if (known[i] case final v?) {
        line.add(v);
        before = i;
        continue;
      }
      var after = i + 1;
      while (known[after] == null) {
        after++;
      }
      final a = known[before]!;
      final b = known[after]!;
      line.add(a + (b - a) * (i - before) / (after - before));
    }
    final span = buckets.length - 1;
    return (line: line, from: first / span, to: last / span);
  }

  /// [asset]'s 24h change at its row's venue; null with no quote or no change.
  static Decimal? changeOf(String asset) {
    final venue = venues.value?[asset];
    return venue == null
        ? null
        : VenueQuotes.of(asset, venue).value?.change24hPct?.value;
  }

  /// [items] in the order the Gateway's rows sort: highest 24h change first,
  /// with none last.
  static List<MarketItem> byChange(List<MarketItem> items) {
    final ranked = [...items];
    int rank(MarketItem a, MarketItem b) {
      final x = changeOf(a.id);
      final y = changeOf(b.id);
      if (x == null || y == null) return x == y ? 0 : (x == null ? 1 : -1);
      return y.compareTo(x);
    }

    // Sorted by place too: List.sort isn't stable, and ties keep their order.
    final place = {for (final (i, m) in items.indexed) m.id: i};
    ranked.sort((a, b) {
      final r = rank(a, b);
      return r != 0 ? r : place[a.id]!.compareTo(place[b.id]!);
    });
    return ranked;
  }

  /// [items] with the biggest 24h move at their venue first, with none last.
  static List<MarketItem> byMove(List<MarketItem> items) {
    final place = {for (final (i, m) in items.indexed) m.id: i};
    return [...items]..sort((a, b) {
      final x = changeOf(a.id)?.abs();
      final y = changeOf(b.id)?.abs();
      final r = x == null || y == null
          ? (x == y ? 0 : (x == null ? 1 : -1))
          : y.compareTo(x);
      return r != 0 ? r : place[a.id]!.compareTo(place[b.id]!);
    });
  }

  /// The assets the catalog lists at a venue that prices them, in its order,
  /// each with its catalog name and the figures [overlay] lays on: [demo]'s
  /// row where the app has a design for the asset, else a plain one. An asset
  /// that is not listed is not in it, whether [demo] has it or not.
  static List<MarketItem> rows(List<MarketItem> demo) {
    final designed = {for (final m in demo) m.id: m};
    return overlay([
      for (final asset in (venues.value ?? const <String, String>{}).keys)
        switch (designed[asset]) {
          final m? => m.copyWith(catalogName: _names[asset]),
          null => MarketItem.listed(id: asset, name: _names[asset] ?? asset),
        },
    ]);
  }

  /// [items] with each asset's live figures in place of the demo's, where
  /// there are any. Trader markets pass through unchanged.
  static List<MarketItem> overlay(List<MarketItem> items) {
    final all = figures.value;
    if (all.isEmpty) return items;
    return [for (final m in items) _over(m, all[m.id])];
  }

  static MarketItem _over(MarketItem m, LiveAssetFigures? f) {
    if (f == null) return m;
    return m.copyWith(
      changePct: f.changePct,
      line: f.line,
      lineFrom: f.line == null ? null : f.lineFrom,
      lineTo: f.line == null ? null : f.lineTo,
      sortValues: {...m.sortValues, 'Change': ?f.changePct},
    );
  }

  /// Stops polling while the app is off screen (AppActivity); [start]
  /// refreshes and resumes. Keeps what's loaded.
  static void pause() {
    _run++;
    _timer?.cancel();
    _timer = null;
  }

  @visibleForTesting
  static void reset() {
    _run++;
    _timer?.cancel();
    _timer = null;
    figures.value = const {};
    venues.value = null;
    _names = const {};
    catalogFailed.value = false;
    catalogOffline.value = false;
    _pickAgain = true;
    lateBy = _lateBy;
  }
}
