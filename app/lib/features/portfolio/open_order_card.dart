import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';

import '../../design_system/design_system.dart';
import '../live/live_feed.dart';
import '../live/market_prices.dart';
import 'orders_state.dart';
import '../../scenario/scenario.dart';
import '../trade/order_receipt.dart';
import '../trade/order_ticket.dart' show showKeypadOrderTicket;
import 'portfolio_mock.dart';

/// One resting limit order, as the app's other list cards are drawn: the
/// same [VistaListRow] as a position or a closed trade, so Positions,
/// Orders and History read as one list. The coin, the asset over its side
/// and leverage, then where it fills over how far the market is from it,
/// live. Tapping it opens its receipt ([showOpenOrderSheet]): size, fill,
/// exits, and Edit price and Cancel order. Simulated: nothing is sent.
class OpenOrderCard extends StatelessWidget {
  const OpenOrderCard({super.key, required this.order, this.onCancel});

  final OpenOrder order;

  /// Cancels it, from its receipt. Null leaves the receipt without Cancel
  /// or Edit price: a real order (live mode) can't be changed here.
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    final o = order;
    return ValueListenableBuilder(
      // Distance follows the market's one live price.
      valueListenable: MarketPrices.of(o.symbol),
      builder: (context, _, _) => VistaListRow(
        leading: VistaListRow.coin(o.coinAsset),
        title: o.asset,
        tag: o.tag,
        tagColor: o.side.color,
        tagNote: o.reduceOnly
            ? 'reduce only'
            : o.partlyFilled
            ? 'part filled'
            : null,
        value: formatUsdDecimal(o.limitPrice, decimals: o.decimals),
        change:
            '${o.distancePct?.toStringAsFixed(1) ?? '—'}% '
            '${o.limitBelowMark ? 'below' : 'above'}',
        valueColor: VistaColors.textPrimary,
        changeColor: VistaColors.textMuted,
        onPressed: () => showOpenOrderSheet(context, o, onCancel: onCancel),
      ),
    );
  }
}

/// A resting order's receipt, opened from its card: SUBMITTED in the band,
/// where it fills against the market now, its size and fill, the exits it
/// set and where it would liquidate. With [onCancel], Edit price reopens
/// the ticket on it and Cancel order takes it out (with Undo); without,
/// only Done.
Future<void> showOpenOrderSheet(
  BuildContext context,
  OpenOrder order, {
  VoidCallback? onCancel,
}) {
  final o = order;
  return showVistaSheet<void>(
    context,
    color: VistaColors.background,
    builder: (sheet) {
      final nav = Navigator.of(sheet);
      String price(Decimal v) => formatUsdDecimal(v, decimals: o.decimals);
      String units(Decimal v) =>
          '${v.toStringAsFixed(o.quantityDecimals)} ${o.symbol}';
      final plain = price(o.limitPrice)
          .replaceAll(r'$', '')
          .replaceAll(',', '');
      final long = o.side == TradeSide.long;
      return OrderReceiptSheet(
        kind: OrderReceiptKind.submitted,
        side: o.side,
        title: '${o.symbol} ${o.leverage}x',
        orderType: 'limit order / good till cancelled',
        tape:
            '${o.symbol} $plain LIMIT / ${o.side.label.toUpperCase()} '
            '${o.leverage}x / WAITING',
        lines: [
          OrderReceiptLine(
            'Limit',
            '${price(o.limitPrice)} / now '
                '${MarketPrices.formatDecimal(MarketPrices.now(o.symbol))}',
          ),
          OrderReceiptLine(
            'Size',
            '${formatUsdDecimal(o.notional, decimals: 0)} / '
                '${units(o.quantity)}',
          ),
          if (o.partlyFilled)
            OrderReceiptLine(
              'Filled',
              '${o.filled.toStringAsFixed(o.quantityDecimals)} / '
                  '${units(o.quantity)}',
            ),
          if (o.takeProfit case final tp?)
            OrderReceiptLine(
              'Take profit',
              price(tp),
              labelColor: VistaColors.long,
            ),
          if (o.stopLoss case final sl?)
            OrderReceiptLine(
              'Stop loss',
              price(sl),
              labelColor: VistaColors.short,
            ),
          if (o.reduceOnly)
            const OrderReceiptLine('Reduce only', 'Trims, never adds'),
          // An add's liquidation is the whole position's, which the order
          // alone can't say; a reduce-only order opens nothing to liquidate.
          if (o.addTo == null && !o.reduceOnly && Scenario.tradable(o.symbol))
            OrderReceiptLine(
              'Liquidation',
              price(roughLiquidation(o.limitPrice, o.leverage, long: long)),
            ),
        ],
        link: onCancel == null
            ? null
            : OrderReceiptAction('Edit price ›', () {
                nav.pop();
                showKeypadOrderTicket(
                  nav.context,
                  symbol: o.symbol,
                  side: o.side,
                  replacing: o,
                  addingTo: Scenario.positions.value
                      .where((p) => p.id == o.addTo)
                      .firstOrNull,
                );
              }),
        actions: [
          if (onCancel != null)
            OrderReceiptAction('Cancel order', () {
              nav.pop();
              onCancel();
            }),
          OrderReceiptAction('Done', () => nav.pop(), main: true),
        ],
      );
    },
  );
}

/// Cancels [order] (simulated) with an Undo that puts it back where it was,
/// as Portfolio's Orders tab and a market's Activity tab do.
void cancelOpenOrder(BuildContext context, OpenOrder order) {
  final index = OrdersState.remove(order);
  if (index < 0) return;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text('${order.symbol} limit order cancelled (simulated)'),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () => OrdersState.insert(index, order),
        ),
      ),
    );
}
