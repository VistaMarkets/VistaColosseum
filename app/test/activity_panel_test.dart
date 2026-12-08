import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vista_colosseum/features/portfolio/trade_history.dart';
import 'package:vista_colosseum/features/trade/activity_panel.dart';
import 'package:vista_colosseum/scenario/scenario.dart';

import 'trader_record_test.dart' show pumpApp;

/// The asset page's Activity tab (Figma 1070:6755, 1070:6904): your open
/// position as one card of label-and-figure boxes, then past trades.
void main() {
  setUp(() {
    Scenario.reset();
    TradeHistory.reset();
  });

  Future<void> pump(WidgetTester tester, String ticker) => pumpApp(
    tester,
    size: const Size(402, 1400),
    home: Scaffold(
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: ActivityPanel(ticker: ticker),
      ),
    ),
  );

  testWidgets('an open position shows its card and boxes', (tester) async {
    // ETH's pending orders (pending_orders_test) would name it again.
    Scenario.openOrders.value = const [];
    await pump(tester, 'ETH');
    final p = Scenario.positions.value.firstWhere(
      (p) => p.detail.symbol == 'ETH',
    );
    expect(find.text(p.title), findsOneWidget);
    expect(find.text(p.tag), findsOneWidget);
    expect(find.text('Share P/L'), findsOneWidget);
    for (final label in [
      'P/L',
      'MARGIN',
      'SIZE',
      'ENTRY',
      'LIQ',
      'FUNDING',
      'TP',
      'SL',
    ]) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    expect(find.text(p.detail.pnl), findsOneWidget);
    // The demo's ETH long has received $0.32 of funding.
    expect(find.text(r'+$0.32'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('with nothing on a market, both cards say so', (tester) async {
    await pump(tester, 'DOGE');
    expect(
      find.text('No open DOGE position. Long or Short below opens one.'),
      findsOneWidget,
    );
    expect(find.text('Trades you close on DOGE show here.'), findsOneWidget);
    expect(find.text('YOUR POSITION'), findsOneWidget);
    expect(find.text('PAST TRADES'), findsOneWidget);
    expect(find.text('See all ›'), findsNothing);
  });

  testWidgets('past trades on the market list with See all', (tester) async {
    // ETH's pending orders (pending_orders_test) would name it again.
    Scenario.openOrders.value = const [];
    await pump(tester, 'ETH');
    expect(find.text('Recent Transactions'), findsOneWidget);
    expect(find.text('See all ›'), findsOneWidget);
    // Figma's three ETH trades, newest first.
    expect(find.text(r'$2,640.20 → $2,755.00'), findsOneWidget);
    expect(find.text(r'+$65.20'), findsOneWidget);
    expect(find.text('+13.0% · 3d'), findsOneWidget);
    expect(find.text('−9.0% · 6d'), findsOneWidget);
    expect(find.text('+17.2% · 12d'), findsOneWidget);
  });

  testWidgets('See all has a full tap target', (tester) async {
    // ETH's pending orders (pending_orders_test) would name it again.
    Scenario.openOrders.value = const [];
    await pump(tester, 'ETH');
    final box = tester.getSize(
      find
          .ancestor(of: find.text('See all ›'), matching: find.byType(Padding))
          .first,
    );
    expect(box.height, greaterThanOrEqualTo(44));
  });

  testWidgets('fits a 320-wide phone at 1.3x text', (tester) async {
    await pumpApp(
      tester,
      size: const Size(320, 1400),
      home: MediaQuery.withClampedTextScaling(
        minScaleFactor: 1.3,
        maxScaleFactor: 1.3,
        child: const Scaffold(
          body: SingleChildScrollView(
            padding: EdgeInsets.all(16),
            child: ActivityPanel(ticker: 'ETH'),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
  });
}
