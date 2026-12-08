import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vista_colosseum/features/calls/calls_store.dart';
import 'package:vista_colosseum/features/calls/take.dart';
import 'package:vista_colosseum/features/calls/take_post.dart';
import 'package:vista_colosseum/features/market/trader_market_screen.dart';
import 'package:vista_colosseum/features/trade/asset_trade_screen.dart';
import 'package:vista_colosseum/features/trade/caller_play_screen.dart';
import 'package:vista_colosseum/features/trade/caller_thread.dart' show CallOrderCard;
import 'package:vista_colosseum/scenario/scenario.dart';

import 'trader_record_test.dart' show pumpApp;

/// A call card opens the call, whether an order is behind it or not
/// (owner, 2026-12-07: a feed call's card opened its market's trade page).
void main() {
  tearDown(Scenario.reset);

  Future<void> tapCard(WidgetTester tester, Take take) async {
    await pumpApp(
      tester,
      home: Scaffold(
        body: ListView(
          children: [
            TakePost(
              take: take,
              avatar: const SizedBox.square(dimension: 32),
              threaded: false,
              onCaller: () {},
            ),
          ],
        ),
      ),
      size: const Size(402, 1400),
    );
    await tester.tap(find.byType(CallOrderCard));
    await tester.pumpAndSettle();
  }

  bool opensCall(WidgetTester tester) =>
      find.byType(CallerPlayScreen).evaluate().isNotEmpty ||
      find.byType(SettledCallScreen).evaluate().isNotEmpty;

  testWidgets('a feed call’s card opens the call, not its market', (
    tester,
  ) async {
    final take = CallsStore.all.value.firstWhere((t) => t.call == null);
    await tapCard(tester, take);
    expect(find.byType(CallerPlayScreen), findsOneWidget);
    expect(find.byType(AssetTradeScreen), findsNothing);
    expect(find.byType(TraderMarketScreen), findsNothing);
  });

  testWidgets('a backed call’s card opens the call', (tester) async {
    final take = CallsStore.all.value.firstWhere((t) => t.call != null);
    await tapCard(tester, take);
    expect(opensCall(tester), isTrue);
    expect(find.byType(AssetTradeScreen), findsNothing);
    expect(find.byType(TraderMarketScreen), findsNothing);
  });

  testWidgets('Details on a call opened off its market opens the market', (
    tester,
  ) async {
    final take = CallsStore.all.value.firstWhere(
      (t) => t.call == null && t.ticker == 'BTC',
      orElse: () => CallsStore.all.value.firstWhere((t) => t.call == null),
    );
    await tapCard(tester, take);
    await tester.tap(find.text('Details'));
    await tester.pumpAndSettle();
    final opened =
        find.byType(AssetTradeScreen).evaluate().isNotEmpty ||
        find.byType(TraderMarketScreen).evaluate().isNotEmpty;
    expect(opened, isTrue);
  });
}
