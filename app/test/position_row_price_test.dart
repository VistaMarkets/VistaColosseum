import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vista_colosseum/features/live/market_prices.dart';
import 'package:vista_colosseum/features/portfolio/portfolio_mock.dart';
import 'package:vista_colosseum/features/portfolio/portfolio_widgets.dart';

void main() {
  Future<void> pumpRow(WidgetTester tester, PortfolioPosition p) =>
      tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: PortfolioPositionRow(position: p)),
        ),
      );

  testWidgets('a position row shows the live price beside the name', (
    tester,
  ) async {
    final eth = PortfolioMock.positions.first;
    await pumpRow(tester, eth);
    final price = find.byKey(ValueKey('position-price-${eth.id}'));
    expect(price, findsOneWidget);
    expect(
      tester.widget<Text>(price).data,
      MarketPrices.formatQuote(MarketPrices.now(eth.detail.symbol)),
    );
    // On the name's line, to its right.
    final name = tester.getRect(find.text(eth.title));
    final at = tester.getRect(price);
    expect(at.left, greaterThan(name.right));
    expect(at.center.dy, closeTo(name.center.dy, 2));
  });

  testWidgets('a market with no price shows none rather than \$0', (
    tester,
  ) async {
    for (final p in PortfolioMock.positions) {
      await pumpRow(tester, p);
      final priced = MarketPrices.base(p.detail.symbol).toDouble() > 0;
      expect(
        find.byKey(ValueKey('position-price-${p.id}')),
        priced ? findsOneWidget : findsNothing,
      );
      expect(find.text(r'$0.00'), findsNothing);
    }
  });
}
