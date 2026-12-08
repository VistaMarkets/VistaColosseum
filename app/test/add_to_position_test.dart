import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vista_colosseum/core/numeric/decimal_ops.dart';
import 'package:vista_colosseum/features/portfolio/portfolio_mock.dart';
import 'package:vista_colosseum/features/portfolio/position_sheet.dart';
import 'package:vista_colosseum/features/trade/order_ticket.dart';
import 'package:vista_colosseum/scenario/scenario.dart';

import 'trader_record_test.dart' show pumpApp;

/// Add to position: from the position sheet, the order ticket at the
/// position's market, side and leverage; a fill grows that position.
void main() {
  setUp(Scenario.reset);

  PortfolioPosition eth() =>
      Scenario.positions.value.firstWhere((p) => p.detail.symbol == 'ETH');

  OrderIntent add(
    PortfolioPosition p, {
    String? id,
    int? leverage,
    OrderKind kind = OrderKind.market,
    Decimal? price,
  }) {
    final at = price ?? d('3000');
    return OrderIntent(
      actionId: 'add-1',
      symbol: p.detail.symbol,
      name: p.title,
      side: p.side,
      units: d('0.5'),
      price: at,
      leverage: leverage ?? p.leverage,
      kind: kind,
      addTo: id ?? p.id,
    );
  }

  test('a fill grows the position: size and margin summed, entry averaged, '
      'no second position', () {
    final before = eth();
    final count = Scenario.positions.value.length;
    final cash = Scenario.cashCents.value;
    final intent = add(before);
    expect(Scenario.placeOrder(intent), isA<OrderFilled>());

    expect(Scenario.positions.value, hasLength(count));
    final after = eth();
    expect(after.id, before.id);
    expect(after.notionalCents, before.notionalCents + 150000);
    expect(after.marginCents, before.marginCents + intent.marginCents);
    expect(Scenario.cashCents.value, cash - intent.totalCents);
    // Between the old entry and the fill, weighted by size.
    final oldUnits =
        Decimal.fromInt(before.notionalCents).shift(-2) / before.detail.entry;
    final expected =
        Decimal.fromInt(after.notionalCents).shift(-2) /
        (oldUnits.toDecimal(scaleOnInfinitePrecision: 8) + d('0.5'));
    expect(
      (after.detail.entry - expected.toDecimal(scaleOnInfinitePrecision: 8))
          .abs(),
      lessThan(d('0.01')),
    );
    expect(after.detail.entry, greaterThan(before.detail.entry));
    expect(after.detail.entry, lessThan(d('3000')));
    // Its exits stand.
    expect(after.detail.takeProfit, before.detail.takeProfit);
    expect(after.detail.stopLoss, before.detail.stopLoss);
    // The add has its receipt.
    expect(Scenario.receipts.value.first.id, 'add-1');
  });

  test('a limit add rests, carrying the position it adds to, and leaves '
      'the position as it is', () {
    final p = eth();
    final orders = Scenario.openOrders.value.length;
    final intent = add(p, kind: OrderKind.limit, price: d('2800'));
    expect(Scenario.placeOrder(intent), isA<OrderResting>());
    expect(Scenario.openOrders.value, hasLength(orders + 1));
    final order = Scenario.openOrders.value.first;
    expect(order.addTo, p.id);
    expect(order.limitPrice, d('2800'));
    expect(order.leverage, p.leverage);
    expect(eth().notionalCents, p.notionalCents);
    // Its liquidation is the whole position's at the averaged entry.
    expect(Scenario.entryAfter(intent), lessThan(p.detail.entry));
  });

  test('before it fills, the liquidation shown is the whole position\'s at '
      'its averaged entry, not the added part\'s', () {
    final p = eth();
    final intent = add(p);
    final entry = Scenario.entryAfter(intent);
    expect(entry, greaterThan(p.detail.entry));
    expect(entry, lessThan(intent.price));
    final liq = Scenario.liquidationAfter(intent);
    expect(liq, roughLiquidation(entry, p.leverage, long: true));
    expect(
      liq,
      lessThan(roughLiquidation(intent.price, p.leverage, long: true)),
    );
    // It is what the position has once the add fills.
    Scenario.placeOrder(intent);
    expect(eth().detail.entry, entry);
  });

  test('adding needs the position open, at its leverage', () {
    final p = eth();
    expect(Scenario.problem(add(p, id: 'gone')), 'Position closed');
    expect(
      Scenario.problem(add(p, leverage: p.leverage + 1)),
      'Keep its leverage',
    );
    expect(Scenario.problem(add(p)), isNull);
  });

  testWidgets('the sheet\'s Add to position opens the ticket locked to the '
      'position, and confirming grows it in place', (tester) async {
    final p = eth();
    await pumpApp(
      tester,
      home: Scaffold(body: PositionSheet(position: p)),
      size: const Size(402, 1400),
    );
    final count = Scenario.positions.value.length;
    await tester.tap(find.text('+ Add to position'));
    await tester.pumpAndSettle();

    expect(find.byType(KeypadOrderTicket), findsOneWidget);
    // Market or Limit; its leverage and exits kept: nothing to choose there.
    expect(find.text('Limit'), findsOneWidget);
    expect(find.text('Custom'), findsNothing);
    expect(find.text('Add stop loss'), findsNothing);
    expect(
      find.textContaining('to your \$4,000 at ${p.leverage}x'),
      findsOneWidget,
    );
    // At stake: the whole position's margin with this one.
    expect(
      find.textContaining('You lose \$1,000 if ETH falls'),
      findsOneWidget,
    );

    await tester.tap(find.text('Review order').hitTestable());
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Confirm long').hitTestable().first);
    await tester.pumpAndSettle();

    expect(Scenario.positions.value, hasLength(count));
    expect(eth().notionalCents, greaterThan(p.notionalCents));
  });

  testWidgets('a limit add from the sheet rests in Open orders as an add', (
    tester,
  ) async {
    final p = eth();
    await pumpApp(
      tester,
      home: Scaffold(body: PositionSheet(position: p)),
      size: const Size(402, 1400),
    );
    await tester.tap(find.text('+ Add to position'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Limit').hitTestable());
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Limit price'));
    await tester.pumpAndSettle();
    for (final key in ['2', '8', '0', '0']) {
      await tester.tap(find.text(key).hitTestable().first);
      await tester.pump();
    }
    await tester.pumpAndSettle();
    await tester.tap(find.text('Review order').hitTestable());
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Confirm limit').hitTestable().first);
    await tester.pumpAndSettle();

    final order = Scenario.openOrders.value.first;
    expect(order.addTo, p.id);
    expect(order.limitPrice, d('2800'));
    expect(eth().notionalCents, p.notionalCents);
  });
}
