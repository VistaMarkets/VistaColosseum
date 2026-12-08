import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vista_colosseum/features/markets/markets_mock.dart';
import 'package:vista_colosseum/features/trade/asset_trade_screen.dart';
import 'package:vista_colosseum/features/trade/market_widgets.dart';
import 'package:vista_colosseum/features/trade/trade_mock.dart';
import 'package:vista_colosseum/main.dart';

Future<void> _loadFonts() async {
  // The text face and its fixed-width-digit twin for numbers.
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

  test('the panel and Explore agree on OI and funding', () {
    for (final item in MarketsMock.assets) {
      final m = TradeMock.markets[item.id]!;
      expect(item.subline, 'OI ${compactUsd(m.oiUsd)}', reason: item.id);
      expect(item.sortValues['Funding'], m.fundingPct, reason: item.id);
      // The crowded side pays.
      expect(m.longShare > 0.5, m.longsPay, reason: item.id);
      expect(m.paidPeriods, inInclusiveRange(0, TradeMock.fundingPeriods));
    }
    expect(TradeMock.markets.keys, TradeMock.quotes.keys);
  });

  testWidgets("ETH's Market panel shows ETH's figures", (tester) async {
    tester.view
      ..physicalSize = const Size(402, 874) * 3
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const VistaApp(home: AssetTradeScreen(ticker: 'ETH')),
    );
    await tester.pumpAndSettle();
    // Figma's four widgets (done 186:2462), each with ETH's figures.
    expect(find.byType(TradeMarketWidgets), findsOneWidget);
    expect(find.text('FUNDING FEE'), findsOneWidget);
    expect(find.text('Shorts pay longs'), findsOneWidget);
    expect(find.text('0.004%'), findsOneWidget);
    expect(find.text('every 8h'), findsOneWidget);
    expect(find.text('SHORTS PAID IN 6 OF LAST 9'), findsOneWidget);
    expect(find.text('LONG / SHORT'), findsOneWidget);
    expect(find.text('46%'), findsOneWidget);
    expect(find.text('54%'), findsOneWidget);
    expect(find.text('24H RANGE'), findsOneWidget);
    expect(find.text('OPEN INTEREST'), findsOneWidget);
    expect(find.text(r'$290M'), findsOneWidget);
    // The old rows are gone.
    expect(find.text('Longs 46%'), findsNothing);
    expect(find.text(r'Vol $610M'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
