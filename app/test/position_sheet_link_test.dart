import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vista_colosseum/features/market/trader_market_screen.dart';
import 'package:vista_colosseum/features/portfolio/portfolio_mock.dart';
import 'package:vista_colosseum/features/portfolio/position_sheet.dart';
import 'package:vista_colosseum/features/portfolio/trade_history.dart';
import 'package:vista_colosseum/features/trade/asset_trade_screen.dart';
import 'package:vista_colosseum/scenario/scenario.dart';

import 'trader_record_test.dart' show pumpApp;

/// The position sheet's header links to the position's market, except when
/// the sheet opened on that market's own page.
void main() {
  setUp(() {
    Scenario.reset();
    TradeHistory.reset();
  });

  PortfolioPosition position(String symbol) =>
      Scenario.positions.value.firstWhere((p) => p.detail.symbol == symbol);

  Future<void> open(
    WidgetTester tester,
    PortfolioPosition p, {
    bool fromMarket = false,
  }) async {
    await pumpApp(
      tester,
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () =>
                  showPositionSheet(context, p, fromMarket: fromMarket),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.byType(PositionSheet), findsOneWidget);
  }

  testWidgets('the header opens the asset\'s trade page', (tester) async {
    final p = position('ETH');
    await open(tester, p);
    final link = find.bySemanticsLabel('Open ${p.title} market');
    expect(link, findsOneWidget);
    expect(tester.getSize(link).height, greaterThanOrEqualTo(44));
    await tester.tap(link);
    await tester.pumpAndSettle();
    expect(find.byType(PositionSheet), findsNothing);
    expect(find.byType(AssetTradeScreen), findsOneWidget);
  });

  testWidgets('a trader position opens the trader\'s market', (tester) async {
    final p = position('0xreal');
    await open(tester, p);
    await tester.tap(find.bySemanticsLabel('Open ${p.title} market'));
    await tester.pumpAndSettle();
    expect(find.byType(TraderMarketScreen), findsOneWidget);
    expect(find.byType(AssetTradeScreen), findsNothing);
  });

  testWidgets('on the market\'s own page the header is no link', (
    tester,
  ) async {
    final p = position('ETH');
    await open(tester, p, fromMarket: true);
    expect(find.bySemanticsLabel('Open ${p.title} market'), findsNothing);
    expect(find.text(p.title), findsOneWidget); // no chevron after it
  });
}
