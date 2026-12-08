import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';

import '../../app_shell.dart';
import '../../design_system/design_system.dart';
import '../../scenario/scenario.dart';
import '../calls/make_call.dart';
import '../funding/deposit_screens.dart';
import '../invite/invite_sheet.dart';
import '../live/live_feed.dart';
import '../live/market_prices.dart';
import '../make_market/make_market_flow.dart';
import '../market/market_mock.dart';
import '../market/your_market_screen.dart';
import '../people/follow_list_screen.dart';
import '../people/traders_session.dart';
import '../profile/receipts_screen.dart';
import 'orders_state.dart';
import 'portfolio_mock.dart';
import 'position_sheet.dart';
import 'trade_history.dart';

// Portfolio's widgets below the balance (Figma done 103:1984, 274:8209 and
// the empty 636:5423). Every one is a "Widget / …" in Figma: 370 wide on
// the page's 16 gutter, radius 24, padding 14 / 16 / 16 / 16, the label in
// caps, 10 under it to the body. The cash line and positions sit on the
// page with no fill; the rest are cards on the surface.

const double _radius = 24;
const EdgeInsets _pad = EdgeInsets.fromLTRB(16, 14, 16, 16);
const double _labelGap = 10;

/// 13 Medium in the quiet grey: every widget's second line.
TextStyle get _quiet =>
    VistaType.secondary.copyWith(color: VistaColors.textSecondary);

/// 11.5 Semibold in the muted grey: a label's count at the right ("0 open").
TextStyle get _count => VistaType.capsLabel.copyWith(
  letterSpacing: 0,
  color: VistaColors.textMuted,
);

/// 28 Heavy, tracked −1, on Figma's 33 line: the pair's figures.
TextStyle get _figure => VistaType.figures(VistaType.heroDense)
    .copyWith(fontWeight: FontWeight.w800, letterSpacing: -1, height: 33 / 28);

/// 17 Semibold on a 20 line: an empty card's line ("No open positions").
TextStyle get _emptyTitle =>
    VistaType.headline.copyWith(fontWeight: FontWeight.w600, height: 20 / 17);

class _Card extends StatelessWidget {
  const _Card({
    required this.child,
    this.padding = _pad,
    this.height,
    this.fill = true,
    this.onTap,
    this.label,
    this.background,
  });

  final Widget child;
  final EdgeInsets padding;
  final double? height;
  final bool fill;
  final VoidCallback? onTap;

  /// Read for the whole card when it is one button.
  final String? label;

  /// The ASCII scene behind the copy, clipped to the card.
  final Widget? background;

  @override
  Widget build(BuildContext context) {
    Widget card = Container(
      // Figma's height, grown by the user's text size rather than cut.
      constraints: BoxConstraints(minHeight: height ?? 0),
      clipBehavior: background == null ? Clip.none : Clip.antiAlias,
      decoration: BoxDecoration(
        color: fill ? VistaColors.surface : null,
        borderRadius: BorderRadius.circular(_radius),
      ),
      child: Stack(
        children: [
          if (background != null) Positioned.fill(child: background!),
          Padding(padding: padding, child: child),
        ],
      ),
    );
    if (onTap != null) {
      card = Semantics(
        button: true,
        label: label,
        excludeSemantics: label != null,
        child: VistaPressable(scale: 0.98, onTap: onTap, child: card),
      );
    }
    return card;
  }
}

/// A still scene at its Figma box inside a card: right-aligned at [width]
/// (or the card's whole width), full height, never read or tapped.
class _Scene extends StatelessWidget {
  const _Scene(this.asset, {this.width, this.start = 0.15, this.full = 0.55});

  final String asset;
  final double? width;

  /// Where the art starts to show and where it is full, as parts of its
  /// width ([VistaSceneFade]). Later where the card's words run further
  /// right (Invite friends' "43 joined / \$4,812 earned").
  final double start;
  final double full;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: ExcludeSemantics(
      child: Align(
        alignment: Alignment.centerRight,
        child: SizedBox(
          width: width,
          height: double.infinity,
          child: VistaSceneFade(
            start: start,
            full: full,
            child: Image.asset(
              asset,
              fit: BoxFit.cover,
              alignment: Alignment.centerRight,
              filterQuality: FilterQuality.medium,
            ),
          ),
        ),
      ),
    ),
  );
}

/// A widget with a linked label (Positions, See all positions): the caps
/// label and the link ("See all ›") on a 16 line 14 under the top, and
/// [body] 10 under that. The label row is laid out 44 tall, centred on
/// that line and drawn over the body's top, so the link's whole target is
/// inside the card and the type still sits where Figma puts it.
class _Labeled extends StatelessWidget {
  const _Labeled({
    required this.text,
    required this.link,
    required this.onLink,
    required this.body,
  });

  final String text;
  final String link;
  final VoidCallback onLink;
  final Widget body;

  static const double _top = 14;
  static const double _line = 16;

  /// How far the 44 row reaches above and below the 16 line.
  static const double _reach = (VistaSize.tapTarget - _line) / 2;

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: _top + _line + _labelGap),
          child: body,
        ),
        Positioned(
          top: _top - _reach,
          left: 0,
          right: 0,
          height: VistaSize.tapTarget,
          child: Row(
            children: [
              Expanded(
                child: Text(
                  text,
                  style: VistaType.capsLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Semantics(
                button: true,
                label: link.replaceAll(' ›', ''),
                excludeSemantics: true,
                child: VistaPressable(
                  onTap: onLink,
                  child: Container(
                    height: VistaSize.tapTarget,
                    alignment: Alignment.centerRight,
                    padding: const EdgeInsets.only(left: VistaSpace.md),
                    child: Text(
                      link,
                      style: VistaType.body.copyWith(
                        color: VistaColors.textSecondary,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// An empty card (Figma 636:5423): the label and its count, the line in 17
/// Semibold over a 13 Medium reason, and a raised pill at the right.
class _EmptyCard extends StatelessWidget {
  const _EmptyCard({
    required this.label,
    required this.count,
    required this.title,
    required this.reason,
    required this.action,
    required this.onAction,
    this.onSeeAll,
  });

  final String label;
  final String count;
  final String title;
  final String reason;
  final String action;
  final VoidCallback onAction;

  /// Puts "See all ›" where the count is, for lists that still hold
  /// something (resting orders, closed trades) with nothing open.
  final VoidCallback? onSeeAll;

  @override
  Widget build(BuildContext context) {
    final card = _Card(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 14,
            child: Row(
              children: [
                Expanded(child: Text(label, style: VistaType.capsLabel)),
                if (onSeeAll == null) Text(count, style: _count),
              ],
            ),
          ),
          // Figma: the line 14 under the label.
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: _emptyTitle),
                    const SizedBox(height: 4),
                    Text(reason, style: _quiet),
                  ],
                ),
              ),
              const SizedBox(width: VistaSpace.sm),
              VistaPaperPill(label: action, raised: true, onPressed: onAction),
            ],
          ),
        ],
      ),
    );
    if (onSeeAll == null) return card;
    // The link on the label's line, its 44 row inside the card.
    return Stack(
      children: [
        card,
        Positioned(
          top: 16 + 7 - VistaSize.tapTarget / 2,
          right: 16,
          height: VistaSize.tapTarget,
          child: Semantics(
            button: true,
            label: 'See all',
            excludeSemantics: true,
            child: VistaPressable(
              onTap: onSeeAll,
              child: Container(
                alignment: Alignment.centerRight,
                padding: const EdgeInsets.only(left: VistaSpace.md),
                child: Text(
                  'See all ›',
                  style: VistaType.body.copyWith(
                    color: VistaColors.textSecondary,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Your market.

/// "Your market" (Figma 103:2069, 274:8164, 648:5370). Three states:
///
/// - **make**: no market yet. "Make a market", "Get started ›" in the
///   highlighter, the mountains at sunrise at the right. Opens the
///   make-market flow.
/// - **locked**: no market and no money in the account (the empty frame).
///   "Deposit $100 / to make your market" over the pre-dawn horizon. Opens
///   Deposit.
/// - **live**: a listed market. The ticker in the label, the unit price in
///   22 Heavy, its 24h move and the fees it has earned, over the sunrise.
///   Opens the market.
class PortfolioMarketCard extends StatelessWidget {
  const PortfolioMarketCard({
    super.key,
    required this.hasMarket,
    required this.ticker,
    required this.locked,
    this.owner,
  });

  final bool hasMarket;
  final String ticker;

  /// No market and an empty account.
  final bool locked;

  /// Whose market it is when it isn't the user's (the copier persona sees
  /// the creator's); null for the user's own.
  final String? owner;

  @override
  Widget build(BuildContext context) {
    if (hasMarket) return _live(context);
    if (locked) return _locked(context);
    return _make(context);
  }

  Widget _make(BuildContext context) => _Card(
    height: 98,
    label: 'Make a market',
    onTap: () => Navigator.of(context).push(MakeMarketFlow.route()),
    background: const _Scene(VistaAssets.portfolioMarketAscii, width: 232),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('YOUR MARKET', style: VistaType.capsLabel),
        const SizedBox(height: 6),
        Text('Make a market', style: VistaType.titleDense),
        const SizedBox(height: 6),
        Text(
          'Get started ›',
          style: VistaType.bodyDense.copyWith(color: VistaColors.highlighter),
        ),
      ],
    ),
  );

  Widget _locked(BuildContext context) => _Card(
    height: 96,
    padding: const EdgeInsets.fromLTRB(16, 17, 16, 14),
    label: 'Your market. Deposit \$100 to make your market',
    onTap: () => showDepositSheet(context),
    background: const _Scene(VistaAssets.portfolioMarketLockedAscii),
    child: Row(
      children: [
        Expanded(
          child: _liveCopy(
            label: 'YOUR MARKET',
            figure: r'Deposit $100',
            line: Text(
              'to make your market',
              style: VistaType.body.copyWith(
                fontWeight: FontWeight.w700,
                color: VistaColors.textSecondary,
              ),
            ),
          ),
        ),
        const _Chevron(),
      ],
    ),
  );

  Widget _live(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([Scenario.ownCap, Scenario.feeEntries]),
      builder: (context, _) {
        final cap = Scenario.ownCapCents;
        final price = cap == null
            ? '—'
            : formatUnitPrice(cap, YourMarketMock.supplyUnits);
        final fees = formatCents(Scenario.marketFeesCents);
        final move = cap == null ? null : _dayMove(cap);
        final who = owner == null
            ? 'YOUR MARKET'
            : "${owner!.toUpperCase()}'S MARKET";
        final bold = VistaType.body.copyWith(fontWeight: FontWeight.w700);
        final quiet = VistaType.secondary.copyWith(
          color: VistaColors.textSecondary,
        );
        return _Card(
          height: 96,
          padding: const EdgeInsets.fromLTRB(16, 17, 16, 14),
          label:
              '${owner == null ? 'Your market' : "$owner's market"}, '
              '$ticker. $price. '
              '${move == null ? '' : '${move.$2} 24 hours. '}'
              '$fees fees earned',
          onTap: () => Navigator.of(context).push(YourMarketScreen.route()),
          background: const _Scene(VistaAssets.portfolioMarketLiveAscii),
          child: Row(
            children: [
              Expanded(
                child: _liveCopy(
                  label: '$who / ${ticker.toUpperCase()}',
                  figure: price,
                  line: Text.rich(
                    TextSpan(
                      children: [
                        if (move != null) ...[
                          TextSpan(
                            text: '${move.$2} ',
                            style: bold.copyWith(
                              color: move.$1
                                  ? VistaColors.long
                                  : VistaColors.short,
                            ),
                          ),
                          TextSpan(text: '24h', style: quiet),
                          TextSpan(
                            text: '  /  ',
                            style: quiet.copyWith(color: _slash),
                          ),
                        ],
                        TextSpan(
                          text: fees,
                          style: bold.copyWith(color: VistaColors.textPrimary),
                        ),
                        TextSpan(text: ' fees earned', style: quiet),
                      ],
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              const _Chevron(),
            ],
          ),
        );
      },
    );
  }

  /// The divider between the move and the fees (Figma #45413B).
  static const Color _slash = VistaColors.line;

  /// Up or down, and "▲ 4.3%", over the day: the cap's 1D move against
  /// where the day opened. Null when the day opened at nothing.
  static (bool, String)? _dayMove(int cap) {
    final day = PortfolioMock.spans.indexOf('1D');
    final move = Scenario.ownCapMoveCents(day);
    final open = cap - move;
    if (open <= 0) return null;
    final pct = (move.abs() * 100 / open).toStringAsFixed(1);
    return (move >= 0, '${move >= 0 ? '▲' : '▼'} $pct%');
  }

  Widget _liveCopy({
    required String label,
    required String figure,
    required Widget line,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: VistaType.capsLabel,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 3),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            figure,
            style: VistaType.figures(VistaType.sectionCalm)
                .copyWith(fontWeight: FontWeight.w800, letterSpacing: -1),
          ),
        ),
        const SizedBox(height: 3),
        line,
      ],
    );
  }
}

/// The market card's "›": 20 Bold in the quiet grey.
class _Chevron extends StatelessWidget {
  const _Chevron();

  @override
  Widget build(BuildContext context) => Text(
    '›',
    style: VistaType.titleDense.copyWith(
      fontWeight: FontWeight.w700,
      color: VistaColors.textSecondary,
    ),
  );
}

// ---------------------------------------------------------------------------
// Positions.

/// Figma's position row (103:2079): the coin at 30, 12 to the name in 15
/// Semibold over the side and leverage in 13 Semibold in the side's colour;
/// at the right the P/L in 15 Semibold in its colour over its percent in 13
/// Medium. 58 tall, 11 above and below.
class PortfolioPositionRow extends StatelessWidget {
  const PortfolioPositionRow({super.key, required this.position, this.onTap});

  final PortfolioPosition position;
  final VoidCallback? onTap;

  static const double height = 58;
  static const double _coin = 30;

  @override
  Widget build(BuildContext context) {
    final p = position;
    final pnl = p.detail.pnl;
    return Semantics(
      button: onTap != null,
      label: '${p.title}, ${p.tag}, $pnl, ${p.pnlPercent}',
      excludeSemantics: true,
      child: VistaPressable(
        scale: 0.98,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: height),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 11),
            child: Row(
              children: [
                SizedBox.square(
                  dimension: _coin,
                  child: p.coinAsset != null
                      ? VistaIcon(p.coinAsset!, size: _coin)
                      : Container(
                          alignment: Alignment.center,
                          decoration: const BoxDecoration(
                            color: VistaColors.surfaceRaised,
                            shape: BoxShape.circle,
                          ),
                          child: Text(
                            p.initial!,
                            style: VistaType.bodyDense.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // The name, and beside it the live mark from the
                      // feed the position sheet reads.
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              p.title,
                              style: VistaType.bodyDense,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          // A market with no price behind it shows none
                          // rather than \$0.
                          if (MarketPrices.base(p.detail.symbol) >
                              Decimal.zero) ...[
                            const SizedBox(width: VistaSpace.sm),
                            ValueListenableBuilder(
                              valueListenable: MarketPrices.of(p.detail.symbol),
                              builder: (context, mark, _) => Text(
                                MarketPrices.formatQuote(mark),
                                key: ValueKey('position-price-${p.id}'),
                                style: VistaType.figures(_quiet),
                                maxLines: 1,
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        p.tag,
                        style: VistaType.body.copyWith(color: p.side.color),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      pnl,
                      style: VistaType.figures(VistaType.bodyDense)
                          .copyWith(color: p.pnlColor),
                    ),
                    const SizedBox(height: 2),
                    Text(p.pnlPercent, style: VistaType.figures(_quiet)),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Positions (Figma 103:2079): the label with "See all ›", then the first
/// three positions. With none, the empty card (636:5423): "No open
/// positions" and Explore. Under them, while any order waits to fill, the
/// first three pending orders (the owner's call, 2026-12-05), so an order
/// you placed is in sight beside what you hold.
class PortfolioPositions extends StatelessWidget {
  const PortfolioPositions({
    super.key,
    required this.onSeeAll,
    this.onSeeAllOrders,
  });

  /// Opens every position with orders and history.
  final VoidCallback onSeeAll;

  /// Opens the Orders list; See all on pending orders, and each order's
  /// row, where it can be cancelled. Defaults to [onSeeAll].
  final VoidCallback? onSeeAllOrders;

  /// How many rows each list shows; the rest are behind See all.
  static const int shown = 3;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        Scenario.positions,
        OrdersState.open,
        TradeHistory.closed,
      ]),
      builder: (context, _) {
        final positions = Scenario.positions.value;
        final orders = OrdersState.open.value;
        final Widget held;
        if (positions.isEmpty) {
          // Figma's empty card (636:5423) has no link; one stays while
          // orders rest or trades have closed, so they can still be
          // reached.
          final more =
              orders.isNotEmpty || TradeHistory.closed.value.isNotEmpty;
          held = _EmptyCard(
            label: 'POSITIONS',
            count: '0 open',
            title: 'No open positions',
            reason: 'Trades you open show up here',
            action: 'Explore',
            onAction: () => AppShell.showExplore(context),
            onSeeAll: more ? onSeeAll : null,
          );
        } else {
          held = _Card(
            fill: false,
            padding: _pad,
            child: _Labeled(
              text: 'POSITIONS',
              link: 'See all ›',
              onLink: onSeeAll,
              body: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final p in positions.take(shown))
                    PortfolioPositionRow(
                      position: p,
                      onTap: () => showPositionSheet(context, p),
                    ),
                ],
              ),
            ),
          );
        }
        if (orders.isEmpty) return held;
        final openOrders = onSeeAllOrders ?? onSeeAll;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            held,
            _Card(
              fill: false,
              padding: _pad,
              child: _Labeled(
                text: 'PENDING ORDERS',
                link: 'See all ›',
                onLink: openOrders,
                body: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final o in orders.take(shown))
                      PortfolioOrderRow(order: o, onTap: openOrders),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  static const EdgeInsets _pad = EdgeInsets.fromLTRB(16, 0, 16, 16);
}

/// A pending order as a row under Positions, laid out as a position's row:
/// the coin, the asset over its side and leverage, then where it fills over
/// how far the market is from it, live.
class PortfolioOrderRow extends StatelessWidget {
  const PortfolioOrderRow({super.key, required this.order, this.onTap});

  final OpenOrder order;
  final VoidCallback? onTap;

  static const double _coin = 30;

  @override
  Widget build(BuildContext context) {
    final o = order;
    final fills = formatUsdDecimal(o.limitPrice, decimals: o.decimals);
    return ValueListenableBuilder(
      valueListenable: MarketPrices.of(o.symbol),
      builder: (context, _, _) {
        final away =
            '${o.distancePct?.toStringAsFixed(1) ?? '—'}% '
            '${o.limitBelowMark ? 'below' : 'above'}';
        return Semantics(
          button: onTap != null,
          label: '${o.asset} ${o.tag} limit, fills at $fills, $away mark',
          excludeSemantics: true,
          child: VistaPressable(
            scale: 0.98,
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minHeight: PortfolioPositionRow.height,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 11),
                child: Row(
                  children: [
                    SizedBox.square(
                      dimension: _coin,
                      child: VistaIcon(o.coinAsset, size: _coin),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            o.asset,
                            style: VistaType.bodyDense,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            o.tag,
                            style: VistaType.body.copyWith(color: o.side.color),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          fills,
                          style: VistaType.figures(VistaType.bodyDense),
                        ),
                        const SizedBox(height: 2),
                        Text(away, style: VistaType.figures(_quiet)),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// Your calls and Network.

/// The pair (Figma 103:2042): your calls' hit rate beside your network.
/// Each is 108 tall, 12 apart.
class PortfolioPair extends StatelessWidget {
  const PortfolioPair({super.key, required this.handle});

  /// Whose calls count: the signed-in account's handle.
  final String handle;

  static const double height = 108;

  @override
  Widget build(BuildContext context) {
    // Figma's 108 for both, the type's share of it (all but the 30 of
    // padding) grown with the user's text size. A floor, not a box: on a
    // narrow phone at large text a card grows rather than cut its words.
    final h = MediaQuery.textScalerOf(context).scale(height - 30) + 30;
    Widget card(Widget c) => ConstrainedBox(
      constraints: BoxConstraints(minHeight: h),
      child: c,
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: card(_calls(context))),
        const SizedBox(width: 12),
        Expanded(child: card(_network(context))),
      ],
    );
  }

  /// As the store counts them, the same figure as the profile's Calls
  /// right. Nothing settled is the empty card, which leads to making one.
  Widget _calls(BuildContext context) => ValueListenableBuilder(
    valueListenable: Scenario.callReceipts,
    builder: (context, _, _) {
      final r = Scenario.record(handle);
      final pct = r.hitRatePct;
      if (pct == null) {
        return _Card(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
          label: 'Your calls. No calls yet. Make a call',
          onTap: () => makeCall(context),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('YOUR CALLS', style: VistaType.capsLabel),
              const SizedBox(height: VistaSpace.md),
              Text('No calls yet', style: _emptyTitle),
              const SizedBox(height: VistaSpace.md),
              Text(
                'Make a call  ›',
                style: VistaType.body.copyWith(
                  color: VistaColors.textSecondary,
                ),
              ),
            ],
          ),
        );
      }
      // A hit rate once it means something; until then the figure is the
      // count right, never a word where a number goes, and the line under
      // it says when the rate starts.
      final shown = r.shownHitRatePct;
      return _Card(
        label: shown == null
            ? 'Your calls. ${r.right} of ${r.settled} right. '
                  'Rate after $minSettledForRate calls'
            : 'Your calls. $shown% right, ${r.right} of ${r.settled} settled',
        onTap: () => Navigator.of(context).push(ReceiptsScreen.route(handle)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('YOUR CALLS', style: VistaType.capsLabel),
            const SizedBox(height: _labelGap),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    shown == null ? '${r.right} of ${r.settled}' : '$shown%',
                    style: _figure,
                  ),
                  ...[
                    const SizedBox(width: 5),
                    Text(
                      'right',
                      style: VistaType.bodyDense.copyWith(
                        fontWeight: FontWeight.w500,
                        color: VistaColors.textSecondary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 2),
            Text(
              shown == null
                  ? 'Rate after $minSettledForRate calls'
                  : '${r.right} of ${r.settled} settled',
              style: _quiet,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      );
    },
  );

  Widget _network(BuildContext context) {
    final followers = TradersSession.followerLabel;
    final following = TradersSession.followingLabel;
    final none = followers == '0';
    return _Card(
      padding: none ? const EdgeInsets.fromLTRB(16, 16, 16, 16) : _pad,
      label: 'Network. $followers followers, $following following',
      onTap: () => Navigator.of(context).push(FollowListScreen.route()),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('NETWORK', style: VistaType.capsLabel),
          SizedBox(height: none ? 6 : _labelGap),
          if (none) ...[
            // The empty frame: "0" with "followers" beside it, following
            // under.
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(followers, style: _figure),
                const SizedBox(width: 6),
                Text(
                  'followers',
                  style: VistaType.body.copyWith(
                    color: VistaColors.textSecondary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 7),
            Text('$following following', style: _quiet),
          ] else ...[
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(followers, style: _figure),
            ),
            const SizedBox(height: 2),
            // Shrinks before it clips: both counts always show.
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text('followers    $following following', style: _quiet),
            ),
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Invite friends.

/// Invite friends (Figma 299:3798): "You both get $20" in 17 Bold, three
/// joined friends at 22 overlapping 8 with a ring in the card's colour,
/// and how many joined and what it earned, from the referral popup's own
/// figures. Opens the popup. [joined] false is the empty card (636:5423):
/// "Share your invite link", no faces.
class PortfolioInvite extends StatelessWidget {
  const PortfolioInvite({super.key, this.joined = true});

  final bool joined;

  static const double _face = 22;
  static const List<String> _faces = [
    'assets/figma/invite_avatar_1.png',
    'assets/figma/invite_avatar_2.png',
    'assets/figma/invite_avatar_3.png',
  ];

  @override
  Widget build(BuildContext context) {
    final available = InviteSheet.showDemoReferral;
    final hasJoined = available && joined;
    final bold = VistaType.body.copyWith(fontWeight: FontWeight.w700);
    final quiet = _quiet;
    return _Card(
      height: hasJoined ? 96 : 86,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      label: !available
          ? 'Invite friends. Invite links are unavailable'
          : hasJoined
          ? 'Invite friends. ${InviteSheet.rewardTitle}. '
                '${InviteSheet.referred} joined, ${InviteSheet.earned} earned'
          : 'Invite friends. ${InviteSheet.rewardTitle}. Share your invite link',
      onTap: () => showInviteSheet(context),
      background: _Scene(
        hasJoined
            ? VistaAssets.portfolioInviteAscii
            : VistaAssets.portfolioInviteEmptyAscii,
        width: 300,
        start: 0.58,
        full: 0.9,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('INVITE FRIENDS', style: VistaType.capsLabel),
          const SizedBox(height: 4),
          if (available) ...[
            Text(InviteSheet.rewardTitle, style: VistaType.headline),
            const SizedBox(height: 4),
          ],
          if (!hasJoined)
            Text(
              available
                  ? 'Share your invite link'
                  : 'Invite links are unavailable',
              style: quiet,
            )
          else
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(
                children: [
                  SizedBox(
                    width: _face * 3 - 8 * 2,
                    height: _face,
                    child: Stack(
                      children: [
                        for (final (i, f) in _faces.indexed)
                          Positioned(
                            left: i * (_face - 8),
                            child: Container(
                              width: _face,
                              height: _face,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: VistaColors.surface,
                                  width: 2,
                                ),
                                image: DecorationImage(
                                  image: AssetImage(f),
                                  fit: BoxFit.cover,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: '${InviteSheet.referred}',
                            style: bold,
                          ),
                          TextSpan(text: ' joined / ', style: quiet),
                          TextSpan(text: InviteSheet.earned, style: bold),
                          TextSpan(text: ' earned', style: quiet),
                        ],
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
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
