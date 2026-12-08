import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';

import '../../design_system/design_system.dart';
import '../../scenario/scenario.dart';
import '../live/live_feed.dart';
import '../notifications/position_watch.dart' show liquidationOf;
import '../portfolio/open_order_card.dart';
import '../portfolio/orders_state.dart';
import '../portfolio/portfolio_mock.dart';
import '../portfolio/portfolio_screen.dart'
    show PortfolioListsScreen, showClosedTradeReceipt;
import '../portfolio/portfolio_session.dart';
import '../portfolio/position_sheet.dart';
import '../portfolio/trade_history.dart';
import '../share/system_share.dart';

/// The asset page's Activity tab (Figma 1070:6755, 1070:6904): your open
/// position on this market as one card, your pending orders on it when
/// there are any (as Portfolio's Orders tab draws them, with Cancel), then
/// your past trades on it.
///
/// The card is the asset, side and leverage beside Share P/L, then its
/// figures in boxes two across, label and figure on one line (the owner
/// asked for it as compact as it goes, 2026-12-04). Spacing, labels and
/// copy are Figma's; the one change is the labels' size, 11 where Figma
/// draws 10 and 10.5, because no text in the app goes under
/// [VistaType.minSize]. Funding shows when the position reports it
/// ([PortfolioPosition.fundingCents]); live positions don't yet, and the
/// box is left out rather than estimated.
class ActivityPanel extends StatelessWidget {
  const ActivityPanel({super.key, required this.ticker});

  /// The market's symbol, "ETH".
  final String ticker;

  /// Past trades the panel lists; the rest are behind See all.
  static const int pastShown = 3;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      Scenario.positions,
      OrdersState.open,
      TradeHistory.closed,
    ]),
    builder: (context, _) {
      final open = [
        for (final p in Scenario.positions.value)
          if (p.detail.symbol == ticker) p,
      ];
      final orders = [
        for (final o in OrdersState.open.value)
          if (o.symbol == ticker) o,
      ];
      final past = [
        for (final t in TradeHistory.closed.value)
          if (t.symbol == ticker) t,
      ];
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (open.isEmpty)
            _NoneCard(
              label: 'YOUR POSITION',
              line: 'No open $ticker position. Long or Short below opens one.',
            ),
          for (final (i, p) in open.indexed) ...[
            if (i > 0) const SizedBox(height: _gap),
            _PositionCard(position: p),
          ],
          // Orders waiting to fill: left out when there are none, since the
          // position card above already says how to open one.
          if (orders.isNotEmpty) ...[
            _SectionHeader(
              label: 'PENDING ORDERS',
              seeAllLabel: 'See all orders',
              onSeeAll: () =>
                  Navigator.of(context)
                      .push(PortfolioListsScreen.route(initialTab: 1)),
            ),
            for (final (i, o) in orders.indexed) ...[
              if (i > 0) const SizedBox(height: VistaSpace.sm),
              OpenOrderCard(
                key: ValueKey(o.id),
                order: o,
                // Real orders (live portfolio) are view-only.
                onCancel: PortfolioSession.live
                    ? null
                    : () => cancelOpenOrder(context, o),
              ),
            ],
          ],
          // Figma titles the header 'Recent Transactions' over trades and
          // 'PAST TRADES' over none (1070:6755, 1070:6904).
          _SectionHeader(
            label: past.isEmpty ? 'PAST TRADES' : 'Recent Transactions',
            onSeeAll: past.isEmpty
                ? null
                : () =>
                      Navigator.of(context)
                          .push(PortfolioListsScreen.route(initialTab: 2)),
          ),
          if (past.isEmpty)
            _NoneCard(line: 'Trades you close on $ticker show here.')
          else
            _PastCard(trades: past.take(pastShown).toList()),
        ],
      );
    },
  );
}

/// Between the panel's pieces (Figma 12).
const double _gap = VistaSpace.xl;

/// Figma's card: Surface, corners of 24.
BoxDecoration get _card => BoxDecoration(
  color: VistaColors.surface,
  borderRadius: BorderRadius.circular(24),
);

/// Figma: Geist Mono Medium 10.5 at +8%, as the Market tab's widgets.
final TextStyle _caps = VistaType.monoLabel.copyWith(
  fontWeight: FontWeight.w500,
  letterSpacing: VistaType.minSize * .08,
);

/// An open position: asset, side and leverage beside Share P/L, then its
/// figures two across. The figures open the position sheet, where the
/// exits are set.
class _PositionCard extends StatelessWidget {
  const _PositionCard({required this.position});

  final PortfolioPosition position;

  /// Figma: boxes 36 tall, 6 apart, 12 in from the card.
  static const double _boxGap = 6;

  /// Figma's header row: 60 tall, the asset 4 in from the boxes' edge.
  static const double _headerHeight = 60;

  @override
  Widget build(BuildContext context) {
    final p = position;
    final d = p.detail;
    String price(Decimal v) =>
        formatUsdDecimal(v, decimals: d.decimals < 2 ? 2 : d.decimals);
    // As the position sheet: a 1x long paid in full has no liquidation.
    final liquidates =
        d.liquidation != null || !(p.leverage <= 1 && p.side == TradeSide.long);
    final boxes = <_Box>[
      _Box('P/L', d.pnl, color: p.pnlColor),
      _Box('MARGIN', formatCents(p.marginCents)),
      _Box('SIZE', formatCents(p.notionalCents)),
      _Box('ENTRY', price(d.entry)),
      if (liquidates) _Box('LIQ', price(liquidationOf(p))),
      if (p.fundingCents case final f?)
        _Box(
          'FUNDING',
          f == 0
              ? formatCents(0)
              : '${f < 0 ? '−' : '+'}${formatCents(f.abs())}',
        ),
      _Box(
        'TP',
        d.takeProfitSet ? price(d.takeProfit) : 'Not set',
        color: d.takeProfitSet ? null : VistaColors.textSecondary,
      ),
      _Box(
        'SL',
        d.stopLossSet ? price(d.stopLoss) : 'Not set',
        color: d.stopLossSet ? null : VistaColors.textSecondary,
      ),
    ];
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: VistaSpace.xl,
        vertical: VistaSpace.sm,
      ),
      decoration: _card,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, box) => ConstrainedBox(
              constraints: const BoxConstraints(minHeight: _headerHeight),
              child: Row(
                children: [
                  const SizedBox(width: VistaSpace.xs),
                  Expanded(
                    child: Semantics(
                      label: '${p.title}, ${p.tag}',
                      excludeSemantics: true,
                      child: Row(
                        children: [
                          if (p.coinAsset case final coin?)
                            VistaIcon(coin, size: 28)
                          else
                            Container(
                              width: 28,
                              height: 28,
                              alignment: Alignment.center,
                              decoration: const BoxDecoration(
                                color: VistaColors.surfaceRaised,
                                shape: BoxShape.circle,
                              ),
                              child: Text(
                                p.initial ?? '',
                                style: VistaType.bodyDense.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          const SizedBox(width: VistaSpace.md),
                          Flexible(
                            child: Text(
                              p.title,
                              style: VistaType.bodyDense,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: VistaSpace.md),
                          Text(
                            p.tag,
                            maxLines: 1,
                            style: VistaType.secondary.copyWith(
                              fontWeight: FontWeight.w600,
                              color: p.side.color,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: VistaSpace.sm),
                  // On a narrow phone or at large text the pill keeps its
                  // arrow and drops the words, so the asset and side keep
                  // their room.
                  _SharePnl(
                    position: p,
                    compact:
                        box.maxWidth <
                        _SharePnl.fullBelow *
                            MediaQuery.textScalerOf(context).scale(1),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: VistaSpace.lg),
          Semantics(
            button: true,
            label: 'Open ${p.title} position',
            child: VistaPressable(
              scale: 0.99,
              onTap: () => showPositionSheet(context, p, fromMarket: true),
              child: Column(
                children: [
                  for (var i = 0; i < boxes.length; i += 2) ...[
                    if (i > 0) const SizedBox(height: _boxGap),
                    // Always two across, as Figma's grid: an odd last box
                    // (no funding reported, or no liquidation at 1x)
                    // keeps its width and leaves the slot beside it empty.
                    Row(
                      children: [
                        Expanded(child: boxes[i]),
                        const SizedBox(width: _boxGap),
                        Expanded(
                          child: i + 1 < boxes.length
                              ? boxes[i + 1]
                              : const SizedBox.shrink(),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// One figure: its label on the left, the figure on the right, straight
/// on the card with no fill (Figma: 36 tall, 10 in; Geist Mono Medium at
/// +6% over a 15 Bold figure).
class _Box extends StatelessWidget {
  const _Box(this.label, this.value, {this.color});

  final String label;
  final String value;
  final Color? color;

  static const double height = 36;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '$label $value',
    excludeSemantics: true,
    child: Container(
      constraints: const BoxConstraints(minHeight: height),
      padding: const EdgeInsets.symmetric(horizontal: 10),
      // The label at its own width, up to 60% of the box, and the figure
      // taking the rest, flush right as Figma's space-between. A Flexible
      // label would hold half the box and leave the figure short of the
      // edge.
      child: LayoutBuilder(
        builder: (context, c) => Row(
          children: [
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: c.maxWidth * .6),
              child: Text(
                label,
                style: VistaType.monoLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: VistaSpace.sm),
            Expanded(
              child: Align(
                alignment: Alignment.centerRight,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    value,
                    maxLines: 1,
                    style: VistaType.figures(
                      VistaType.bodyDense.copyWith(fontWeight: FontWeight.w700),
                    ).copyWith(color: color ?? VistaColors.textPrimary),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Figma's Share P/L: a Raised pill, 32 tall, in a 44 tap box. Sends the
/// position's P/L as a line of text; no share card is designed for it yet.
class _SharePnl extends StatelessWidget {
  const _SharePnl({required this.position, this.compact = false});

  final PortfolioPosition position;

  /// The arrow alone, in a 44 circle's worth of room.
  final bool compact;

  /// The header width, at 1x text, below which the pill drops its words.
  static const double fullBelow = 300;

  @override
  Widget build(BuildContext context) {
    final p = position;
    return Semantics(
      button: true,
      label: 'Share P/L',
      excludeSemantics: true,
      child: VistaPressable(
        onTap: () => SystemShare.share(
          context,
          text:
              'My ${p.detail.symbol} ${p.side.label.toLowerCase()} '
              '${leverageLabel(p.leverage)}: ${p.detail.pnl} '
              '(${p.pnlPercent}) on Vista',
        ),
        child: SizedBox(
          height: VistaSize.tapTarget,
          child: Center(
            child: Container(
              height: 32,
              padding: compact
                  ? const EdgeInsets.symmetric(horizontal: 7)
                  : const EdgeInsets.only(left: 12, right: 14),
              decoration: BoxDecoration(
                color: VistaColors.surfaceRaised,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.north_east_rounded,
                    size: 16,
                    color: VistaColors.textPrimary,
                  ),
                  if (!compact) ...[
                    const SizedBox(width: 6),
                    Text(
                      'Share P/L',
                      style: VistaType.secondary.copyWith(
                        fontWeight: FontWeight.w600,
                        color: VistaColors.textPrimary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Past trades' header, above their card: the label and See all (Figma:
/// 8 above, 4 in at each side). It holds the panel's 12 gaps on either
/// side, so See all's tap box runs from card to card, 48 tall, while its
/// words sit where Figma puts them.
class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.label,
    this.onSeeAll,
    this.seeAllLabel = 'See all trades',
  });

  final String label;
  final VoidCallback? onSeeAll;

  /// What See all opens, for screen readers.
  final String seeAllLabel;

  static const EdgeInsets _pad = EdgeInsets.only(
    top: _gap + VistaSpace.md,
    bottom: _gap,
  );

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Padding(
          padding: _pad.copyWith(left: VistaSpace.xs),
          child: Text(label, style: _caps, maxLines: 1),
        ),
      ),
      if (onSeeAll case final tap?)
        Semantics(
          button: true,
          label: seeAllLabel,
          excludeSemantics: true,
          child: VistaPressable(
            onTap: tap,
            child: Padding(
              padding: _pad.copyWith(left: VistaSpace.xl, right: VistaSpace.xs),
              child: Text(
                'See all ›',
                style: VistaType.secondary.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ),
    ],
  );
}

/// Closed trades on this market, newest first: side and leverage, entry to
/// exit, then the realised P/L, its percent and when. A row opens its
/// receipt, as History's do.
class _PastCard extends StatelessWidget {
  const _PastCard({required this.trades});

  final List<ClosedTrade> trades;

  /// Straight on the page with no card behind it (the owner's call,
  /// 2026-12-05), its rows on the header's 4 inset so the label, the trades
  /// and their hairlines share one edge.
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: VistaSpace.xs),
    child: Column(
      children: [
        for (final (i, t) in trades.indexed) ...[
          if (i > 0)
            const ColoredBox(
              color: VistaColors.line,
              child: SizedBox(height: 1, width: double.infinity),
            ),
          _PastRow(trade: t),
        ],
      ],
    ),
  );
}

class _PastRow extends StatelessWidget {
  const _PastRow({required this.trade});

  final ClosedTrade trade;

  @override
  Widget build(BuildContext context) {
    final t = trade;
    final when = t.closed == 'now' ? 'now' : t.closed;
    final quiet = VistaType.figures(VistaType.secondary);
    return Semantics(
      button: true,
      label:
          '${t.tag}, ${formatUsdDecimal(t.entry, decimals: 2)} to '
          '${formatUsdDecimal(t.exit, decimals: 2)}, ${t.pnl}, '
          '${t.pnlPercent}, closed $when',
      excludeSemantics: true,
      child: VistaPressable(
        scale: 0.99,
        onTap: () => showClosedTradeReceipt(context, t),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 11),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t.tag,
                      style: VistaType.bodyDense.copyWith(color: t.side.color),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${formatUsdDecimal(t.entry, decimals: 2)} → '
                      '${formatUsdDecimal(t.exit, decimals: 2)}',
                      style: quiet,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: VistaSpace.xl),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    t.pnl,
                    style: VistaType.figures(VistaType.bodyDense)
                        .copyWith(color: t.pnlColor),
                  ),
                  const SizedBox(height: 2),
                  Text('${t.pnlPercent} · $when', style: quiet),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A card with nothing to list yet: the label (when it has one) and one
/// line saying so (Figma 1070:6904). Never a zero dressed as a figure.
/// Without a label it stands under a section header, so like the trades it
/// replaces it has no card behind it (the owner's call, 2026-12-05), its
/// line on the header's 4 inset.
class _NoneCard extends StatelessWidget {
  const _NoneCard({this.label, required this.line});

  final String? label;
  final String line;

  @override
  Widget build(BuildContext context) => Container(
    padding: label == null
        ? const EdgeInsets.symmetric(horizontal: VistaSpace.xs)
        : const EdgeInsets.fromLTRB(
            VistaSpace.gutter,
            VistaSpace.xxl,
            VistaSpace.gutter,
            VistaSpace.gutter,
          ),
    decoration: label == null ? null : _card,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (label case final l?) ...[
          Text(l, style: _caps, maxLines: 1),
          const SizedBox(height: VistaSpace.xxl),
        ],
        Text(
          line,
          style: VistaType.bodyDense.copyWith(
            fontWeight: FontWeight.w500,
            color: VistaColors.textSecondary,
          ),
        ),
      ],
    ),
  );
}
