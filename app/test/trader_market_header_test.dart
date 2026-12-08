import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vista_colosseum/features/market/trader_market_screen.dart';
import 'package:vista_colosseum/features/portfolio/position_sheet.dart';
import 'package:vista_colosseum/features/trade/activity_panel.dart';
import 'package:vista_colosseum/features/markets/markets_mock.dart';
import 'package:vista_colosseum/features/profile/trader_profile.dart';
import 'package:vista_colosseum/design_system/design_system.dart';
import 'package:vista_colosseum/features/profile/profile_screen.dart';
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

  testWidgets('the tabs are Market, Activity, Callers and Position; '
      'Activity holds your position here with Manage position in the bar, '
      'and the record sits under Position', (tester) async {
    tester.view
      ..physicalSize = const Size(402, 1600) * 3
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const VistaApp(home: TraderMarketScreen(handle: '0xreal')),
    );
    await tester.pumpAndSettle();
    expect(
      tester
          .widgetList<VistaFilterChip>(find.byType(VistaFilterChip))
          .map((c) => c.label)
          .where(
            (l) => const [
              'Market',
              'Activity',
              'Callers',
              'Position',
              'Record',
            ].contains(l),
          ),
      ['Market', 'Activity', 'Callers', 'Position'],
    );
    expect(find.text('Manage position'), findsNothing);

    await tester.tap(find.widgetWithText(VistaFilterChip, 'Activity'));
    await tester.pumpAndSettle();
    expect(find.byType(ActivityPanel), findsOneWidget);
    expect(find.text('Share P/L'), findsOneWidget); // your position's card
    expect(find.text('Manage position'), findsOneWidget);
    await tester.tap(find.text('Manage position'));
    await tester.pumpAndSettle();
    expect(find.byType(PositionSheet), findsOneWidget);
    Navigator.of(tester.element(find.byType(PositionSheet))).pop();
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(VistaFilterChip, 'Position'));
    await tester.pumpAndSettle();
    expect(find.text('Manage position'), findsNothing);
    expect(find.text('Portfolio'), findsOneWidget); // the holdings table
    expect(find.text('RECORD'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('RECORD')).dy,
      greaterThan(tester.getTopLeft(find.text('Portfolio')).dy),
    );

    // Straight from Activity to Position: the bar changing back to Long
    // and Short must not leave the pages on Activity.
    await tester.tap(find.widgetWithText(VistaFilterChip, 'Activity'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(VistaFilterChip, 'Position'));
    await tester.pumpAndSettle();
    expect(find.text('Portfolio').hitTestable(), findsOneWidget);
    expect(find.text('Share P/L').hitTestable(), findsNothing);
  });

  testWidgets("the trader's name opens their profile", (tester) async {
    tester.view
      ..physicalSize = const Size(402, 874) * 3
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const VistaApp(home: TraderMarketScreen(handle: '0xreal')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('0xreal profile'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<ProfileScreen>(find.byType(ProfileScreen)).handle,
      '0xreal',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('the Market panel ends at its cards: no 24h, volume or '
      'since-listing rows, which Figma 241:2638 does not draw', (tester) async {
    tester.view
      ..physicalSize = const Size(402, 1600) * 3
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const VistaApp(home: TraderMarketScreen(handle: '0xreal')),
    );
    await tester.pumpAndSettle();
    expect(find.text('DAILY FEE TO HOLD'), findsOneWidget);
    // The market panel opens on its cards: the "You trade on ...'s trading
    // record" line was removed at the owner's request (2026-11-28).
    expect(find.textContaining('trading record, not a coin'), findsNothing);
    for (final gone in [
      '24h high',
      '24h low',
      '24h volume',
      '7d volume',
      'All-time high',
      'Since listing Mar 12',
    ]) {
      expect(find.text(gone), findsNothing, reason: gone);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('the Position panel is the holdings alone: no titles, trader '
      'markets by ticker, and each row\'s share of the portfolio', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(402, 1600) * 3
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const VistaApp(home: TraderMarketScreen(handle: 'lunaq')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(VistaFilterChip, 'Position'));
    await tester.pumpAndSettle();
    expect(find.text('Your position'), findsNothing);
    expect(find.text('Trader holdings'), findsNothing);
    expect(find.text('Portfolio'), findsOneWidget);
    expect(find.text('Entry'), findsNothing);

    final trader = TraderProfile.of('lunaq');
    final market = trader.holdings.firstWhere(
      (h) => MarketsMock.traderCards.containsKey(h.ticker),
    );
    final symbol = MarketsMock.traderCards[market.ticker]!.symbol;
    expect(symbol.length, inInclusiveRange(3, 5));
    expect(find.text(symbol), findsOneWidget);
    expect(find.text(market.ticker), findsNothing);

    // The shares and the cash add up to the whole, give or take rounding.
    int pct(String s) => int.parse(RegExp(r'\d+').firstMatch(s)!.group(0)!);
    final total =
        trader.holdings.fold(0, (sum, h) => sum + pct(h.share!)) +
        pct(trader.cashShare);
    expect(total, inInclusiveRange(99, 101));
    for (final h in trader.holdings) {
      expect(find.text(h.share!), findsWidgets, reason: h.ticker);
    }
    expect(tester.takeException(), isNull);
  });
}
