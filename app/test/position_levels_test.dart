import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vista_colosseum/charting/charting.dart';
import 'package:vista_colosseum/core/numeric/decimal_ops.dart';
import 'package:vista_colosseum/design_system/design_system.dart';
import 'package:vista_colosseum/features/market/trader_market_screen.dart';
import 'package:vista_colosseum/features/notifications/position_watch.dart';
import 'package:vista_colosseum/features/portfolio/orders_state.dart';
import 'package:vista_colosseum/features/portfolio/position_levels.dart';
import 'package:vista_colosseum/features/trade/asset_trade_screen.dart';
import 'package:vista_colosseum/main.dart';
import 'package:vista_colosseum/scenario/scenario.dart';

/// Your position drawn on its market's chart: entry, take profit, stop loss
/// and liquidation.
void main() {
  setUp(Scenario.reset);

  testWidgets('a position gives its entry, exits and liquidation, in the '
      'position panel plan\'s colours', (tester) async {
    final eth = Scenario.positions.value.firstWhere(
      (p) => p.detail.symbol == 'ETH',
    );
    final levels = positionLevels(eth);
    expect([for (final l in levels) l.label], ['Entry', 'TP', 'SL', 'Liq.']);
    expect(levels[0].price, toPixels(eth.detail.entry));
    expect(levels[0].color, VistaColors.textSecondary);
    expect(levels[1].color, VistaColors.long);
    expect(levels[2].color, VistaColors.short);
    expect(levels[3].price, toPixels(liquidationOf(eth)));
    expect(levels[3].color, VistaColors.amber);

    // No exits set: entry and liquidation only.
    final real = Scenario.positions.value.firstWhere(
      (p) => p.detail.symbol == '0xreal',
    );
    expect([for (final l in positionLevels(real)) l.label], ['Entry', 'Liq.']);
  });

  testWidgets('the chart rules a level in range and keeps one out of range '
      'at the edge, its arrow toward it', (tester) async {
    final candles = [
      for (var i = 0; i < 20; i++)
        Candle(
          DateTime(2026, 12, 5, 0, i * 15),
          100,
          101.0 + i % 3,
          99.0 - i % 3,
          100.5,
        ),
    ];
    await tester.pumpWidget(
      MaterialApp(
        home: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 400,
            height: 300,
            child: PriceChart(
              candles: candles,
              period: const Duration(minutes: 15),
              levels: const [
                ChartLevel(price: 100, label: 'Entry', color: Colors.grey),
                ChartLevel(price: 50, label: 'Liq.', color: Colors.orange),
              ],
            ),
          ),
        ),
      ),
    );
    expect(find.textContaining('Entry 100'), findsOneWidget);
    final liq = find.textContaining('Liq. 50');
    expect(liq, findsOneWidget);
    expect(tester.widget<Text>(liq).data, endsWith('↓'));
    expect(
      tester.widget<Text>(find.textContaining('Entry')).data,
      isNot(contains('↓')),
    );
    // The off-range label stays inside the chart, under the entry's.
    expect(
      tester.getTopLeft(liq).dy,
      greaterThan(tester.getTopLeft(find.textContaining('Entry')).dy),
    );
    expect(tester.getBottomLeft(liq).dy, lessThanOrEqualTo(300));
  });

  testWidgets('an asset you hold shows your levels on its chart; one you '
      'don\'t shows none', (tester) async {
    tester.view
      ..physicalSize = const Size(402, 874) * 3
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const VistaApp(home: AssetTradeScreen(ticker: 'ETH')),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Entry 2,903'), findsOneWidget);
    expect(find.textContaining('SL '), findsOneWidget);
    expect(find.textContaining('Liq. '), findsOneWidget);

    await tester.pumpWidget(
      const VistaApp(home: AssetTradeScreen(ticker: 'BTC')),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Entry '), findsNothing);
  });

  testWidgets('a trader market you hold shows your levels too', (tester) async {
    tester.view
      ..physicalSize = const Size(402, 874) * 3
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const VistaApp(home: TraderMarketScreen(handle: '0xreal')),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Entry 0.3702'), findsOneWidget);
    expect(find.textContaining('Liq. '), findsOneWidget);
  });

  testWidgets('pending orders draw at their limit, by side, in the open '
      'colour, and leave the chart when cancelled', (tester) async {
    final eth = [
      for (final o in OrdersState.open.value)
        if (o.symbol == 'ETH') o,
    ];
    final levels = orderLevels('ETH', OrdersState.open.value);
    expect(levels, hasLength(eth.length));
    for (final (i, o) in eth.indexed) {
      expect(levels[i].price, toPixels(o.limitPrice));
      expect(levels[i].label, o.side.label);
      expect(levels[i].color, VistaColors.fees);
    }
    expect(orderLevels('BTC', OrdersState.open.value), isEmpty);

    tester.view
      ..physicalSize = const Size(402, 874) * 3
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const VistaApp(home: AssetTradeScreen(ticker: 'ETH')),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Long 2,850'), findsOneWidget);
    OrdersState.remove(eth.firstWhere((o) => o.limitPrice == d('2850')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Long 2,850'), findsNothing);
  });
}
