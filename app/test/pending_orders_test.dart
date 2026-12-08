import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vista_colosseum/features/portfolio/open_order_card.dart';
import 'package:vista_colosseum/features/portfolio/orders_state.dart';
import 'package:vista_colosseum/features/portfolio/portfolio_screen.dart';
import 'package:vista_colosseum/features/portfolio/portfolio_widgets.dart';
import 'package:vista_colosseum/features/trade/activity_panel.dart';
import 'package:vista_colosseum/main.dart';
import 'package:vista_colosseum/scenario/scenario.dart';

/// Pending orders where you trade: under your position in a market's
/// Activity tab, and under Positions on Account.
void main() {
  setUp(Scenario.reset);

  Future<void> pumpActivity(WidgetTester tester, String ticker) async {
    tester.view
      ..physicalSize = const Size(402, 1800) * 3
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      VistaApp(
        home: Scaffold(
          body: SingleChildScrollView(child: ActivityPanel(ticker: ticker)),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('Activity lists the market\'s pending orders, and Cancel '
      'takes one off with Undo', (tester) async {
    final eth = [
      for (final o in OrdersState.open.value)
        if (o.symbol == 'ETH') o,
    ];
    expect(eth, isNotEmpty);
    await pumpActivity(tester, 'ETH');
    expect(find.text('PENDING ORDERS'), findsOneWidget);
    expect(find.byType(OpenOrderCard), findsNWidgets(eth.length));
    // Under your position, over your past trades.
    expect(
      tester.getTopLeft(find.text('PENDING ORDERS')).dy,
      lessThan(tester.getTopLeft(find.text('Recent Transactions')).dy),
    );

    // Cancel is on the order's receipt, which its card opens.
    await tester.tap(find.byType(OpenOrderCard).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel order'));
    await tester.pumpAndSettle();
    expect(find.byType(OpenOrderCard), findsNWidgets(eth.length - 1));
    expect(OrdersState.open.value, isNot(contains(eth.first)));
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(OrdersState.open.value, contains(eth.first));

    // See all opens Portfolio's Orders tab.
    await tester.tap(find.bySemanticsLabel('See all orders'));
    await tester.pumpAndSettle();
    expect(find.byType(PortfolioListsScreen), findsOneWidget);
  });

  testWidgets('a market with no pending orders has no Pending orders '
      'section', (tester) async {
    expect(OrdersState.open.value.where((o) => o.symbol == 'BTC'), isEmpty);
    await pumpActivity(tester, 'BTC');
    expect(find.text('PENDING ORDERS'), findsNothing);
    expect(find.byType(OpenOrderCard), findsNothing);
  });

  testWidgets('Account lists pending orders under Positions, and drops the '
      'list once none are left', (tester) async {
    tester.view
      ..physicalSize = const Size(402, 2400) * 3
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const VistaApp());
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Account'));
    await tester.pumpAndSettle();

    final orders = OrdersState.open.value;
    expect(find.text('PENDING ORDERS'), findsOneWidget);
    expect(
      find.byType(PortfolioOrderRow),
      findsNWidgets(
        orders.length < PortfolioPositions.shown
            ? orders.length
            : PortfolioPositions.shown,
      ),
    );
    expect(
      tester.getTopLeft(find.text('PENDING ORDERS')).dy,
      greaterThan(tester.getTopLeft(find.text('POSITIONS')).dy),
    );

    // A row opens the Orders list, where it can be cancelled.
    await tester.tap(find.byType(PortfolioOrderRow).first);
    await tester.pumpAndSettle();
    expect(find.byType(PortfolioListsScreen), findsOneWidget);
    expect(find.byType(OpenOrderCard), findsWidgets);
    Navigator.of(tester.element(find.byType(PortfolioListsScreen))).pop();
    await tester.pumpAndSettle();

    OrdersState.open.value = const [];
    await tester.pumpAndSettle();
    expect(find.text('PENDING ORDERS'), findsNothing);
    expect(find.text('POSITIONS'), findsOneWidget);
  });
}
