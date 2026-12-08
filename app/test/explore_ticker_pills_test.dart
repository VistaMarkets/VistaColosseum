import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vista_colosseum/core/numeric/decimal_ops.dart';
import 'package:vista_colosseum/features/calls/calls_store.dart';
import 'package:vista_colosseum/features/live/market_prices.dart';
import 'package:vista_colosseum/features/markets/explore_feeds.dart';
import 'package:vista_colosseum/features/markets/explore_screen.dart';
import 'package:vista_colosseum/features/markets/markets_mock.dart';
import 'package:vista_colosseum/features/trade/asset_trade_screen.dart';
import 'package:vista_colosseum/features/trade/trade_mock.dart';
import 'package:vista_colosseum/scenario/scenario.dart';

import 'trader_record_test.dart' show pumpApp;

void main() {
  tearDown(Scenario.reset);

  Finder pill(String id) => find.byKey(ValueKey('ticker-pill-$id'));

  testWidgets('For you opens on a strip of asset pills above Most called', (
    tester,
  ) async {
    await pumpApp(
      tester,
      home: const Scaffold(body: ExploreScreen()),
      size: const Size(402, 1400),
    );
    expect(find.byType(ExploreTickerPills), findsOneWidget);
    final first = MarketsMock.assets.first;
    expect(pill(first.id), findsOneWidget);
    // Coin, ticker, price and the 4h change, in a row.
    final row = find.descendant(
      of: pill(first.id),
      matching: find.byType(Text),
    );
    final texts = [for (final t in tester.widgetList<Text>(row)) t.data];
    expect(texts[0], first.id);
    expect(texts[1], startsWith(r'$'));
    expect(texts[2], endsWith('%'));
    // Above Most called.
    expect(
      tester.getRect(pill(first.id)).bottom,
      lessThan(tester.getRect(find.text('Most called')).top),
    );
    // It scrolls sideways, inside the page.
    final list = find.descendant(
      of: find.byType(ExploreTickerPills),
      matching: find.byType(ListView),
    );
    expect(tester.widget<ListView>(list).scrollDirection, Axis.horizontal);
  });

  testWidgets('a pill opens its asset', (tester) async {
    await pumpApp(
      tester,
      home: const Scaffold(body: ExploreScreen()),
      size: const Size(402, 1400),
    );
    final first = MarketsMock.assets.first;
    await tester.ensureVisible(pill(first.id));
    await tester.pumpAndSettle();
    await tester.tap(pill(first.id));
    await tester.pumpAndSettle();
    expect(
      tester.widget<AssetTradeScreen>(find.byType(AssetTradeScreen)).ticker,
      first.id,
    );
  });

  test("the change is measured from the chart's price 4h ago", () {
    const id = 'ETH';
    final market = MarketsMock.assets.firstWhere((m) => m.id == id);
    final path = TradeMock.pathOf(
      id,
      last: toPixels(MarketPrices.base(id)),
      anchors: CallsStore.entriesOn(id),
    );
    final open = quantize(
      path.at(TradeMock.chartEnd.subtract(const Duration(hours: 4))),
      scale: 6,
    );
    final now = MarketPrices.base(id);
    final change = ExploreTickerPills.change(market, now)!;
    final expected = (now - open) * d('100') / open;
    expect(
      change.round(scale: 3),
      expected.toDecimal(scaleOnInfinitePrecision: 4).round(scale: 3),
    );
  });

  test('with no price there is no change', () {
    expect(ExploreTickerPills.change(MarketsMock.assets.first, null), isNull);
  });
}
