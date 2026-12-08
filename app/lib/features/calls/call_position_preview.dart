import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';

import '../../charting/brand_chart.dart';
import '../../design_system/design_system.dart';
import '../home/mock_trade_idea.dart';
import '../live/live_feed.dart';
import '../live/market_prices.dart';

/// The position behind the call (Figma's card under the text): coin,
/// ticker and entry, the move since entry as the hero, live, then the
/// replay since entry as a brand line. No planned TP/SL.
class CallPositionPreview extends StatelessWidget {
  const CallPositionPreview({
    super.key,
    required this.idea,
    this.inInbox = false,
    this.leverage,
  });

  final TradeIdea idea;
  final bool inInbox;
  final int? leverage;

  @override
  Widget build(BuildContext context) {
    final places = MarketPrices.decimalsOf(idea.callPrice);
    final script = idea.script;
    final entry = formatUsdDecimal(idea.callPrice, decimals: places);
    return ValueListenableBuilder(
      valueListenable: MarketPrices.of(idea.ticker),
      builder: (context, live, _) {
        final price = idea.exitPrice ?? live;
        final pct = idea.movePct(price);
        final up = pct >= Decimal.zero;
        return Container(
          padding: inInbox
              ? const EdgeInsets.all(VistaSpace.lg)
              : const EdgeInsets.fromLTRB(
                  VistaSpace.gutter,
                  VistaSpace.gutter,
                  VistaSpace.gutter,
                  VistaSpace.md,
                ),
          decoration: BoxDecoration(
            color: VistaColors.surface,
            borderRadius: BorderRadius.circular(VistaRadius.card),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  VistaIcon(
                    idea.coinAsset,
                    size: inInbox ? 26 : VistaSize.avatar,
                  ),
                  const SizedBox(width: VistaSpace.lg),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(idea.ticker, style: VistaType.bodyDense),
                        Text(
                          inInbox
                              ? '${leverage == null ? '' : '${leverage}x / '}'
                                    'Entry $entry / ${idea.exitPrice == null ? 'Now' : 'Exit'} '
                                    '${MarketPrices.formatDecimal(price)}'
                              : 'Entry $entry',
                          style: VistaType.figures(VistaType.secondary),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: VistaSpace.sm),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        signedPctOf(pct),
                        style: VistaType.sectionCalm.copyWith(
                          fontFamily: VistaType.numberFamily,
                          color: up ? VistaColors.long : VistaColors.short,
                        ),
                      ),
                      Text(
                        inInbox ? 'since call' : 'since entry',
                        style: VistaType.secondarySmall,
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: VistaSpace.md),
              // The replay's shape, as the card will play it. Canvas y grows
              // downward, so it is flipped to read as price.
              VistaBrandChart(
                values: [for (final pt in script.path) -pt.dy],
                entry: -script.entryY,
                live: idea.exitPrice == null,
                height: inInbox ? 60 : _chartHeight,
              ),
            ],
          ),
        );
      },
    );
  }

  static const _chartHeight = 72.0;
}
