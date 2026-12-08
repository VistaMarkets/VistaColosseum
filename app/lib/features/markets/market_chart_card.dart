import 'dart:math' as math;

import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';

import '../../charting/dot_matrix_chart.dart';
import '../../charting/price_scale.dart';
import '../../core/numeric/decimal_ops.dart';
import '../../design_system/design_system.dart';
import '../live/market_prices.dart';
import '../live/prices_repository.dart';
import '../live/venues.dart';
import '../portfolio/portfolio_mock.dart';
import '../portfolio/series_chart.dart';
import 'leaderboard.dart';
import 'markets_mock.dart';
import '../people/trader_roster.dart';

/// A trader market on Explore's Traders board, the same for every chip: its
/// place (the top three in medal colours, the avatar ringed to match),
/// avatar, ticker over handle, a small line chart of the selected
/// [window], then market cap over its 24h change. Your own market is
/// outlined. Simulated history.
class LeaderboardCard extends StatelessWidget {
  const LeaderboardCard({
    super.key,
    required this.rank,
    required this.market,
    required this.metric,
    required this.window,
    this.isYou = false,
    this.onPressed,
    this.heroTag,
  });

  final int rank;
  final MarketItem market;

  /// The picture's shared-element tag (see [vistaHero]).
  final String? heroTag;

  /// The chip the board is ranked by (`MarketsMock.traderSorts`).
  final String metric;

  /// Index into [Leaderboard.windows].
  final int window;
  final bool isYou;
  final VoidCallback? onPressed;

  String get name => market.name;

  static const medals = [
    Color(0xFFE8C14A), // gold
    Color(0xFFC3C8D0), // silver
    Color(0xFFCB8E5C), // bronze
  ];

  @override
  Widget build(BuildContext context) {
    final m = market;
    final card = MarketsMock.traderCards[m.id];
    final medal = rank <= 3 ? medals[rank - 1] : null;
    // One card for every chip: market cap and its 24h change on the right.
    final day = Leaderboard.value(m, 'Gainers', 0) ?? m.changePct;
    final change = Leaderboard.value(m, 'Gainers', window) ?? m.changePct;
    // Your own market just says so; the handle is yours.
    final handle = isYou ? 'You' : m.name;
    final narrow = MediaQuery.sizeOf(context).width < 390;

    return ValueListenableBuilder(
      valueListenable: MarketPrices.of(m.id),
      builder: (context, price, _) => Semantics(
        button: true,
        label:
            '#$rank ${card?.symbol ?? m.name}, $handle, ${m.third} cap, '
            '${vistaChangeLabel(day)} over 24h',
        child: VistaPressable(
          scale: 0.98,
          onTap: onPressed,
          child: Container(
            constraints: const BoxConstraints(minHeight: 59),
            padding: EdgeInsets.fromLTRB(
              VistaSpace.lg,
              VistaSpace.lg,
              VistaSpace.xl,
              VistaSpace.lg,
            ),
            decoration: BoxDecoration(
              color: VistaColors.surface,
              borderRadius: BorderRadius.circular(VistaRadius.card),
              border: isYou
                  ? Border.all(color: VistaColors.accent, width: 1.5)
                  : null,
            ),
            child: Row(
              children: [
                // Room for two digits; a long board runs past nine.
                SizedBox(
                  width: 24,
                  child: Text(
                    '$rank',
                    maxLines: 1,
                    softWrap: false,
                    textAlign: TextAlign.center,
                    style: VistaType.figures(VistaType.body).copyWith(
                      fontWeight: FontWeight.w700,
                      color: medal ?? VistaColors.textMuted,
                    ),
                  ),
                ),
                const SizedBox(width: VistaSpace.sm),
                vistaHero(
                  heroTag,
                  Container(
                    width: VistaSize.listLeading,
                    height: VistaSize.listLeading,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: Color(
                        card?.avatar ?? VistaColors.surfaceRaised.toARGB32(),
                      ),
                      shape: BoxShape.circle,
                      border: medal == null
                          ? null
                          : Border.all(color: medal, width: 1.5),
                    ),
                    clipBehavior: Clip.antiAlias,
                    // Their photo where they have one.
                    child: switch (TraderRoster.of(m.id)?.avatar) {
                      final a? => Image.asset(
                        a,
                        fit: BoxFit.cover,
                        width: VistaSize.listLeading,
                        height: VistaSize.listLeading,
                      ),
                      null => Text(
                        m.name[0].toUpperCase(),
                        style: VistaType.body,
                      ),
                    },
                  ),
                ),
                const SizedBox(width: VistaSpace.lg),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        card?.symbol ?? m.name,
                        style: VistaType.subhead.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        handle,
                        style: VistaType.chip.copyWith(
                          color: VistaColors.textMuted,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                SizedBox(
                  width: narrow ? 52 : 72,
                  child: MarketLineChart(
                    id: m.id,
                    changePct: change,
                    price: toPixels(price),
                    height: 30,
                    seriesKey: 'explore/${m.id}/$window',
                  ),
                ),
                const SizedBox(width: VistaSpace.xl),
                ConstrainedBox(
                  constraints: BoxConstraints(minWidth: narrow ? 64 : 76),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        m.third,
                        style: VistaType.figures(VistaType.body)
                            .copyWith(fontWeight: FontWeight.w600),
                      ),
                      // Ranked by holders: how many under the cap, in place
                      // of the day's change.
                      switch (metric) {
                        'Holders' when card != null => Text(
                          '${groupDigits(card.holders.toDouble(), 0)} holders',
                          style: VistaType.figures(VistaType.label)
                              .copyWith(color: VistaColors.textSecondary),
                        ),
                        'Up and coming' when card != null => Text(
                          '+${card.newHolders} holders',
                          style: VistaType.figures(VistaType.label)
                              .copyWith(color: VistaColors.long),
                        ),
                        _ => Text(
                          '${day >= 0 ? '▲' : '▼'}'
                          '${day.abs().toStringAsFixed(1)}% 24h',
                          style: VistaType.figures(VistaType.label)
                              .copyWith(color: vistaChangeColor(day)),
                        ),
                      },
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Rebuilds on [asset]'s quote at [venue] and on every price poll, with the
/// quote to show: null with none yet, or once polls have stopped being answered.
class LiveQuote extends StatelessWidget {
  const LiveQuote({
    super.key,
    required this.asset,
    required this.venue,
    required this.builder,
  });

  final String asset;
  final String venue;
  final Widget Function(BuildContext context, AssetPrice? quote) builder;

  @override
  Widget build(BuildContext context) {
    final quote = VenueQuotes.of(asset, venue);
    return ListenableBuilder(
      listenable: Listenable.merge([quote, PriceFeedHealth.polls]),
      builder: (context, _) =>
          builder(context, PriceFeedHealth.unavailable ? null : quote.value),
    );
  }
}

bool _isStale(String asset, String venue, AssetPrice? quote) =>
    quote != null &&
    isStaleQuote(quote, DateTime.now(), VenueQuotes.heldFor(asset, venue));

/// A venue and whether its quote is stale, in words, for a screen reader.
String venueStatus(String asset, String venue, AssetPrice? quote) {
  final label = Venues.label(venue);
  return _isStale(asset, venue, quote) ? '$label, stale' : label;
}

/// A row's venue, and whether its quote is stale. Its own age has no room here.
/// The mark comes first, so on a narrow row the label is what gets cut off.
String venueLine(String asset, String venue, AssetPrice? quote) {
  final label = Venues.label(venue);
  return _isStale(asset, venue, quote) ? 'Stale · $label' : label;
}

/// "▲5.6%", rounded once as a Decimal, with a space after the arrow if
/// [spaced], as the Favorites cards print it.
String changeArrowLabel(Decimal pct, {bool spaced = false}) =>
    '${pct >= Decimal.zero ? '▲' : '▼'}${spaced ? ' ' : ''}'
    '${pct.abs().round(scale: 1).toStringAsFixed(1)}%';

/// [m]'s real line at the venue ending at [quote], or nothing where the Gateway
/// has no line: a live row never draws simulated history.
Widget liveMarketLine(
  MarketItem m,
  AssetPrice? quote, {
  required double height,
  bool brand = false,
}) {
  final points = m.line;
  if (points == null || points.length < 2) return SizedBox(height: height);
  return MarketLineChart(
    id: m.id,
    changePct: 0,
    price: quote == null ? points.last : toPixels(quote.price.value),
    height: height,
    points: points,
    from: m.lineFrom,
    to: m.lineTo,
    brand: brand,
  );
}

/// A market's recent history in the app's line style ([SeriesChart]),
/// ending at the live [price] with a ringed dot: the period [changePct]
/// covers (24h for assets, 7 days for traders). Shared by the Explore cards
/// and the Favorites rail, so a market's line looks the same in both.
/// Simulated history; not market data.
class MarketLineChart extends StatelessWidget {
  const MarketLineChart({
    super.key,
    required this.id,
    required this.changePct,
    required this.price,
    required this.height,
    this.seriesKey,
    this.invert = false,
    this.points,
    this.from = 0,
    this.to = 1,
    this.brand = false,
  });

  final String id;

  /// Where [points] start and end across the period, from 0 to 1 (now):
  /// the chart is inset to that span, so a line from part of the period
  /// isn't stretched over all of it. Only [points] use it; simulated
  /// history fills the period.
  final double from;
  final double to;

  /// Draws Figma's "Chart · dot-matrix fill" ([VistaDotMatrixChart]),
  /// measured from where the period opened. The Favorites cards use it.
  final bool brand;

  /// Real closes, oldest first (the Gateway's sparkline). When given, the
  /// line is these ending at the live [price], not simulated history.
  final List<double>? points;

  /// Flips the line, so up is green for a short (where a falling price is
  /// the gain).
  final bool invert;

  /// Seeds the line's shape; defaults to the market's own.
  final String? seriesKey;
  final double changePct;
  final double price;
  final double height;

  @override
  Widget build(BuildContext context) {
    final base = toPixels(MarketPrices.base(id));
    final real = points;
    // The live price closes a line that runs up to now; one that stops
    // earlier ends at its own last close, with nothing drawn after it.
    final raw = real != null && real.length >= 2
        ? (to < 1 ? real : [...real.take(real.length - 1), price])
        : endAt(
            // Figma's Favorites line is 36 smooth points; the simulated
            // walk is eased to match. Real points above are never touched.
            (brand ? _eased : (List<double> v) => v)(
              bridgeSeries(
                seriesKey ?? 'explore/$id',
                base / (1 + changePct / 100),
                base,
                n: brand ? 36 : 42,
              ),
            ),
            price,
          );
    final series = invert ? [for (final v in raw) -v] : raw;
    final chart = _chart(series);
    if (real == null || real.length < 2 || (from <= 0 && to >= 1)) {
      return chart;
    }
    return LayoutBuilder(
      builder: (context, c) => !c.hasBoundedWidth
          ? chart
          : Padding(
              padding: EdgeInsets.only(
                left: c.maxWidth * from,
                right: c.maxWidth * (1 - to),
              ),
              child: chart,
            ),
    );
  }

  Widget _chart(List<double> series) {
    if (brand) {
      return VistaDotMatrixChart(
        values: series,
        open: series.first,
        height: height,
      );
    }
    final lo = series.reduce(math.min);
    final hi = series.reduce(math.max);
    final pad = (hi - lo) * 0.12;
    final endY = canvasY(series.last, lo - pad, hi + pad) / 403 * height;
    return SizedBox(
      height: height,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // The 3pt line reads heavy on small charts (the Favorites rail,
          // the Leaderboard), so they draw it at 1.5pt.
          Positioned.fill(
            child: SeriesChart(focus: series, lineWidth: height < 40 ? 1.5 : 3),
          ),
          Positioned(
            right: -6,
            top: endY - 6,
            child: MarketLineEndDot(up: series.last >= series.first),
          ),
        ],
      ),
    );
  }
}

/// A 5-point moving average that keeps the first and last values, so the
/// simulated walk reads as Figma's smooth line and still opens and closes
/// where it did.
List<double> _eased(List<double> v) {
  if (v.length < 5) return v;
  return [
    for (var i = 0; i < v.length; i++)
      if (i == 0 || i == v.length - 1)
        v[i]
      else
        () {
          final from = math.max(0, i - 2), to = math.min(v.length - 1, i + 2);
          var sum = 0.0;
          for (var j = from; j <= to; j++) {
            sum += v[j];
          }
          return sum / (to - from + 1);
        }(),
  ];
}

/// An open position's chart for its row (Portfolio, the position picker):
/// the app's line from the entry to the live price, flipped for a short so
/// green is always the gain. Simulated history.
class PositionLineChart extends StatelessWidget {
  const PositionLineChart({super.key, required this.position});

  final PortfolioPosition position;

  @override
  Widget build(BuildContext context) {
    final d = position.detail;
    final base = MarketPrices.shown(MarketPrices.base(d.symbol));
    // The line's shape from the entry to the market's base: only drawn.
    final change = divide(
      (base - d.entry) * Decimal.fromInt(100),
      d.entry,
      scale: 4,
    );
    if (base == Decimal.zero || change == null) return const SizedBox.shrink();
    return ValueListenableBuilder(
      valueListenable: MarketPrices.of(d.symbol),
      builder: (context, price, _) => MarketLineChart(
        id: d.symbol,
        // Starts at the entry, ends at the live price.
        changePct: toPixels(change),
        price: toPixels(price),
        height: 30,
        seriesKey: 'position/${d.symbol}/${d.entry}',
        invert: position.side == TradeSide.short,
      ),
    );
  }
}

/// The live end of the line: a dark ring with the side colour inside.
class MarketLineEndDot extends StatelessWidget {
  const MarketLineEndDot({super.key, required this.up});

  final bool up;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 12,
      height: 12,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        color: VistaColors.background,
        shape: BoxShape.circle,
      ),
      child: Container(
        width: 7,
        height: 7,
        decoration: BoxDecoration(
          color: up ? VistaColors.long : VistaColors.short,
          shape: BoxShape.circle,
        ),
      ),
    );
  }
}
