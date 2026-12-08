import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vista_colosseum/charting/charting.dart';
import 'package:vista_colosseum/features/calls/calls_store.dart';
import 'package:vista_colosseum/features/home/home_feed.dart';
import 'package:vista_colosseum/features/home/trade_idea_card.dart';
import 'package:vista_colosseum/features/settings/settings_state.dart';
import 'package:vista_colosseum/features/trade/caller_thread.dart';
import 'package:vista_colosseum/scenario/scenario.dart';

import 'receipts_test.dart' show pumpApp;

/// A home card's history marks where the caller bought on every timeframe,
/// and where they sold when they have (owner, 2026-12-03).
void main() {
  setUp(Scenario.reset);

  Future<void> pumpMacro(WidgetTester tester, String handle, int span) async {
    final take = CallsStore.all.value.firstWhere(
      (t) => t.handle == handle && t.call != null,
    );
    await pumpApp(
      tester,
      home: Scaffold(
        body: SizedBox(
          height: 300,
          child: MacroChart(idea: HomeFeed.ideaOf(take), span: span),
        ),
      ),
      size: const Size(402, 874),
    );
  }

  PriceChart chart(WidgetTester tester) =>
      tester.widget<PriceChart>(find.byType(PriceChart));

  testWidgets('a sold call pins the buy and the sell on every timeframe', (
    tester,
  ) async {
    for (var span = 0; span < MacroChart.spans.length; span++) {
      await pumpMacro(tester, 'lunaq', span);
      final pins = chart(tester).pins;
      expect(pins, hasLength(2), reason: MacroChart.spans[span].label);
      expect(pins.last.time.isAfter(pins.first.time), isTrue);
      // Both faces on the chart, neither waiting at the edge.
      expect(find.byType(CallerFace), findsNWidgets(2));
      expect(find.text('‹'), findsNothing);
    }
  });

  testWidgets('with Line chosen, every timeframe is a line', (tester) async {
    addTearDown(DisplayPrefs.reset);
    DisplayPrefs.chartMode.value = PlotMode.line;
    for (var span = 0; span < MacroChart.spans.length; span++) {
      await pumpMacro(tester, 'lunaq', span);
      expect(chart(tester).mode, PlotMode.line);
    }
    DisplayPrefs.chartMode.value = PlotMode.candles;
    await tester.pump();
    expect(chart(tester).mode, PlotMode.candles);
  });

  testWidgets('a call still held pins only the buy', (tester) async {
    await pumpMacro(tester, 'maya.eth', MacroChart.opening);
    expect(chart(tester).pins, hasLength(1));
    expect(find.byType(CallerFace), findsOneWidget);
  });

  testWidgets('a buy older than the timeframe waits at the left edge', (
    tester,
  ) async {
    final old = CallsStore.all.value.firstWhere(
      (t) => t.age == '2d' && t.call != null,
    );
    await pumpMacro(tester, old.handle, 0);
    expect(find.text('‹'), findsOneWidget);
    expect(find.byType(CallerFace), findsOneWidget);
    // A week back, it is on the chart itself.
    await pumpMacro(tester, old.handle, 1);
    expect(find.text('‹'), findsNothing);
    expect(find.byType(CallerFace), findsOneWidget);
  });
}
