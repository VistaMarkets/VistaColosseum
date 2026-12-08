import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vista_colosseum/charting/charting.dart';
import 'package:vista_colosseum/features/calls/calls_store.dart';
import 'package:vista_colosseum/features/market/trader_market_screen.dart';
import 'package:vista_colosseum/features/trade/asset_trade_screen.dart';
import 'package:vista_colosseum/features/trade/caller_play_screen.dart';
import 'package:vista_colosseum/features/trade/caller_thread.dart';
import 'package:vista_colosseum/features/trade/callers_panel.dart';
import 'package:vista_colosseum/scenario/scenario.dart';

import 'trader_record_test.dart' show pumpApp;

void main() {
  setUp(Scenario.reset);

  List<ChartPin> pins(WidgetTester tester) =>
      tester.widget<PriceChart>(find.byType(PriceChart)).pins;

  testWidgets('Callers pins each listed caller\'s face on the chart, ringed '
      'by side, and only while Callers is open', (tester) async {
    await pumpApp(tester, home: const AssetTradeScreen(ticker: 'ETH'));
    expect(pins(tester), isEmpty);

    await tester.tap(find.text('Callers').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Everyone'));
    await tester.pumpAndSettle();
    final everyone = CallsStore.callersOn('ETH');
    expect(pins(tester), hasLength(everyone.length));
    final rings = [
      for (final f in tester.widgetList<CallerFace>(
        find.descendant(
          of: find.byType(PriceChart),
          matching: find.byType(CallerFace),
        ),
      ))
        if (f.ring) f.side,
    ];
    expect(rings, hasLength(everyone.length));
    expect(rings.toSet(), {for (final p in everyone) p.side});

    // A pin opens that caller's play.
    await tester.tap(
      find.bySemanticsLabel(RegExp("^${everyone.first.handle}'s .* entry\$")),
    );
    await tester.pumpAndSettle();
    expect(find.byType(CallerPlayScreen), findsOneWidget);
    Navigator.of(tester.element(find.byType(CallerPlayScreen))).pop();
    await tester.pumpAndSettle();

    // Back on Market, the chart is clear again.
    await tester.tap(find.text('Market').first);
    await tester.pumpAndSettle();
    expect(pins(tester), isEmpty);
  });

  testWidgets('expanding the chart and bringing the panels back keeps '
      'Callers showing, not Market', (tester) async {
    await pumpApp(tester, home: const AssetTradeScreen(ticker: 'ETH'));
    await tester.tap(find.text('Callers').first);
    await tester.pumpAndSettle();
    expect(find.text('Everyone'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Expand chart'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Show panels'));
    await tester.pumpAndSettle();
    // The Callers page itself is the one on screen.
    final title = find.text('Everyone');
    expect(title, findsOneWidget);
    final x = tester.getTopLeft(title).dx;
    // On screen, at the right where Following / Everyone sit.
    expect(x, inInclusiveRange(402 / 2, 402));
    expect(pins(tester), isNotEmpty);
  });

  testWidgets('a trader market pins the callers from Following or Top callers '
      'only while Callers is open', (tester) async {
    await pumpApp(tester, home: const TraderMarketScreen(handle: 'Orion'));
    expect(pins(tester), isEmpty);
    await tester.tap(find.text('Callers').first);
    await tester.pumpAndSettle();
    expect(find.byType(CallersPanel), findsOneWidget);
    // The market uses the approved Following / Top callers switch.
    expect(find.text('Callers in Orion'), findsNothing);
    expect(find.text('Following'), findsOneWidget);
    // Following first, as on an asset's page; the pins follow it.
    expect(
      pins(tester),
      hasLength(shownCallers('Orion', followingOnly: true).length),
    );
    await tester.tap(find.text('Top callers'));
    await tester.pumpAndSettle();
    final calls = CallsStore.callersOn('Orion');
    expect(calls, isNotEmpty);
    expect(pins(tester), hasLength(calls.length));
    for (final c in calls) {
      expect(find.text(c.handle), findsWidgets);
    }
    // The same call cards as an asset's page, not compact rows.
    expect(find.byType(CallerThread), findsOneWidget);
    expect(find.byType(TraderMarketCallRow), findsNothing);
    await tester.tap(find.text('Market').first);
    await tester.pumpAndSettle();
    expect(pins(tester), isEmpty);
  });

  testWidgets('Callers lists every caller newest first, with no All callers '
      'link: the panel scrolls', (tester) async {
    await pumpApp(tester, home: const AssetTradeScreen(ticker: 'ETH'));
    await tester.tap(find.text('Callers').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Everyone'));
    await tester.pumpAndSettle();
    expect(find.textContaining('callers in ETH'), findsNothing);
    expect(find.textContaining('not in the demo yet'), findsNothing);
    final everyone = CallsStore.callersOn('ETH');
    final thread = tester.widget<CallerThread>(find.byType(CallerThread));
    expect(
      [for (final p in thread.posts) p.handle],
      [for (final p in everyone) p.handle],
    );
  });
}
