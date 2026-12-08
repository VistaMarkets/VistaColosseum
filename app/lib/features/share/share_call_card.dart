import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';

import '../../charting/brand_chart.dart';
import '../../design_system/design_system.dart';
import '../home/mock_trade_idea.dart';
import '../live/market_prices.dart';

/// A caller's record as the share images show it ("36 of 62 right"). The
/// Figma card's caller has the designed record; other demo callers get a
/// steady one per handle. Simulated, so a real (live) call shows none: the
/// Gateway has no record to give yet (rollout plan, "Data the design
/// needs").
(int right, int settled)? callerRecord(TradeIdea idea) {
  if (idea.callId != null) return null;
  final handle = idea.callerHandle;
  if (handle == 'kaito.eth') return (36, 62);
  final h = handle.codeUnits.fold<int>(7, (a, c) => (a * 31 + c) & 0xffff);
  final right = 18 + h % 30;
  return (right, right + 12 + (h ~/ 7) % 25);
}

/// The picture a shared call carries as its link preview (Figma "Share
/// card / Call", 617:4832): the Vista mark and the side, the caller and
/// their record, the call, the market from entry to now with the move, the
/// replay as a brand line, and the link. 346 × 182, the 1.91:1
/// link-preview shape.
class ShareCallCard extends StatelessWidget {
  const ShareCallCard({super.key, required this.idea, required this.link});

  final TradeIdea idea;

  /// The call's link without the scheme ("vistamarkets.xyz/c/…").
  final String link;

  static const double width = 346;
  static const double height = 182;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      height: height,
      child: ColoredBox(
        color: VistaColors.surface,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Header(idea: idea, mark: 20, word: 17, side: VistaType.minSize),
              const SizedBox(height: 6),
              _Caller(idea: idea, avatar: 18, name: 13, record: 11.5),
              const SizedBox(height: 4),
              Text(
                idea.question,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: VistaType.sectionDense,
              ),
              const SizedBox(height: 6),
              _Market(idea: idea, coin: 16, ticker: 13, prices: 11.5, move: 15),
              const SizedBox(height: 2),
              Expanded(child: _Line(idea: idea)),
              _Link(link, size: VistaType.minSize),
            ],
          ),
        ),
      ),
    );
  }
}

/// The same call as a story (Figma "Story / Call", 639:5350): 360 × 640,
/// the 9:16 shape Instagram and TikTok stories take, the call in large type
/// and the move as the hero.
class ShareCallStory extends StatelessWidget {
  const ShareCallStory({super.key, required this.idea, required this.link});

  final TradeIdea idea;
  final String link;

  static const double width = 360;
  static const double height = 640;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      height: height,
      child: ColoredBox(
        color: VistaColors.surface,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 40),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Header(idea: idea, mark: 28, word: 24, side: 13),
              const SizedBox(height: 36),
              _Caller(
                idea: idea,
                avatar: 40,
                name: 17,
                record: 13,
                stacked: true,
              ),
              const SizedBox(height: 22),
              Text(
                idea.question,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: VistaType.titleCalm,
              ),
              const SizedBox(height: 20),
              _Market(idea: idea, coin: 24, ticker: 15, prices: 13),
              const SizedBox(height: 14),
              _Move(idea: idea),
              const SizedBox(height: 20),
              Expanded(child: _Line(idea: idea)),
              const SizedBox(height: 24),
              _Link(link, size: 11.5),
            ],
          ),
        ),
      ),
    );
  }
}

/// The Vista mark and word on the left, the side on the right.
class _Header extends StatelessWidget {
  const _Header({
    required this.idea,
    required this.mark,
    required this.word,
    required this.side,
  });

  final TradeIdea idea;
  final double mark;
  final double word;
  final double side;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        VistaIcon(VistaAssets.shareLogo, size: mark * 1.14, height: mark),
        const SizedBox(width: 6),
        // Figma's Heavy; Open Runde's heaviest is Bold.
        Text('Vista', style: VistaType.titleDense.copyWith(fontSize: word)),
        const Spacer(),
        Text(
          idea.side.label.toUpperCase(),
          style: VistaType.bodyDense.copyWith(
            fontSize: side,
            fontWeight: FontWeight.w700,
            color: idea.side.color,
          ),
        ),
      ],
    );
  }
}

/// The caller's initial and handle, with their record where there is one.
class _Caller extends StatelessWidget {
  const _Caller({
    required this.idea,
    required this.avatar,
    required this.name,
    required this.record,
    this.stacked = false,
  });

  final TradeIdea idea;
  final double avatar;
  final double name;
  final double record;

  /// The story stacks the record under the name; the card runs them on.
  final bool stacked;

  @override
  Widget build(BuildContext context) {
    final r = callerRecord(idea);
    final handle = Text(
      idea.callerHandle,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: VistaType.bodyDense.copyWith(
        fontSize: name,
        fontWeight: stacked ? FontWeight.w700 : FontWeight.w600,
      ),
    );
    final rec = r == null
        ? null
        : Text(
            '${r.$1} of ${r.$2} right',
            style: VistaType.secondary.copyWith(fontSize: record),
          );
    return Row(
      children: [
        Container(
          width: avatar,
          height: avatar,
          alignment: Alignment.center,
          decoration: const BoxDecoration(
            color: VistaColors.surfaceRaised,
            shape: BoxShape.circle,
          ),
          child: Text(
            idea.callerHandle.isEmpty
                ? ''
                : idea.callerHandle.characters.first.toUpperCase(),
            style: VistaType.bodyDense.copyWith(
              fontSize: avatar * .42,
              fontWeight: FontWeight.w700,
              color: VistaColors.textSecondary,
              height: 1,
            ),
          ),
        ),
        SizedBox(width: avatar * .5),
        Flexible(
          child: stacked
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [handle, ?rec],
                )
              : Row(
                  children: [
                    Flexible(child: handle),
                    if (rec != null) ...[const SizedBox(width: 8), rec],
                  ],
                ),
        ),
      ],
    );
  }
}

/// The coin and ticker, "Entry … / Now …", and on the card the move at the
/// right. Prices at the market's whole-dollar share precision, as Figma
/// writes them ("$2,801").
class _Market extends StatelessWidget {
  const _Market({
    required this.idea,
    required this.coin,
    required this.ticker,
    required this.prices,
    this.move,
  });

  final TradeIdea idea;
  final double coin;
  final double ticker;
  final double prices;

  /// The move's size on the card; null on the story, which shows it big.
  final double? move;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: MarketPrices.of(idea.ticker),
      builder: (context, live, _) {
        final end = idea.exitPrice ?? live;
        String usd(Decimal v) => MarketPrices.formatDecimal(v, compact: true);
        final pct = idea.movePct(end);
        return Row(
          children: [
            VistaIcon(idea.coinAsset, size: coin),
            SizedBox(width: coin * .4),
            Text(
              idea.ticker,
              style: VistaType.bodyDense.copyWith(fontSize: ticker),
            ),
            SizedBox(width: coin * .4),
            Expanded(
              child: Text(
                'Entry ${usd(idea.callPrice)} / '
                '${idea.exitPrice == null ? 'Now' : 'Exit'} ${usd(end)}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: VistaType.figures(VistaType.secondary)
                    .copyWith(fontSize: prices),
              ),
            ),
            if (move case final size?)
              Text(
                _pct(pct),
                style: VistaType.figures(VistaType.bodyDense).copyWith(
                  fontSize: size,
                  fontWeight: FontWeight.w700,
                  color: pct >= Decimal.zero
                      ? VistaColors.long
                      : VistaColors.short,
                ),
              ),
          ],
        );
      },
    );
  }
}

/// The story's hero: "+5.97%" with "since call" (or "entry to exit").
class _Move extends StatelessWidget {
  const _Move({required this.idea});

  final TradeIdea idea;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: MarketPrices.of(idea.ticker),
      builder: (context, live, _) {
        final pct = idea.movePct(idea.exitPrice ?? live);
        return Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(
              _pct(pct),
              style: VistaType.amountEntry.copyWith(
                color: pct >= Decimal.zero
                    ? VistaColors.long
                    : VistaColors.short,
              ),
            ),
            const SizedBox(width: 10),
            Text(
              idea.exitPrice == null ? 'since call' : 'entry to exit',
              style: VistaType.bodyDense.copyWith(
                color: VistaColors.textSecondary,
              ),
            ),
          ],
        );
      },
    );
  }
}

/// The replay as the brand line (DESIGN_LANGUAGE §2b): the call's entry as
/// the leader, the end as the live tile.
class _Line extends StatelessWidget {
  const _Line({required this.idea});

  final TradeIdea idea;

  @override
  Widget build(BuildContext context) {
    final s = idea.script;
    return LayoutBuilder(
      builder: (context, c) => VistaBrandChart(
        // Canvas y grows downward; flipped to read as price.
        values: [for (final p in s.path) -p.dy],
        entry: -s.entryY,
        live: idea.exitPrice == null,
        ringColor: VistaColors.surface,
        height: c.maxHeight,
      ),
    );
  }
}

/// The link, in the ledger face, dim.
class _Link extends StatelessWidget {
  const _Link(this.link, {required this.size});

  final String link;
  final double size;

  @override
  Widget build(BuildContext context) => Text(
    link,
    maxLines: 1,
    style: VistaType.monoLabel.copyWith(
      fontSize: size,
      letterSpacing: 0,
      color: VistaColors.textSecondary,
    ),
  );
}

String _pct(Decimal pct) => signedPctOf(pct, dp: 2);
