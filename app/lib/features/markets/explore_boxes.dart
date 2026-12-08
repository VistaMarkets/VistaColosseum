import 'package:flutter/material.dart';

import '../../api/repositories.dart';
import '../../scenario/scenario.dart' show rightLabelOf;
import '../../design_system/design_system.dart';
import '../calls/call_records.dart';
import '../profile/profile_screen.dart';
import '../trade/asset_trade_screen.dart';
import '../trade/trade_mock.dart';
import '../watchlist/edit_favorites_screen.dart';
import '../watchlist/watchlist_state.dart';
import 'markets_mock.dart';
import 'trader_sections.dart';

/// Explore's Assets, under Market movers (owner, 2026-12-02): two cards on
/// one row, as People has. "Your favorites", how your starred assets are
/// doing today; and "Where traders lean", the most one-sided markets by
/// open interest, in the same split dots as People's "Where they stand".
/// You on the left, the crowd on the right.
///
/// The lean is each market's long share of open interest, the figure its
/// trade page's Long / Short card shows. Where that isn't known (the live
/// feed doesn't carry it yet) the card is left out rather than guessed,
/// and your favorites stand alone.
class ExploreAssetBoxes extends StatelessWidget {
  const ExploreAssetBoxes({super.key, required this.assets});

  /// The listed assets, with their 24h changes.
  final List<MarketItem> assets;

  @override
  Widget build(BuildContext context) {
    final leans = marketLeans();
    final favorites = _FavoritesCard(assets: assets);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        VistaSpace.gutter,
        VistaSpace.lg,
        VistaSpace.gutter,
        VistaSpace.md,
      ),
      child: leans.isEmpty
          ? favorites
          : VistaWidgetCardPair(
              left: (_) => favorites,
              right: (w) => _LeanCard(leans: leans, width: w),
            ),
    );
  }
}

/// One market's lean: its ticker and longs' share of open interest.
typedef MarketLean = ({String ticker, double longShare});

/// Every market whose long share is known, most one-sided first (furthest
/// from even), then by ticker. Empty on the live feed, which has no long
/// share yet.
@visibleForTesting
List<MarketLean> marketLeans() {
  if (Repositories.assetsLive) return const [];
  return [
    for (final MapEntry(key: ticker, value: m) in TradeMock.markets.entries)
      (ticker: ticker, longShare: m.longShare),
  ]..sort((a, b) {
    final n = (b.longShare - .5).abs().compareTo((a.longShare - .5).abs());
    return n != 0 ? n : a.ticker.compareTo(b.ticker);
  });
}

/// "58% long", or "54% short" where shorts hold more; "Even" at half.
String _leanWords(MarketLean l) {
  final long = (l.longShare * 100).round();
  if (long == 50) return 'Even';
  return long > 50 ? '$long% long' : '${100 - long}% short';
}

/// "Your favorites": how many of your starred markets are up today, and
/// the biggest move either way. The same card on Assets and on Traders,
/// each with its own favorites; opens Edit favorites for that list.
class _FavoritesCard extends StatelessWidget {
  const _FavoritesCard({required this.assets, this.traders = false});

  /// The listed markets, with their 24h changes.
  final List<MarketItem> assets;

  /// Trader markets' favorites rather than assets'.
  final bool traders;

  @override
  Widget build(BuildContext context) {
    const label = 'Your favorites';
    void edit() =>
        Navigator.of(context).push(EditFavoritesScreen.route(traders: traders));
    final starred =
        (traders ? WatchlistState.traders : WatchlistState.assets).value;
    final mine = [for (final id in starred) ...assets.where((m) => m.id == id)];
    if (mine.isEmpty) {
      return VistaWidgetCard.empty(
        label: label,
        line: 'No favorites yet',
        action: 'Edit favorites ›',
        onTap: edit,
      );
    }
    final up = mine.where((m) => m.changePct > 0).length;
    // The biggest move either way: the one worth a look today.
    final biggest = mine.reduce(
      (a, b) => b.changePct.abs() > a.changePct.abs() ? b : a,
    );
    final move = signedPct(biggest.changePct);
    return VistaWidgetCard(
      label: label,
      dense: true,
      semanticsLabel:
          '$label: $up of ${mine.length} up today. '
          'Biggest move ${biggest.id} $move.',
      onTap: edit,
      child: VistaWidgetFigure(
        dense: true,
        value: '$up',
        unit: 'of ${mine.length} up',
        detail: '${biggest.id} $move today',
        detailColor: biggest.changePct >= 0
            ? VistaColors.long
            : VistaColors.short,
      ),
    );
  }
}

class _LeanCard extends StatelessWidget {
  const _LeanCard({required this.leans, required this.width});

  final List<MarketLean> leans;
  final double width;

  /// Markets that fit the square.
  static const shown = 3;

  @override
  Widget build(BuildContext context) {
    const label = 'Where traders lean';
    final rows = leans.take(shown).toList();
    return VistaWidgetCard(
      label: label,
      dense: true,
      semanticsLabel:
          '$label, by open interest. '
          '${[for (final l in rows) '${l.ticker} ${_leanWords(l)}'].join('. ')}',
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => const MarketLeansScreen()),
      ),
      child: VistaSplitTable(
        cardWidth: width,
        rows: [
          for (final l in rows)
            (name: l.ticker, long: l.longShare, short: 1 - l.longShare),
        ],
      ),
    );
  }
}

/// Every market's lean, from "Where traders lean": each row the ticker,
/// the lean in words and the split dots; a row opens its trade page.
class MarketLeansScreen extends StatelessWidget {
  const MarketLeansScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final leans = marketLeans();
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            VistaTitleBar(
              title: 'Where traders lean',
              onBack: Navigator.of(context).pop,
            ),
            Expanded(
              child: leans.isEmpty
                  ? const VistaEmptyState(message: 'No positioning yet')
                  : ListView(
                      children: [for (final l in leans) MarketLeanRow(l)],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One market in [MarketLeansScreen]: opens its trade page.
class MarketLeanRow extends StatelessWidget {
  const MarketLeanRow(this.lean, {super.key});

  final MarketLean lean;

  @override
  Widget build(BuildContext context) {
    final words = _leanWords(lean);
    return Semantics(
      button: true,
      label: '${lean.ticker}: $words, by open interest',
      excludeSemantics: true,
      child: VistaPressable(
        onTap: () =>
            Navigator.of(context).push(AssetTradeScreen.route(lean.ticker)),
        child: Container(
          constraints: const BoxConstraints(minHeight: 58),
          padding: const EdgeInsets.symmetric(
            horizontal: VistaSpace.gutter,
            vertical: VistaSpace.md,
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(lean.ticker, style: VistaType.bodyDense),
                    Text(words, style: VistaType.secondary),
                  ],
                ),
              ),
              const SizedBox(width: VistaSpace.md),
              VistaSplitDots(
                long: lean.longShare,
                short: 1 - lean.longShare,
                dot: 8,
                gap: 3,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Explore's Traders, under Active trader markets (owner, 2026-12-02): the
/// same pair as Assets. "Your favorites", your starred trader markets
/// today; and "Best record", the trader markets whose owners' calls have
/// come true most often. The record is earned from settled calls, never
/// price or buying, so it stays inside Verified Hype (PRODUCT_STRATEGY §6)
/// and doesn't read as a buy list (MARKETS_PLAN).
class ExploreTraderBoxes extends StatelessWidget {
  const ExploreTraderBoxes({super.key});

  @override
  Widget build(BuildContext context) {
    final markets = exploreTraders();
    final best = bestRecords();
    final favorites = _FavoritesCard(assets: markets, traders: true);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        VistaSpace.gutter,
        VistaSpace.lg,
        VistaSpace.gutter,
        VistaSpace.md,
      ),
      child: best.isEmpty
          ? favorites
          : VistaWidgetCardPair(
              left: (_) => favorites,
              right: (w) => _BestRecordCard(best: best, width: w),
            ),
    );
  }
}

/// Every trader market whose owner has an established record, best rate
/// first, then the longer record, then by handle. Only records of at
/// least [minSettledForRate] settled calls: a rate on fewer means nothing
/// (the rule every record on the app follows).
@visibleForTesting
List<({String handle, int pct, int settled})> bestRecords() =>
    [
      for (final m in exploreTraders())
        if (shownRecordOf(m.id) case final r?)
          (handle: m.id, pct: r.pct, settled: r.settled),
    ]..sort((a, b) {
      final rate = b.pct.compareTo(a.pct);
      if (rate != 0) return rate;
      final n = b.settled.compareTo(a.settled);
      return n != 0 ? n : a.handle.compareTo(b.handle);
    });

class _BestRecordCard extends StatelessWidget {
  const _BestRecordCard({required this.best, required this.width});

  final List<({String handle, int pct, int settled})> best;

  /// The card's width: decides whether a handle and its rate share a line.
  final double width;

  /// Traders that fit the square.
  static const shown = 3;

  @override
  Widget build(BuildContext context) {
    const label = 'Best record';
    final rows = best.take(shown).toList();
    final figure = VistaType.figures(VistaType.bodyDense);
    return VistaWidgetCard(
      label: label,
      dense: true,
      semanticsLabel:
          '$label. '
          '${[for (final r in rows) '${r.handle} ${r.pct}% right of ${r.settled} calls'].join('. ')}',
      onTap: () => Navigator.of(
        context,
      ).push(MaterialPageRoute<void>(builder: (_) => const BestRecordScreen())),
      child: _fits(context, rows, figure)
          ? Table(
              columnWidths: const {
                0: FlexColumnWidth(),
                1: IntrinsicColumnWidth(),
              },
              children: [
                for (final r in rows)
                  TableRow(
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(
                          right: VistaSpace.sm,
                          bottom: VistaSpace.xs,
                        ),
                        child: Text(r.handle, style: VistaType.bodyDense),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(bottom: VistaSpace.xs),
                        child: Text(
                          '${r.pct}%',
                          textAlign: TextAlign.end,
                          style: figure.copyWith(color: VistaColors.long),
                        ),
                      ),
                    ],
                  ),
              ],
            )
          // On a narrow phone at large text the rate goes under the handle
          // rather than cutting the name.
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final r in rows)
                  Padding(
                    padding: const EdgeInsets.only(bottom: VistaSpace.xs),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          r.handle,
                          style: VistaType.bodyDense,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          '${r.pct}%',
                          style: figure.copyWith(color: VistaColors.long),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }

  /// Whether every handle and its rate fit one line in the card, less its
  /// padding, at the phone's text size.
  bool _fits(
    BuildContext context,
    List<({String handle, int pct, int settled})> rows,
    TextStyle figure,
  ) {
    final scaler = MediaQuery.textScalerOf(context);
    double widthOf(String text, TextStyle style) {
      final p = TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      final w = p.width;
      p.dispose();
      return w;
    }

    final room = width - 2 * VistaSpace.gutter;
    return rows.every(
      (r) =>
          widthOf(r.handle, VistaType.bodyDense) +
              VistaSpace.sm +
              widthOf('${r.pct}%', figure) <=
          room,
    );
  }
}

/// Every trader market's owner by record, from "Best record": each row the
/// handle, "71% right · 312 calls", and their place; a row opens their
/// profile's Record.
class BestRecordScreen extends StatelessWidget {
  const BestRecordScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final best = bestRecords();
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            VistaTitleBar(
              title: 'Best record',
              onBack: Navigator.of(context).pop,
            ),
            Expanded(
              child: best.isEmpty
                  ? const VistaEmptyState(message: 'No established records yet')
                  : ListView(
                      children: [
                        for (final (i, r) in best.indexed)
                          BestRecordRow(place: i + 1, record: r),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One trader in [BestRecordScreen]: opens their profile's Record.
class BestRecordRow extends StatelessWidget {
  const BestRecordRow({super.key, required this.place, required this.record});

  final int place;
  final ({String handle, int pct, int settled}) record;

  @override
  Widget build(BuildContext context) {
    final r = record;
    final line = rightLabelOf(r.settled, r.pct)!;
    return Semantics(
      button: true,
      label: '$place, ${r.handle}: $line',
      excludeSemantics: true,
      child: VistaPressable(
        onTap: () =>
            Navigator.of(context)
                .push(ProfileScreen.route(r.handle, tab: ProfileTab.record)),
        child: Container(
          constraints: const BoxConstraints(minHeight: 58),
          padding: const EdgeInsets.symmetric(
            horizontal: VistaSpace.gutter,
            vertical: VistaSpace.md,
          ),
          child: Row(
            children: [
              SizedBox(
                width: 28,
                child: Text(
                  '$place',
                  style: VistaType.figures(VistaType.secondary),
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(r.handle, style: VistaType.bodyDense),
                    Text(line, style: VistaType.secondary),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
