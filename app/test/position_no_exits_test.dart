import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vista_colosseum/features/portfolio/portfolio_mock.dart';
import 'package:vista_colosseum/features/portfolio/position_sheet.dart';
import 'package:vista_colosseum/scenario/scenario.dart';

import 'scenario_test.dart' show ethLong;
import 'trader_record_test.dart' show pumpApp;

/// The mock ETH long, with neither exit set.
PortfolioPosition _bare() {
  final p = PortfolioMock.positions.first;
  final x = p.detail;
  return PortfolioPosition(
    id: p.id,
    title: p.title,
    notionalCents: p.notionalCents,
    marginCents: p.marginCents,
    side: p.side,
    leverage: p.leverage,
    coinAsset: p.coinAsset,
    sparkAsset: p.sparkAsset,
    pnl: p.pnl,
    pnlPercent: p.pnlPercent,
    detail: PositionDetail(
      avatar: x.avatar,
      opened: x.opened,
      pnl: x.pnl,
      size: x.size,
      symbol: x.symbol,
      price: x.price,
      entry: x.entry,
      takeProfit: x.takeProfit,
      stopLoss: x.stopLoss,
      takeProfitSet: false,
      stopLossSet: false,
    ),
  );
}

void main() {
  setUp(Scenario.reset);
  _oneX();

  testWidgets('a position with no exits has no take-profit or stop-loss '
      'line or row', (tester) async {
    await pumpApp(
      tester,
      home: Scaffold(body: PositionSheet(position: _bare())),
      size: const Size(402, 1200),
    );
    expect(tester.takeException(), isNull);
    expect(find.text('Unrealised P/L'), findsNothing);
    expect(find.text('Take profit'), findsNothing);
    expect(find.text('Stop loss'), findsNothing);
    expect(find.text('Not set'), findsNothing);
    expect(find.textContaining('TP '), findsNothing);
    expect(find.textContaining('SL '), findsNothing);
    // The figures; no EXITS heading with nothing under it.
    expect(find.text('Entry price'), findsOneWidget);
    expect(find.text('EXITS'), findsNothing);
    expect(find.bySemanticsLabel('Close position'), findsOneWidget);
  });

  test('an order placed without exits has none', () {
    final r = Scenario.placeOrder(ethLong('no-exits'));
    expect(r, isA<OrderFilled>());
    final d = Scenario.positions.value.first.detail;
    expect(d.takeProfitSet, isFalse);
    expect(d.stopLossSet, isFalse);
  });
}

void _oneX() {
  testWidgets('a 1x long has no liquidation row, and a sub-dollar market '
      'keeps its decimals', (tester) async {
    final p = PortfolioMock.positions.firstWhere(
      (p) => p.detail.symbol == '0xreal',
    );
    expect(p.leverage, 1);
    await pumpApp(
      tester,
      home: Scaffold(body: PositionSheet(position: p)),
      size: const Size(402, 1200),
    );
    // Paid in full: nothing to liquidate, so no "$0.00" row.
    expect(find.text('Liquidation price'), findsNothing);
    expect(find.text(r'$0.00'), findsNothing);
    // The entry at the market's four places, not rounded to cents.
    expect(find.text(r'$0.3702'), findsOneWidget);
    // The demo's no-exits position: no Exits section at all.
    expect(find.text('EXITS'), findsNothing);
  });
}
