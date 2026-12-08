import 'package:flutter/widgets.dart';

import '../../design_system/design_system.dart';
import '../live/market_prices.dart';
import '../people/trader_avatar.dart';
import 'markets_mock.dart';

/// Explore Traders' two highlights (Figma 668:5876, "Pair · highlights"):
/// the biggest market by cap and the most traded over 24h, each with its
/// trader, their 24h change, and the one figure. A side with no figure
/// (no volume yet) is left out rather than shown as a zero.
class TraderHighlights extends StatelessWidget {
  const TraderHighlights({super.key, required this.markets, this.onOpen});

  final List<MarketItem> markets;
  final ValueChanged<MarketItem>? onOpen;

  @override
  Widget build(BuildContext context) {
    MarketItem? top(double? Function(MarketItem) by) {
      MarketItem? best;
      double? bestValue;
      for (final m in markets) {
        final v = by(m);
        if (v == null) continue;
        if (bestValue == null || v > bestValue) {
          best = m;
          bestValue = v;
        }
      }
      return best;
    }

    final biggest = top((m) => m.sortValues['Market cap']);
    final traded = top(MarketsMock.traderVolumeM);
    final open = onOpen;
    final cards = <Widget>[
      if (biggest != null)
        _Highlight(
          label: 'Biggest market',
          market: biggest,
          figure: biggest.third,
          unit: 'cap',
          onTap: open == null ? null : () => open(biggest),
        ),
      if (traded != null)
        _Highlight(
          label: 'Most traded / 24h',
          market: traded,
          figure: volumeLabel(MarketsMock.traderVolumeM(traded)!),
          unit: 'volume',
          onTap: open == null ? null : () => open(traded),
        ),
    ];
    if (cards.isEmpty) return const SizedBox.shrink();
    if (cards.length == 1) return cards.single;
    return VistaWidgetPair(left: cards[0], right: cards[1]);
  }

  /// "$4.1M" from millions.
  static String volumeLabel(double millions) =>
      '\$${millions.toStringAsFixed(1)}M';
}

/// One highlight: the label, the trader (24pt avatar, name, 24h change at
/// the right), then the figure in 17 Bold with its unit.
class _Highlight extends StatelessWidget {
  const _Highlight({
    required this.label,
    required this.market,
    required this.figure,
    required this.unit,
    this.onTap,
  });

  final String label;
  final MarketItem market;
  final String figure;
  final String unit;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return VistaWidgetCard(
      label: label,
      onTap: onTap,
      semanticsLabel:
          '$label: ${market.name}, $figure $unit, '
          '${vistaChangeLabel(market.changePct)} over 24h',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              TraderAvatar(handle: market.id, size: 24),
              const SizedBox(width: VistaSpace.md),
              Expanded(
                child: Text(
                  market.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: VistaType.bodyDense,
                ),
              ),
              _Change(market.changePct),
            ],
          ),
          const SizedBox(height: VistaSpace.md),
          // The figure and its unit scale down together in a narrow card
          // (a 320 phone, 1.3x text) rather than overflow or split.
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(figure, style: VistaType.figures(VistaType.sectionDense)),
                const SizedBox(width: VistaSpace.sm),
                Text(
                  unit,
                  style: VistaType.body.copyWith(
                    color: VistaColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// One trader market on the board (Figma "Trader row", 370 × 64): its place
/// in the ledger face, the trader's avatar, name and cap, then the price
/// over its 24h change. On the page's background, no card.
class TraderBoardRow extends StatelessWidget {
  const TraderBoardRow({
    super.key,
    required this.rank,
    required this.market,
    this.onPressed,
  });

  final int rank;
  final MarketItem market;
  final VoidCallback? onPressed;

  static const double height = 64;

  @override
  Widget build(BuildContext context) {
    final m = market;
    return ValueListenableBuilder(
      valueListenable: MarketPrices.of(m.id),
      builder: (context, price, _) {
        final shown = MarketPrices.formatDecimal(price, compact: true);
        return Semantics(
          button: true,
          label:
              '$rank, ${m.name}, ${m.third} cap, $shown, '
              '${vistaChangeLabel(m.changePct)} over 24h',
          excludeSemantics: true,
          child: VistaPressable(
            scale: 0.98,
            onTap: onPressed,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: height),
              child: Row(
                children: [
                  SizedBox(
                    width: 20,
                    child: Text(
                      '$rank',
                      style: VistaType.monoValue.copyWith(
                        color: VistaColors.textSecondary,
                      ),
                    ),
                  ),
                  TraderAvatar(handle: m.id, size: 40),
                  const SizedBox(width: VistaSpace.xl),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          m.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: VistaType.bodyDense,
                        ),
                        const SizedBox(height: VistaSpace.xxs),
                        Text(
                          '${m.third} cap',
                          maxLines: 1,
                          style: VistaType.secondary,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: VistaSpace.md),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        shown,
                        style: VistaType.figures(VistaType.bodyDense),
                      ),
                      const SizedBox(height: VistaSpace.xxs),
                      _Change(m.changePct),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// "▲ 2.4%" / "▼ 1.8%", 13 Semibold in the direction colour.
class _Change extends StatelessWidget {
  const _Change(this.pct);

  final double pct;

  @override
  Widget build(BuildContext context) {
    final up = pct >= 0;
    return Text(
      '${up ? '▲' : '▼'} ${pct.abs().toStringAsFixed(1)}%',
      style: VistaType.figures(VistaType.body)
          .copyWith(color: up ? VistaColors.long : VistaColors.short),
    );
  }
}
