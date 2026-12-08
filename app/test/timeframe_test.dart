import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vista_colosseum/design_system/design_system.dart';
import 'package:vista_colosseum/features/market/chart_sheet.dart';
import 'package:vista_colosseum/features/trade/asset_trade_screen.dart';
import 'package:vista_colosseum/features/trade/trade_mock.dart';
import 'package:vista_colosseum/scenario/scenario.dart';

import 'trader_record_test.dart' show pumpApp;

/// The timeframe bar (Figma TIMEFRAME, Mix 2): the fixed six, the viewer's
/// last two picks after a divider, and ⌄ for a panel of every timeframe.
/// The app's font, so the bar measures as on a device.
Future<void> _loadFonts() async {
  for (final family in ['OpenRunde', 'OpenRundeTabular']) {
    final loader = FontLoader(family);
    for (final w in ['Regular', 'Medium', 'Semibold', 'Bold']) {
      final bytes = File('assets/fonts/$family-$w.otf').readAsBytesSync();
      loader.addFont(Future.value(ByteData.sublistView(bytes)));
    }
    await loader.load();
  }
}

void main() {
  setUpAll(_loadFonts);
  setUp(Scenario.reset);

  Finder inBar(String label) => find.descendant(
    of: find.byType(VistaIntervalSelector),
    matching: find.text(label),
  );
  Finder inPanel(String label) => find.descendant(
    of: find.byType(VistaTimeframePanel),
    matching: find.text(label),
  );

  testWidgets('the bar: the fixed six and ⌄, with ƒx and the chart type '
      'fixed at the right', (tester) async {
    await pumpApp(tester, home: const AssetTradeScreen(ticker: 'BTC'));
    for (final i in TradeMock.barIntervals) {
      expect(inBar(TradeMock.intervals[i]), findsOneWidget);
    }
    expect(inBar('8H'), findsNothing);
    expect(find.bySemanticsLabel('More timeframes'), findsOneWidget);
    final bar = tester.getRect(find.byType(VistaIntervalSelector));
    final fx = tester.getRect(find.bySemanticsLabel('Indicators'));
    final type = tester.getRect(find.bySemanticsLabel('Chart type'));
    // The chart type ends the bar 5 in (Figma done 186:2462); ƒx sits
    // just before it.
    expect(type.right, closeTo(bar.right - 5, 1));
    expect(fx.right, lessThanOrEqualTo(type.left));
    expect(type.left - fx.right, lessThan(16));
  });

  testWidgets('⌄ opens every timeframe; a pick closes it, selects it and '
      'keeps it in the bar; only the last two picks stay', (tester) async {
    await pumpApp(tester, home: const AssetTradeScreen(ticker: 'BTC'));
    Future<void> pick(String label) async {
      await tester.tap(find.bySemanticsLabel('More timeframes'));
      await tester.pumpAndSettle();
      expect(find.byType(VistaTimeframePanel), findsOneWidget);
      await tester.tap(inPanel(label));
      await tester.pumpAndSettle();
      expect(find.byType(VistaTimeframePanel), findsNothing);
    }

    await tester.tap(find.bySemanticsLabel('More timeframes'));
    await tester.pumpAndSettle();
    for (final label in TradeMock.intervals) {
      expect(inPanel(label), findsOneWidget, reason: label);
    }
    for (final group in ['Minutes', 'Hours', 'Days']) {
      expect(find.text(group), findsOneWidget);
    }
    // A tap outside closes it, picking nothing.
    await tester.tapAt(const Offset(200, 200));
    await tester.pumpAndSettle();
    expect(find.byType(VistaTimeframePanel), findsNothing);

    await pick('8H');
    expect(inBar('8H'), findsOneWidget);
    final bar = tester.widget<VistaIntervalSelector>(
      find.byType(VistaIntervalSelector),
    );
    expect(TradeMock.intervals[bar.selectedIndex], '8H');

    await pick('1W');
    await pick('2H');
    // Newest first, two at most: 8h has dropped out.
    expect(
      [for (final i in TimeframeRecents.picks.value) TradeMock.intervals[i]],
      ['2H', '1W'],
    );
    expect(inBar('2H'), findsOneWidget);
    expect(inBar('1W'), findsOneWidget);
    expect(inBar('8H'), findsNothing);
    // ƒx and the chart type stay put however long the row gets.
    expect(find.bySemanticsLabel('Indicators').hitTestable(), findsOneWidget);
    expect(find.bySemanticsLabel('Chart type').hitTestable(), findsOneWidget);
    expect(
      find.bySemanticsLabel('More timeframes').hitTestable(),
      findsOneWidget,
    );

    // Picking one of the fixed six adds nothing to the recents.
    await pick('15m');
    expect(TimeframeRecents.picks.value, hasLength(2));
  });

  testWidgets('a live chart offers only what the Gateway serves', (
    tester,
  ) async {
    await pumpApp(
      tester,
      home: ChartSheet(
        header: (_) => const SizedBox(),
        chart: (_) => const SizedBox(),
        panels: const [],
        intervals: TradeMock.intervals,
        defaultInterval: TradeMock.defaultInterval,
        onNotBuilt: (_) {},
        intervalAvailable: (i) => const [
          '1m',
          '5m',
          '15m',
          '1H',
          '4H',
          '1D',
          '1W',
        ].contains(TradeMock.intervals[i]),
      ),
    );
    await tester.tap(find.bySemanticsLabel('More timeframes'));
    await tester.pumpAndSettle();
    expect(inPanel('1W'), findsOneWidget);
    for (final label in ['3m', '30m', '2H', '8H', '12H', '3D', '1M']) {
      expect(inPanel(label), findsNothing, reason: label);
    }
  });
}
