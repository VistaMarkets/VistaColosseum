import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../design_system/design_system.dart';
import '../calls/compose_take_screen.dart';
import '../calls/calls_store.dart';
import '../live/live_feed.dart';
import '../live/market_prices.dart';
import '../../scenario/scenario.dart';
import '../portfolio/portfolio_mock.dart';
import '../share/share_actions.dart';
import '../../app_shell.dart';
import 'order_receipt.dart';

/// After a market order fills: Figma's receipt (done 96:2250), FILLED in
/// the Highlighter band, what filled on dotted leaders, View positions, then
/// Done or Post a call (the position is there, so a call can stand on it).
/// Simulated; nothing is sent.
Future<void> showOrderFilled(
  BuildContext context, {
  required PortfolioPosition position,
  required Decimal paid,
  required Decimal liquidation,
  OrderReceipt? receipt,
}) {
  HapticFeedback.mediumImpact();
  return showVistaSheet<void>(
    context,
    color: VistaColors.background,
    builder: (_) => OrderFilledSheet(
      position: position,
      paid: paid,
      liquidation: liquidation,
      receipt: receipt,
    ),
  );
}

class OrderFilledSheet extends StatelessWidget {
  const OrderFilledSheet({
    super.key,
    required this.position,
    required this.paid,
    required this.liquidation,
    this.receipt,
  });

  final PortfolioPosition position;

  /// The fill's receipt: on a copy, the popup offers its copy card.
  final OrderReceipt? receipt;

  /// The margin put in.
  final Decimal paid;
  final Decimal liquidation;

  @override
  Widget build(BuildContext context) {
    final p = position;
    final d = p.detail;
    String price(Decimal v) => MarketPrices.formatDecimal(v);
    final notional = paid * Decimal.fromInt(p.leverage);
    final r = receipt;
    final navigator = Navigator.of(context);
    // The tape prints the fill plainly: "ETH 2902.70 LONG 5x".
    final plain = price(d.entry).replaceAll(r'$', '').replaceAll(',', '');
    final units = r == null
        ? null
        : '${r.units.toStringAsFixed(r.units.scale.clamp(0, 4))} ${d.symbol}';
    final copy = r != null && r.copyFeeCents > 0
        ? OrderReceiptAction(
            'Share copy card ›',
            () => shareCopyCard(
              context,
              copier: Scenario.activePersona.value.handle,
              author: r.sourceAuthorHandle!,
              symbol: r.symbol,
              feeCents: r.copyFeeCents,
            ),
          )
        : null;
    return OrderReceiptSheet(
      kind: OrderReceiptKind.filled,
      side: p.side,
      title: '${d.symbol} ${p.leverage}x',
      orderType: 'market order',
      tape: '${d.symbol} $plain ${p.side.label.toUpperCase()} ${p.leverage}x',
      lines: [
        OrderReceiptLine('Filled at', price(d.entry)),
        OrderReceiptLine(
          'You paid',
          // The margin and the fee, as the review showed them.
          r == null
              ? formatUsdDecimal(paid, decimals: 2)
              : '${formatCents(r.marginCents)} + '
                    '${formatCents(r.feeCents + r.copyFeeCents)} fee',
        ),
        OrderReceiptLine(
          'Position',
          units == null
              ? formatUsdDecimal(notional)
              : '${formatUsdDecimal(notional)} / $units',
        ),
        // Only the exits the order set: none, one or both.
        if (d.takeProfitSet)
          OrderReceiptLine(
            'Take profit',
            price(d.takeProfit),
            labelColor: VistaColors.long,
          ),
        if (d.stopLossSet)
          OrderReceiptLine(
            'Stop loss',
            price(d.stopLoss),
            labelColor: VistaColors.short,
          ),
        // A trader market is 1x, paid in full: nothing to liquidate.
        if (Scenario.tradable(d.symbol))
          OrderReceiptLine('Liquidation', price(liquidation)),
      ],
      link:
          copy ??
          OrderReceiptAction('View positions ›', () {
            navigator.popUntil((route) => route.isFirst);
            AppShell.tab.value = AppShell.portfolio;
          }),
      actions: [
        OrderReceiptAction('Done', () => navigator.pop()),
        OrderReceiptAction('Post a call', () async {
          navigator.pop();
          final take = await navigator.push(ComposeTakeScreen.route(p));
          if (take != null) CallsStore.add(take);
        }, main: true),
      ],
    );
  }
}
